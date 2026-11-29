import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct VibrancyBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
    }
}

struct AppMark: View {
    var size: CGFloat = 28
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(theme.gradient)
            .overlay(
                Image(systemName: "tray.2.fill")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .strokeBorder(.white.opacity(0.24), lineWidth: 0.8)
            )
            .shadow(color: theme.accent.opacity(0.35), radius: 7, y: 2)
            .frame(width: size, height: size)
    }
}

struct WindowButtons: View {
    var onClose: () -> Void
    var onMinimize: () -> Void
    var onFullScreen: () -> Void
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            circle(style: AnyShapeStyle(theme.soft), symbol: "xmark", help: "Hide window", action: onClose)
            circle(style: AnyShapeStyle(theme.accent), symbol: "minus", help: "Minimize", action: onMinimize)
            circle(style: AnyShapeStyle(theme.gradient), symbol: "arrow.up.left.and.arrow.down.right", help: "Full screen", action: onFullScreen)
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }

    private func circle(style: AnyShapeStyle, symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(style)
                Circle().strokeBorder(.black.opacity(0.10), lineWidth: 0.5)
                Image(systemName: symbol)
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.black.opacity(0.55))
                    .opacity(hovering ? 1 : 0)
            }
            .frame(width: 12, height: 12)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Catches a double-click anywhere in the header that isn't a button, and keeps the
/// rest of the bar draggable because the window moves itself.
struct TitleBarDragHandler: NSViewRepresentable {
    var onDoubleClick: () -> Void

    final class Catcher: NSView {
        var onDoubleClick: () -> Void = {}
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                onDoubleClick()
            } else {
                super.mouseDown(with: event)
            }
        }
    }

    func makeNSView(context: Context) -> Catcher {
        let view = Catcher()
        view.onDoubleClick = onDoubleClick
        return view
    }

    func updateNSView(_ nsView: Catcher, context: Context) {
        nsView.onDoubleClick = onDoubleClick
    }
}

struct PauseButton: View {
    var isPaused: Bool
    var action: () -> Void
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 9, weight: .bold))
                Text(isPaused ? "Resume" : "Pause")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .foregroundStyle(isPaused ? theme.accent : Color.primary.opacity(0.85))
            .padding(.horizontal, 11)
            .padding(.vertical, 5.5)
            .background(
                Capsule().fill(isPaused ? theme.accent.opacity(0.15) : Color.primary.opacity(hovering ? 0.11 : 0.06))
            )
            .overlay(
                Capsule().strokeBorder(isPaused ? theme.accent.opacity(0.32) : Theme.hairline, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(isPaused ? "Start watching folders again" : "Stop moving files")
    }
}

struct AddButton: View {
    var action: () -> Void
    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(theme.gradient))
                .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.8))
                .shadow(color: theme.accent.opacity(hovering ? 0.5 : 0.25), radius: hovering ? 9 : 5, y: 2)
                .scaleEffect(hovering ? 1.06 : 1)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: hovering)
        .help("Add a rule")
    }
}

struct IconBadge: View {
    var kind: MatchKind
    var enabled: Bool = true
    var size: CGFloat = 30
    @Environment(\.theme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
            .fill(fillStyle)
            .overlay(
                Image(systemName: kind.symbol)
                    .font(.system(size: size * 0.40, weight: .semibold))
                    .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                    .strokeBorder(.white.opacity(enabled ? 0.22 : 0.10), lineWidth: 0.7)
            )
            .shadow(color: theme.accent.opacity(enabled ? 0.30 : 0), radius: 5, y: 1)
            .frame(width: size, height: size)
    }

    private var fillStyle: AnyShapeStyle {
        enabled
            ? AnyShapeStyle(theme.gradient)
            : AnyShapeStyle(Color.secondary.opacity(0.25))
    }
}

struct FieldLabel: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .bold))
            .tracking(1.3)
            .foregroundStyle(.secondary)
    }
}

struct ChipPicker<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [Value]
    @Environment(\.theme) private var theme
    var label: (Value) -> String
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selection = option
                    }
                } label: {
                    Text(label(option))
                        .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.white : Color.primary.opacity(0.7))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background {
                            if isSelected {
                                Capsule().fill(theme.gradient)
                                    .matchedGeometryEffect(id: "chip", in: namespace)
                            } else {
                                Capsule().fill(Color.primary.opacity(0.055))
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.primary.opacity(0.04)))
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.8))
    }
}

struct FolderDropZone: View {
    var title: String
    var subtitle: String
    var path: String
    var tint: Color
    var onRemove: (() -> Void)? = nil
    var onChange: (String) -> Void

    @State private var targeted = false

    var body: some View {
        HStack(spacing: 6) {
            zone
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Stop watching this folder")
            }
        }
    }

    private var zone: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 38, height: 38)
                Image(systemName: path.isEmpty ? "folder.badge.plus" : "folder.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(path.isEmpty ? title : (path as NSString).lastPathComponent)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text(path.isEmpty ? subtitle : abbreviatedPath(path))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 6)

            Text(path.isEmpty ? "Drop or choose" : "Change")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 0.7))
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(targeted ? tint.opacity(0.13) : Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    targeted ? tint : Theme.hairline,
                    style: StrokeStyle(lineWidth: targeted ? 1.4 : 1, dash: path.isEmpty ? [4, 4] : [])
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture { chooseFolder() }
        .onDrop(of: [UTType.fileURL], isTargeted: $targeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                var isDirectory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                    return
                }
                let resolved = url.standardizedFileURL.path
                DispatchQueue.main.async { onChange(resolved) }
            }
            return true
        }
        .scaleEffect(targeted ? 1.008 : 1)
        .animation(.spring(response: 0.28, dampingFraction: 0.75), value: targeted)
        .help(path.isEmpty ? subtitle : path)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = title
        panel.directoryURL = path.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            onChange(url.standardizedFileURL.path)
        }
    }
}

struct PrimaryCapsuleLabel: View {
    var text: String
    var symbol: String
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 9.5, weight: .bold))
            Text(text).font(.system(size: 11.5, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(theme.gradient))
    }
}
