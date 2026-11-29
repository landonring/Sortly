import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var store: RuleStore
    @ObservedObject var palette: ThemePalette

    @State private var launchAtLogin = LoginItemManager.shared.isEnabled
    @State private var loginNote: String?
    @State private var confirmingClear = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                appearanceSection
                idleSection
                generalSection
                aboutSection
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .alert("Clear all activity?", isPresented: $confirmingClear) {
            Button("Clear", role: .destructive) { store.clearActivity() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The log and its Undo history go away. Your lifetime totals stay.")
        }
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            FieldLabel(text: "Colors")

            HStack(spacing: 10) {
                ForEach(ThemePalette.presets) { preset in
                    Button {
                        palette.apply(preset)
                    } label: {
                        Circle()
                            .fill(preset.gradient)
                            .frame(width: 26, height: 26)
                            .overlay(
                                Circle().strokeBorder(.white.opacity(0.30), lineWidth: 1)
                            )
                            .overlay {
                                if palette.isCurrent(preset) {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                }

                Spacer()

                Button("Reset") { palette.reset() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 18) {
                ColorPicker("Accent", selection: $palette.accent, supportsOpacity: false)
                    .font(.system(size: 11.5))
                ColorPicker("Second color", selection: $palette.accentSoft, supportsOpacity: false)
                    .font(.system(size: 11.5))
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.9))
        }
    }

    // MARK: - Idle

    private var idleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Idle")
            Text("After this long with nothing new in any watched folder, the app stops listening for live changes and checks every 90 seconds instead. Any new file wakes it straight back up.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ChipPicker(selection: $store.idleMinutes, options: [0, 1, 5, 15, 30, 60]) { minutes in
                minutes == 0 ? "Never" : "\(minutes) min"
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(store.isPaused ? palette.accentSoft : (store.isEngineIdle ? Color.secondary : palette.accent))
                    .frame(width: 6, height: 6)
                Text(idleStatus)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var idleStatus: String {
        if store.isPaused { return "Watching paused — nothing is being checked." }
        if store.isEngineIdle { return "Idle right now — polling every 90 seconds." }
        if store.idleMinutes == 0 { return "Always listening for changes." }
        return "Active — listening for changes."
    }

    // MARK: - General

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            FieldLabel(text: "General")

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Open at login").font(.system(size: 12))
                    Text(LoginItemManager.shared.statusDescription)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Toggle("", isOn: $launchAtLogin)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(palette.accent)
                    .onChange(of: launchAtLogin) { enabled in
                        loginNote = LoginItemManager.shared.setEnabled(enabled)
                    }
            }
            .padding(11)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))

            if let loginNote {
                Text(loginNote)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Button("Reveal Data Folder") {
                    NSWorkspace.shared.open(SupportPaths.directory)
                }
                Button("Clear All Activity") {
                    confirmingClear = true
                }
                .disabled(store.activity.isEmpty)
                Spacer()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.accent)
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(text: "About")
            HStack(spacing: 10) {
                Text("Sortwell \(version) · runs in the menu bar")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button("Check for Updates…") {
                    UpdateChecker.shared.check(manual: true)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.accent)
            }
            Text("Rules, activity and totals live in ~/Library/Application Support/Sortwell.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.0"
    }
}
