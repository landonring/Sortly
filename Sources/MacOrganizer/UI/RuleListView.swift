import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct RuleRail: View {
    @ObservedObject var store: RuleStore
    @Binding var selection: UUID?
    var onAdd: () -> Void

    @State private var draggingID: UUID?
    @State private var pendingDelete: Rule?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                FieldLabel(text: "Rules")
                Spacer()
                Text("\(store.rules.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
            }
            .padding(.horizontal, 16)
            .padding(.top, 15)
            .padding(.bottom, 9)

            if store.rules.isEmpty {
                EmptyRailView(onAdd: onAdd)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(store.rules.enumerated()), id: \.element.id) { index, rule in
                            RuleCard(
                                rule: $store.rules[index],
                                isSelected: selection == rule.id,
                                canMoveUp: index > 0,
                                canMoveDown: index < store.rules.count - 1,
                                onSelect: { selection = rule.id },
                                onDuplicate: {
                                    if let copy = store.duplicate(rule.id) { selection = copy.id }
                                },
                                onMove: { offset in store.moveRule(rule.id, by: offset) },
                                onDelete: { pendingDelete = rule },
                                onClearActivity: { store.clearActivity(for: rule.id) }
                            )
                            .onDrag {
                                draggingID = rule.id
                                return NSItemProvider(object: rule.id.uuidString as NSString)
                            }
                            .onDrop(
                                of: [UTType.text],
                                delegate: RuleDropDelegate(item: rule, store: store, draggingID: $draggingID)
                            )
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.bottom, 10)
                }
            }
        }
        .alert(
            "Delete “\(pendingDelete?.displayName ?? "this rule")”?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            )
        ) {
            Button("Delete", role: .destructive) {
                guard let rule = pendingDelete else { return }
                store.delete(rule.id)
                if selection == rule.id { selection = store.rules.first?.id }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Your files stay where they are — only the rule is removed.")
        }
    }
}

private struct RuleDropDelegate: DropDelegate {
    let item: Rule
    let store: RuleStore
    @Binding var draggingID: UUID?

    func dropEntered(info: DropInfo) {
        guard let draggingID,
              draggingID != item.id,
              let from = store.rules.firstIndex(where: { $0.id == draggingID }),
              let to = store.rules.firstIndex(where: { $0.id == item.id }) else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            store.rules.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

private struct RuleCard: View {
    @Environment(\.theme) private var theme
    @Binding var rule: Rule
    var isSelected: Bool
    var canMoveUp: Bool
    var canMoveDown: Bool
    var onSelect: () -> Void
    var onDuplicate: () -> Void
    var onMove: (Int) -> Void
    var onDelete: () -> Void
    var onClearActivity: () -> Void

    @State private var hovering = false
    @State private var renaming = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(kind: rule.matchKind, enabled: rule.isEnabled, size: 28)

            VStack(alignment: .leading, spacing: 1.5) {
                if renaming {
                    TextField("Rule name", text: $rule.name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .focused($nameFocused)
                        .onSubmit { renaming = false }
                        .onExitCommand { renaming = false }
                } else {
                    Text(rule.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                Text(rule.railSubtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 2)

            Toggle("", isOn: $rule.isEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(theme.accent)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isSelected ? Color.primary.opacity(0.10) : (hovering ? Color.primary.opacity(0.055) : Color.clear))
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Capsule()
                    .fill(theme.accent)
                    .frame(width: 3.5, height: 26)
                    .offset(x: 1)
                    .shadow(color: theme.accent.opacity(0.45), radius: 4)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture { onSelect() }
        .onChange(of: renaming) { isRenaming in
            guard isRenaming else { return }
            DispatchQueue.main.async { nameFocused = true }
        }
        .contextMenu {
            Button("Rename…") {
                onSelect()
                renaming = true
            }
            Button(rule.isEnabled ? "Turn Off" : "Turn On") {
                rule.isEnabled.toggle()
            }

            Divider()

            Button("Duplicate") { onDuplicate() }
            Button("Move Up") { onMove(-1) }
                .disabled(!canMoveUp)
            Button("Move Down") { onMove(1) }
                .disabled(!canMoveDown)

            Divider()

            Menu("Reveal Watched Folder") {
                ForEach(rule.cleanSources, id: \.self) { path in
                    Button((path as NSString).lastPathComponent) {
                        NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
                    }
                }
            }
            .disabled(rule.cleanSources.isEmpty)

            Button("Reveal Destination") {
                guard !rule.destinationFolder.isEmpty else { return }
                NSWorkspace.shared.open(URL(fileURLWithPath: rule.destinationFolder, isDirectory: true))
            }
            .disabled(rule.destinationFolder.isEmpty)

            Divider()

            Button("Clear This Rule's Activity") { onClearActivity() }

            Divider()

            Button("Delete…", role: .destructive) { onDelete() }
        }
        .opacity(rule.isEnabled ? 1 : 0.55)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.easeOut(duration: 0.15), value: isSelected)
    }
}

private struct EmptyRailView: View {
    var onAdd: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(theme.accent.opacity(0.10))
                    .frame(width: 78, height: 78)
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 27, weight: .light))
                    .foregroundStyle(theme.gradient)
            }
            Text("No rules yet")
                .font(.system(size: 12, weight: .semibold))
            Text("Point a rule at a folder and files\nsort themselves from then on.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onAdd) {
                PrimaryCapsuleLabel(text: "Add a rule", symbol: "plus")
            }
            .buttonStyle(.plain)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
        .padding(.top, 40)
    }
}
