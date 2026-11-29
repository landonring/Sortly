import SwiftUI
import AppKit

/// The small floating window the update prompt appears in. It works whether or not the
/// main window is open, so a menu-bar-only user still sees that an update is ready.
@MainActor
final class UpdateWindowController {
    private var panel: NSWindow?

    func present(for state: UpdateState) {
        if panel == nil { panel = makePanel() }
        guard let panel else { return }
        let size = Self.size(for: state)
        if panel.contentView?.frame.size != size {
            panel.setContentSize(size)
        }
        NSApp.activate(ignoringOtherApps: true)
        if !panel.isVisible { panel.center() }
        panel.makeKeyAndOrderFront(nil)
    }

    /// Short states get a short window; the release-notes state needs room to breathe.
    private static func size(for state: UpdateState) -> NSSize {
        switch state {
        case .available:
            return NSSize(width: 540, height: 400)
        case .failed:
            return NSSize(width: 540, height: 210)
        case .downloading:
            return NSSize(width: 540, height: 190)
        case .idle, .checking, .upToDate, .installing:
            return NSSize(width: 540, height: 200)
        }
    }

    func dismiss() {
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSWindow {
        let size = NSSize(width: 540, height: 400)
        let panel = PanelWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .moveToActiveSpace]

        let hosting = NSHostingView(rootView: UpdateCard(checker: .shared))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        return panel
    }
}

struct UpdateCard: View {
    @ObservedObject var checker: UpdateChecker
    @ObservedObject private var palette = ThemePalette.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            content
            Spacer(minLength: 0)
            actions
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(Theme.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        .environment(\.theme, AccentTheme(accent: palette.accent, soft: palette.accentSoft))
    }

    private var header: some View {
        HStack(spacing: 12) {
            AppMark(size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch checker.state {
        case .idle:
            EmptyView()

        case .checking:
            HStack(spacing: 9) {
                ProgressView().controlSize(.small)
                Text("Asking GitHub for the latest release…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

        case .upToDate(let version):
            Text("You're running the newest version, \(version). Nothing to do.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

        case .available(let release):
            VStack(alignment: .leading, spacing: 10) {
                Text("You're on \(AppIdentity.currentVersion). Update to get the newest fixes and features.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !release.notes.isEmpty {
                    ScrollView {
                        Text(excerpt(release.notes))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: .infinity)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                }
            }

        case .downloading(let version, let progress):
            VStack(alignment: .leading, spacing: 9) {
                Text("Downloading Sortwell \(version)…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(palette.accent)
                Text(progress > 0 ? "\(Int(progress * 100))% — verified against its checksum once it lands." : "Starting…")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

        case .installing(let version):
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 9) {
                    ProgressView().controlSize(.small)
                    Text("Installing Sortwell \(version)…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Text("Sortwell will quit and reopen by itself. Your rules and history stay where they are.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

        case .failed(let message, _):
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var actions: some View {
        HStack(spacing: 8) {
            switch checker.state {
            case .available(let release):
                Button("Update Now") { checker.install(release) }
                    .buttonStyle(.plain)
                    .modifier(UpdateButtonStyle(kind: .primary, accent: palette.accent))

                Button("Later") { checker.dismiss() }
                    .buttonStyle(.plain)
                    .modifier(UpdateButtonStyle(kind: .secondary, accent: palette.accent))

                Button("Release Notes") { checker.openPage(release.pageURL) }
                    .buttonStyle(.plain)
                    .modifier(UpdateButtonStyle(kind: .quiet, accent: palette.accent))

            case .failed(_, let pageURL):
                if let pageURL {
                    Button("Open GitHub") { checker.openPage(pageURL) }
                        .buttonStyle(.plain)
                        .modifier(UpdateButtonStyle(kind: .primary, accent: palette.accent))
                    Button("Try Again") { checker.check(manual: true) }
                        .buttonStyle(.plain)
                        .modifier(UpdateButtonStyle(kind: .secondary, accent: palette.accent))
                } else {
                    Button("Try Again") { checker.check(manual: true) }
                        .buttonStyle(.plain)
                        .modifier(UpdateButtonStyle(kind: .primary, accent: palette.accent))
                }
                Button("Close") { checker.dismiss() }
                    .buttonStyle(.plain)
                    .modifier(UpdateButtonStyle(kind: .quiet, accent: palette.accent))

            case .upToDate:
                Button("Done") { checker.dismiss() }
                    .buttonStyle(.plain)
                    .modifier(UpdateButtonStyle(kind: .primary, accent: palette.accent))

            case .checking, .downloading, .installing, .idle:
                EmptyView()
            }
            Spacer(minLength: 0)
        }
    }

    private var title: String {
        switch checker.state {
        case .idle, .checking:
            return "Checking for updates"
        case .upToDate:
            return "Sortwell is up to date"
        case .available(let release):
            return "Sortwell \(release.version) is available"
        case .downloading(let version, _):
            return "Updating to Sortwell \(version)"
        case .installing(let version):
            return "Installing Sortwell \(version)"
        case .failed:
            return "Update couldn't finish"
        }
    }

    private var subtitle: String {
        switch checker.state {
        case .idle, .checking:
            return "From \(AppIdentity.repository) on GitHub"
        case .upToDate(let version):
            return "Version \(version)"
        case .available:
            return "A new release is ready to install"
        case .downloading:
            return "The app checks the download before it touches anything"
        case .installing:
            return "Nearly there"
        case .failed:
            return "Nothing on your Mac was changed"
        }
    }

    private func excerpt(_ notes: String) -> String {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 1400 else { return trimmed }
        return String(trimmed.prefix(1400)) + "…"
    }
}

private struct UpdateButtonStyle: ViewModifier {
    enum Kind { case primary, secondary, quiet }

    var kind: Kind
    var accent: Color

    func body(content: Content) -> some View {
        content
            .font(.system(size: 11.5, weight: kind == .primary ? .semibold : .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(background)
            )
    }

    private var foreground: Color {
        kind == .primary ? .white : (kind == .secondary ? .primary : .secondary)
    }

    private var background: Color {
        switch kind {
        case .primary: return accent
        case .secondary: return Color.primary.opacity(0.07)
        case .quiet: return .clear
        }
    }
}
