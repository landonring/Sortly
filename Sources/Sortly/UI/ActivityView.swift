import SwiftUI

struct ActivityView: View {
    @Environment(\.theme) private var theme
    @ObservedObject var store: RuleStore
    var engine: RuleEngine
    var rule: Rule?

    @State private var showAll = false

    private var entries: [ActivityEntry] {
        guard !showAll, let rule else { return store.activity }
        return store.activity.filter { $0.ruleID == rule.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            savedCard

            if let rule {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(rule.displayName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(showAll ? "Every rule" : "Just this rule")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)

                    ChipPicker(selection: $showAll, options: [false, true]) {
                        $0 ? "All rules" : "This rule"
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }

            if entries.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(entries) { entry in
                            ActivityRow(entry: entry) {
                                engine.undo(entry)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                }
            }
        }
    }

    /// Lifetime totals — for every rule, or just the selected one.
    private var savedCard: some View {
        let tally = isRuleOnly ? rule.map { store.stats.tally(for: $0.id) } : nil
        let files = tally?.count ?? store.stats.filesMoved
        let bytes = tally?.bytes ?? store.stats.bytesMoved

        return Group {
            if files > 0 {
                HStack(spacing: 0) {
                    metric(value: files.formatted(), label: "files sorted")
                    divider
                    metric(value: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file), label: "moved for you")
                    divider
                    metric(value: savedTime(files), label: "≈ time saved")
                }
                .padding(.vertical, 11)
                .padding(.horizontal, 14)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.accent.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.accent.opacity(0.18), lineWidth: 1))
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: 1, height: 26)
            .padding(.horizontal, 10)
    }

    private func metric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Four seconds of dragging a file where it belongs, per file.
    private func savedTime(_ files: Int) -> String {
        let seconds = files * 4
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().fill(theme.accent.opacity(0.10)).frame(width: 84, height: 84)
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 29, weight: .light))
                    .foregroundStyle(theme.gradient)
            }
            Text(isRuleOnly ? "Nothing for this rule yet" : "Nothing yet")
                .font(.system(size: 13, weight: .semibold))
            Text(isRuleOnly
                 ? "Files this rule moves show up here,\nand you can put them back with one click."
                 : "Every file this app moves shows up here,\nand you can put it back with one click.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var isRuleOnly: Bool { rule != nil && !showAll }
}

private struct ActivityRow: View {
    @Environment(\.theme) private var theme
    let entry: ActivityEntry
    var onUndo: () -> Void

    @State private var hovering = false

    private static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(tint.opacity(0.15)).frame(width: 22, height: 22)
                Image(systemName: entry.status.symbol)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.fileName)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(entry.undone ? "Put back" : entry.subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            Text(Self.relative.localizedString(for: entry.date, relativeTo: Date()))
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)

            if entry.status == .moved && !entry.undone {
                Button("Undo", action: onUndo)
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(theme.accent.opacity(0.12)))
                    .opacity(hovering ? 1 : 0)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(hovering ? Color.primary.opacity(0.05) : Color.clear)
        )
        .opacity(entry.undone ? 0.5 : 1)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }

    private var tint: Color {
        switch entry.status {
        case .moved: return theme.accent
        case .skipped: return .secondary
        case .failed: return .orange
        }
    }
}
