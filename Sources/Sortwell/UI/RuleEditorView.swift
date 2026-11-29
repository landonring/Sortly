import SwiftUI

struct RuleEditorView: View {
    @Environment(\.theme) private var theme
    @Binding var rule: Rule
    @ObservedObject var store: RuleStore
    var engine: RuleEngine
    var onDelete: () -> Void

    @State private var confirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                nameField
                sourceSection
                conditionSection
                destinationSection
                optionsSection
                previewCard
                footerRow
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Rule name", text: $rule.name)
                .textFieldStyle(.plain)
                .font(.system(size: 20, weight: .semibold))
            Text(rule.isEnabled ? "Active" : "Paused for this rule")
                .font(.system(size: 10.5))
                .foregroundStyle(rule.isEnabled ? Color.secondary : theme.accent)
        }
    }

    private var sources: [String] {
        rule.sourceFolders.isEmpty ? [""] : rule.sourceFolders
    }

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            FieldLabel(text: sources.count > 1 ? "When a file arrives in any of" : "When a file arrives in")

            ForEach(sources.indices, id: \.self) { index in
                FolderDropZone(
                    title: "Pick the folder to watch",
                    subtitle: "Drop the folder files land in — Desktop, Downloads, anything.",
                    path: sources[index],
                    tint: theme.accent,
                    onRemove: sources.count > 1 ? { removeSource(at: index) } : nil
                ) { newPath in
                    setSource(newPath, at: index)
                }
            }

            Button {
                rule.sourceFolders.append("")
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus").font(.system(size: 9, weight: .bold))
                    Text("Watch another folder").font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(theme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)
        }
    }

    private func setSource(_ path: String, at index: Int) {
        if rule.sourceFolders.isEmpty {
            rule.sourceFolders = [path]
        } else if rule.sourceFolders.indices.contains(index) {
            rule.sourceFolders[index] = path
        }
    }

    private func removeSource(at index: Int) {
        guard rule.sourceFolders.indices.contains(index) else { return }
        rule.sourceFolders.remove(at: index)
    }

    private var conditionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "That")
            ChipPicker(selection: $rule.matchKind, options: MatchKind.allCases, label: { $0.label })

            if rule.matchKind.needsPattern {
                HStack(spacing: 8) {
                    Image(systemName: rule.matchKind.symbol)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField(rule.matchKind.placeholder, text: $rule.pattern)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, design: .monospaced))
                    if !rule.pattern.isEmpty {
                        Button {
                            rule.pattern = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.9))
            }

            Text(rule.matchKind.hint)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
    }

    private var destinationSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            FieldLabel(text: "Move it to")
            FolderDropZone(
                title: "Pick the destination",
                subtitle: "Created automatically if it doesn't exist yet.",
                path: rule.destinationFolder,
                tint: theme.soft
            ) { newPath in
                rule.destinationFolder = newPath
            }
        }
    }

    private var optionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Options")

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Include subfolders").font(.system(size: 12))
                    Text("Most folders stay top-level only.")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Toggle("", isOn: $rule.includeSubfolders)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(theme.accent)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))

            HStack(spacing: 8) {
                Text("If that name already exists")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                ChipPicker(selection: $rule.conflictPolicy, options: ConflictPolicy.allCases, label: { $0.label })
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.04)))
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            FieldLabel(text: "Preview")
            Text(rule.sentence)
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.accent.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.accent.opacity(0.20), lineWidth: 1))
    }

    private var footerRow: some View {
        HStack {
            Button {
                confirmingDelete = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "trash").font(.system(size: 10, weight: .medium))
                    Text("Delete rule").font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(Color.red.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.red.opacity(0.10)))
            }
            .buttonStyle(.plain)

            Spacer()

            Text("Changes save as you type")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .alert("Delete this rule?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) { onDelete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your files stay where they are — only the rule is removed.")
        }
    }
}
