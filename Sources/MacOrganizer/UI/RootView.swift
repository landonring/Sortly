import SwiftUI
import AppKit

struct RootView: View {
    @ObservedObject var store: RuleStore
    var engine: RuleEngine
    var actions: WindowActions
    @ObservedObject var windowState: WindowState
    @ObservedObject private var palette = ThemePalette.shared

    enum DetailPane: String, CaseIterable {
        case rule = "Rule"
        case activity = "Activity"
        case system = "System"
        case settings = "Settings"
    }

    @StateObject private var sampler = SystemSampler()
    @State private var selection: UUID?
    @State private var pane: DetailPane = .rule

    var body: some View {
        ZStack {
            VibrancyBackground()

            // Two soft accent washes give the glass some depth.
            Circle()
                .fill(palette.accent.opacity(0.16))
                .frame(width: 420, height: 420)
                .blur(radius: 110)
                .offset(x: -330, y: -300)
                .allowsHitTesting(false)
            Circle()
                .fill(palette.accentSoft.opacity(0.13))
                .frame(width: 380, height: 380)
                .blur(radius: 120)
                .offset(x: 380, y: 300)
                .allowsHitTesting(false)

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.20), .white.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: windowState.isFullScreen ? 0 : 1
                )
        )
        .ignoresSafeArea()
        .tint(palette.accent)
        .environment(\.theme, AccentTheme(accent: palette.accent, soft: palette.accentSoft))
        .animation(.easeOut(duration: 0.18), value: windowState.isFullScreen)
        .onAppear {
            if selection == nil { selection = store.rules.first?.id }
            applyPaneRequest()
        }
        .onChange(of: store.paneRequest) { _ in applyPaneRequest() }
        .onChange(of: store.rules.map(\.id)) { ids in
            if let selection, !ids.contains(selection) {
                self.selection = ids.first
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.hairline)
            HStack(spacing: 0) {
                RuleRail(store: store, selection: $selection) {
                    addRule()
                }
                .frame(width: 300)
                Divider().overlay(Theme.hairline)
                detail
            }
            Divider().overlay(Theme.hairline)
            FooterView(store: store)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            WindowButtons(
                onClose: actions.close,
                onMinimize: actions.minimize,
                onFullScreen: actions.toggleFullScreen
            )
            AppMark(size: 28).padding(.leading, 4)

            VStack(alignment: .leading, spacing: 1) {
                Text("Mac Organizer")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(statusLine)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            PauseButton(isPaused: store.isPaused) {
                store.isPaused.toggle()
            }
            AddButton { addRule() }
        }
        .padding(.horizontal, 18)
        .frame(height: 62)
        .background(TitleBarDragHandler { actions.toggleFullScreen() })
    }

    private var statusLine: String {
        if store.isPaused { return "Paused — nothing moves right now" }
        let rules = store.activeRuleCount
        let folders = store.watchedFolders.count
        let ruleWord = rules == 1 ? "rule" : "rules"
        let folderWord = folders == 1 ? "folder" : "folders"
        if rules == 0 { return "No rules yet" }
        return "\(rules) \(ruleWord) active · watching \(folders) \(folderWord)"
    }

    private var cornerRadius: CGFloat {
        windowState.isFullScreen ? 0 : Theme.radius
    }

    private var selectedRule: Rule? {
        guard let selection, let index = store.index(of: selection) else { return nil }
        return store.rules[index]
    }

    private var detail: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Spacer()
                PaneSwitcher(pane: $pane)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 8)

            Group {
                switch pane {
                case .activity:
                    ActivityView(store: store, engine: engine, rule: selectedRule)
                case .system:
                    SystemView(sampler: sampler)
                case .settings:
                    SettingsView(store: store, palette: palette)
                case .rule:
                    if let id = selection, let index = store.index(of: id) {
                        RuleEditorView(
                            rule: $store.rules[index],
                            store: store,
                            engine: engine,
                            onDelete: { deleteRule(id) }
                        )
                    } else {
                        NoSelectionView { addRule() }
                    }
                }
            }
        }
    }

    private func applyPaneRequest() {
        guard let request = store.paneRequest else { return }
        pane = DetailPane(rawValue: request.pane.capitalized) ?? .rule
        if let id = request.ruleID, store.rules.contains(where: { $0.id == id }) {
            selection = id
        } else if selection == nil {
            selection = store.rules.first?.id
        }
        store.paneRequest = nil
    }

    private func addRule() {
        let rule = store.addRule()
        selection = rule.id
        pane = .rule
    }

    private func deleteRule(_ id: UUID) {
        store.delete(id)
        selection = store.rules.first?.id
    }
}

private struct PaneSwitcher: View {
    @Binding var pane: RootView.DetailPane
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(RootView.DetailPane.allCases, id: \.self) { item in
                let selected = pane == item
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { pane = item }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.10))
                                    .matchedGeometryEffect(id: "pane", in: namespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.8))
    }
}

private struct NoSelectionView: View {
    var onAdd: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(theme.accent.opacity(0.10)).frame(width: 84, height: 84)
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(theme.gradient)
            }
            Text("Pick a rule")
                .font(.system(size: 13, weight: .semibold))
            Text("Select a rule on the left to edit it,\nor create a new one.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(action: onAdd) {
                PrimaryCapsuleLabel(text: "New rule", symbol: "plus")
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FooterView: View {
    @ObservedObject var store: RuleStore
    @Environment(\.theme) private var theme

    private var footerStatus: String {
        if store.isPaused { return "Watching paused" }
        if store.isEngineIdle { return "Idle · watching \(store.watchedFolders.count) folders" }
        return "Watching \(store.watchedFolders.count) folders"
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(store.isPaused ? theme.soft : (store.isEngineIdle ? Color.secondary : theme.accent))
                .frame(width: 6, height: 6)
            Text(footerStatus)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)

            Spacer()

            Text(LoginItemManager.shared.statusDescription)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(height: 32)
    }
}
