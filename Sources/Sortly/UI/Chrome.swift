import SwiftUI
import AppKit
import ServiceManagement

/// Borderless window that still takes keyboard focus.
final class PanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Shared so the SwiftUI content can square off its corners when the window fills
/// the screen — otherwise the desktop shows through them.
final class WindowState: ObservableObject {
    @Published var fillsScreen = false
}

struct WindowActions {
    var close: () -> Void = {}
    var minimize: () -> Void = {}
    var toggleFullScreen: () -> Void = {}
    /// Grow to the desktop's usable area and back, the way a browser does.
    var zoom: () -> Void = {}
}

/// Login-at-startup support: the system login item first, a LaunchAgent if macOS
/// refuses to register the app (common when it isn't in /Applications or is signed
/// with a free development certificate).
final class LoginItemManager {
    static let shared = LoginItemManager()
    private let agentLabel = "com.landonring.sortly.loginitem"

    var agentPlistPath: String {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(agentLabel).plist")
            .path
    }

    private var agentExists: Bool {
        FileManager.default.fileExists(atPath: agentPlistPath)
    }

    var isEnabled: Bool {
        if SMAppService.mainApp.status == .enabled { return true }
        return agentExists
    }

    var statusDescription: String {
        switch SMAppService.mainApp.status {
        case .enabled:
            return "Opens at login"
        case .requiresApproval:
            return "Approve in System Settings → General → Login Items"
        case .notFound, .notRegistered:
            return agentExists ? "Opens at login (agent)" : "Off"
        @unknown default:
            return agentExists ? "Opens at login (agent)" : "Off"
        }
    }

    @discardableResult
    func setEnabled(_ enabled: Bool) -> String? {
        if enabled {
            do {
                try SMAppService.mainApp.register()
                removeAgent()
                return nil
            } catch {
                if writeAgent() {
                    return "Registered a login agent — it starts at your next login."
                }
                return "macOS wouldn't add the login item: \(error.localizedDescription)"
            }
        } else {
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try? SMAppService.mainApp.unregister()
            }
            removeAgent()
            return nil
        }
    }

    private func writeAgent() -> Bool {
        let plist: [String: Any] = [
            "Label": agentLabel,
            "ProgramArguments": ["/usr/bin/open", "-a", Bundle.main.bundlePath],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua"
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) else {
            return false
        }
        let url = URL(fileURLWithPath: agentPlistPath)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func removeAgent() {
        try? FileManager.default.removeItem(atPath: agentPlistPath)
    }
}
