import SwiftUI
import AppKit
import Combine

@main
struct SortlyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let store = RuleStore()
    private lazy var engine: RuleEngine = RuleEngine(store: store)
    private var statusItem: NSStatusItem?
    private var window: PanelWindow?
    private let windowState = WindowState()
    private var frameBeforeFill: NSRect?
    private var frameBeforeZoom: NSRect?
    private var paletteCancellable: AnyCancellable?
    private var updateCancellable: AnyCancellable?
    private let updateWindow = UpdateWindowController()

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Menu-bar app: no Dock icon, window is shown on demand.
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()

        store.engine = engine
        engine.start()

        setupStatusItem()
        applyBranding()
        paletteCancellable = ThemePalette.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.applyBranding() }
        }

        updateCancellable = UpdateChecker.shared.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                guard let self else { return }
                if UpdateChecker.shared.showsPrompt {
                    self.updateWindow.present(for: state)
                } else {
                    self.updateWindow.dismiss()
                }
            }
        UpdateChecker.shared.startAutomaticChecks()
        showWindow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.persistNow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    // MARK: - Menu

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "About Sortly",
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Sortly", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Sortly", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        // Without these, ⌘C/⌘V/⌘A don't work inside text fields.
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = AppIconRenderer.statusIcon(color: NSColor(Theme.accent))
            button.toolTip = "Sortly"
        }
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(entry(summaryLine, nil, enabled: false))
        menu.addItem(.separator())

        menu.addItem(entry("Open Sortly", #selector(openFromMenu), key: "o"))
        menu.addItem(entry(store.isPaused ? "Resume Watching" : "Pause Watching", #selector(togglePause)))
        menu.addItem(entry("Scan Folders Now", #selector(scanNow), enabled: !store.isPaused && !store.activeRules.isEmpty))
        menu.addItem(entry("Show Resource Use", #selector(openSystemFromMenu)))
        menu.addItem(entry("Settings…", #selector(openSettingsFromMenu), key: ","))

        menu.addItem(.separator())
        menu.addItem(rulesMenuItem())
        menu.addItem(activityMenuItem())
        menu.addItem(foldersMenuItem())

        menu.addItem(.separator())
        let login = entry("Launch at Login", #selector(toggleLaunchAtLogin))
        login.state = LoginItemManager.shared.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(entry("Check for Updates…", #selector(checkForUpdates)))
        menu.addItem(entry("About Sortly", #selector(showAbout)))
        menu.addItem(entry("Quit Sortly", #selector(quitApp), key: "q"))
    }

    private func entry(_ title: String, _ action: Selector?, key: String = "", enabled: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = action == nil ? nil : self
        item.isEnabled = enabled
        return item
    }

    private func rulesMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Rules", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Rules")
        sub.autoenablesItems = false

        if store.rules.isEmpty {
            sub.addItem(entry("No rules yet", nil, enabled: false))
        } else {
            for rule in store.rules {
                let ruleItem = entry(rule.displayName, #selector(toggleRule(_:)))
                ruleItem.representedObject = rule.id.uuidString
                ruleItem.state = rule.isEnabled ? .on : .off
                ruleItem.toolTip = rule.isRunnable ? rule.railSubtitle : "Needs a folder and a condition"
                sub.addItem(ruleItem)
            }
            sub.addItem(.separator())
        }

        sub.addItem(entry("New Rule…", #selector(newRuleFromMenu)))
        sub.addItem(entry("Edit Rules…", #selector(editRulesFromMenu)))
        item.submenu = sub
        return item
    }

    private func activityMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Activity", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Activity")
        sub.autoenablesItems = false

        let latest = store.activity.first { $0.status == .moved && !$0.undone }
        let undoTitle: String
        if let latest {
            let name = latest.fileName.count > 34 ? String(latest.fileName.prefix(31)) + "…" : latest.fileName
            undoTitle = "Undo Move of “\(name)”"
        } else {
            undoTitle = "Undo Last Move"
        }
        sub.addItem(entry(undoTitle, #selector(undoLastMove), enabled: latest != nil))
        sub.addItem(entry("Clear Activity", #selector(clearActivityFromMenu), enabled: !store.activity.isEmpty))
        sub.addItem(.separator())
        sub.addItem(entry("Show Activity", #selector(openActivityFromMenu), enabled: !store.activity.isEmpty))

        item.submenu = sub
        return item
    }

    private func foldersMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "Watched Folders", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "Watched Folders")
        sub.autoenablesItems = false

        let folders = store.watchedFolders
        if folders.isEmpty {
            sub.addItem(entry("Nothing being watched", nil, enabled: false))
        } else {
            for path in folders {
                let folderItem = entry((path as NSString).lastPathComponent, #selector(revealFolder(_:)))
                folderItem.representedObject = path
                folderItem.toolTip = abbreviatedPath(path)
                sub.addItem(folderItem)
            }
        }

        sub.addItem(.separator())
        sub.addItem(entry("Reveal Data Folder", #selector(revealDataFolder)))
        item.submenu = sub
        return item
    }

    /// The app icon and the menu-bar icon follow the chosen colours.
    private func applyBranding() {
        let palette = ThemePalette.shared
        NSApp.applicationIconImage = AppIconRenderer.icon(accent: palette.accent, soft: palette.accentSoft)
        statusItem?.button?.image = AppIconRenderer.statusIcon(color: NSColor(palette.accent))
    }

    private var summaryLine: String {
        if store.isPaused { return "Paused" }
        let rules = store.activeRuleCount
        let folders = store.watchedFolders.count
        let summary = "\(rules) \(rules == 1 ? "rule" : "rules") · \(folders) \(folders == 1 ? "folder" : "folders")"
        return store.isEngineIdle ? "Idle · \(summary)" : summary
    }

    @objc private func openFromMenu() {
        showWindow()
    }

    @objc private func togglePause() {
        store.isPaused.toggle()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    @objc private func scanNow() {
        engine.sweepNow()
    }

    @objc private func toggleRule(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let id = UUID(uuidString: raw),
              let index = store.index(of: id) else { return }
        store.rules[index].isEnabled.toggle()
    }

    @objc private func newRuleFromMenu() {
        let rule = store.addRule()
        showWindow(pane: "rule", ruleID: rule.id)
    }

    @objc private func editRulesFromMenu() {
        showWindow(pane: "rule")
    }

    @objc private func openActivityFromMenu() {
        showWindow(pane: "activity")
    }

    @objc private func openSystemFromMenu() {
        showWindow(pane: "system")
    }

    @objc private func openSettingsFromMenu() {
        showWindow(pane: "settings")
    }

    @objc private func undoLastMove() {
        guard let entry = store.activity.first(where: { $0.status == .moved && !$0.undone }) else { return }
        engine.undo(entry)
    }

    @objc private func clearActivityFromMenu() {
        store.clearActivity()
    }

    @objc private func revealFolder(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
    }

    @objc private func revealDataFolder() {
        NSWorkspace.shared.open(SupportPaths.directory)
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItemManager.shared.setEnabled(!LoginItemManager.shared.isEnabled)
    }

    @objc private func checkForUpdates() {
        UpdateChecker.shared.check(manual: true)
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    // MARK: - Window

    private func showWindow(pane: String? = nil, ruleID: UUID? = nil) {
        if window == nil {
            window = makeWindow()
        }
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        if let pane {
            store.paneRequest = PaneRequest(pane: pane, ruleID: ruleID)
        }
    }

    private func hideWindow() {
        window?.orderOut(nil)
    }

    /// Double-clicking the header zooms: the window grows to the desktop's usable
    /// area — between the menu bar and the Dock, the way Chrome does it — and a
    /// second double-click puts it back where it was.
    private func toggleZoom() {
        guard let window else { return }
        guard !window.styleMask.contains(.fullScreen) else { return }
        guard let screen = window.screen ?? NSScreen.main else { return }
        let target = screen.visibleFrame

        if let saved = frameBeforeZoom {
            window.setFrame(saved, display: true, animate: true)
            frameBeforeZoom = nil
            windowState.fillsScreen = false
            window.invalidateShadow()
            return
        }

        let alreadyFilling = abs(window.frame.width - target.width) <= 2
            && abs(window.frame.height - target.height) <= 2
        guard !alreadyFilling else { return }

        frameBeforeZoom = window.frame
        window.setFrame(target, display: true, animate: true)
        windowState.fillsScreen = true
        window.invalidateShadow()
    }

    /// The green button still goes full screen the native way. A borderless panel can
    /// decline the Space transition, so fall back to covering the screen's frame —
    /// either way the click does something.
    private func toggleFullScreen() {
        guard let window else { return }

        if window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
            return
        }

        // Coming back from the manual fill fallback.
        if let saved = frameBeforeFill {
            window.setFrame(saved, display: true, animate: true)
            frameBeforeFill = nil
            windowState.fillsScreen = false
            return
        }

        window.toggleFullScreen(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self, let window = self.window,
                  !window.styleMask.contains(.fullScreen),
                  let screen = window.screen ?? NSScreen.main else { return }
            guard window.frame.height < screen.frame.height - 4 else { return }
            self.frameBeforeFill = window.frame
            window.setFrame(screen.frame, display: true, animate: true)
            self.windowState.fillsScreen = true
        }
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        windowState.fillsScreen = true
        window?.invalidateShadow()
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        windowState.fillsScreen = false
        window?.invalidateShadow()
    }

    private func makeWindow() -> PanelWindow {
        let rect = NSRect(x: 0, y: 0, width: 1060, height: 730)
        let panel = PanelWindow(
            contentRect: rect,
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.minSize = NSSize(width: 940, height: 660)
        panel.title = "Sortly"
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenPrimary]

        let actions = WindowActions(
            close: { [weak self] in self?.hideWindow() },
            minimize: { [weak self] in self?.window?.miniaturize(nil) },
            toggleFullScreen: { [weak self] in self?.toggleFullScreen() },
            zoom: { [weak self] in self?.toggleZoom() }
        )
        let root = RootView(store: store, engine: engine, actions: actions, windowState: windowState)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = rect
        panel.contentView = hosting
        panel.center()
        return panel
    }

    func windowDidResize(_ notification: Notification) {
        window?.invalidateShadow()
    }
}
