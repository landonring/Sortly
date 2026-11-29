import SwiftUI
import AppKit

struct ThemePreset: Identifiable, Equatable {
    let id: String
    let name: String
    let accentRGB: [Double]
    let softRGB: [Double]

    var accent: Color { Color(red: accentRGB[0], green: accentRGB[1], blue: accentRGB[2]) }
    var soft: Color { Color(red: softRGB[0], green: softRGB[1], blue: softRGB[2]) }
    var gradient: LinearGradient {
        LinearGradient(colors: [accent, soft], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The app's two accent colours, editable from Settings and remembered between launches.
final class ThemePalette: ObservableObject {
    static let shared = ThemePalette()

    @Published var accent: Color { didSet { persist() } }
    @Published var accentSoft: Color { didSet { persist() } }

    static let presets: [ThemePreset] = [
        ThemePreset(id: "indigo", name: "Indigo", accentRGB: [0.38, 0.47, 1.0], softRGB: [0.63, 0.42, 1.0]),
        ThemePreset(id: "ocean", name: "Ocean", accentRGB: [0.13, 0.55, 0.95], softRGB: [0.20, 0.75, 0.85]),
        ThemePreset(id: "sunset", name: "Sunset", accentRGB: [0.98, 0.45, 0.28], softRGB: [0.95, 0.30, 0.55]),
        ThemePreset(id: "forest", name: "Forest", accentRGB: [0.16, 0.62, 0.42], softRGB: [0.35, 0.78, 0.45]),
        ThemePreset(id: "graphite", name: "Graphite", accentRGB: [0.42, 0.45, 0.52], softRGB: [0.62, 0.66, 0.74])
    ]

    private static let accentKey = "Sortly.accentRGB"
    private static let softKey = "Sortly.accentSoftRGB"

    init() {
        // A Mac Organizer install may still own the chosen colours.
        LegacyMigration.runIfNeeded()
        accent = Self.load(key: Self.accentKey) ?? Self.presets[0].accent
        accentSoft = Self.load(key: Self.softKey) ?? Self.presets[0].soft
    }

    func apply(_ preset: ThemePreset) {
        accent = preset.accent
        accentSoft = preset.soft
    }

    func reset() {
        apply(Self.presets[0])
    }

    func isCurrent(_ preset: ThemePreset) -> Bool {
        matches(accent, preset.accentRGB) && matches(accentSoft, preset.softRGB)
    }

    private func matches(_ color: Color, _ rgb: [Double]) -> Bool {
        guard let components = color.rgbComponents, rgb.count == 3 else { return false }
        return abs(components.0 - rgb[0]) < 0.02
            && abs(components.1 - rgb[1]) < 0.02
            && abs(components.2 - rgb[2]) < 0.02
    }

    private func persist() {
        if let components = accent.rgbComponents {
            UserDefaults.standard.set([components.0, components.1, components.2], forKey: Self.accentKey)
        }
        if let components = accentSoft.rgbComponents {
            UserDefaults.standard.set([components.0, components.1, components.2], forKey: Self.softKey)
        }
    }

    private static func load(key: String) -> Color? {
        guard let values = UserDefaults.standard.array(forKey: key) as? [Double], values.count == 3 else { return nil }
        return Color(red: values[0], green: values[1], blue: values[2])
    }
}

/// The live accent colours, handed down through the environment so every view that
/// draws with them is invalidated the moment the user picks a new colour. Reading a
/// global static instead would leave views showing the old colour until relaunch.
struct AccentTheme: Equatable {
    var accent: Color
    var soft: Color

    var gradient: LinearGradient {
        LinearGradient(colors: [accent, soft], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private struct AccentThemeKey: EnvironmentKey {
    static let defaultValue = AccentTheme(
        accent: ThemePalette.presets[0].accent,
        soft: ThemePalette.presets[0].soft
    )
}

extension EnvironmentValues {
    var theme: AccentTheme {
        get { self[AccentThemeKey.self] }
        set { self[AccentThemeKey.self] = newValue }
    }
}

enum Theme {
    static var accent: Color { ThemePalette.shared.accent }
    static var accentSoft: Color { ThemePalette.shared.accentSoft }
    static let radius: CGFloat = 22
    static let hairline = Color.primary.opacity(0.09)

    static var gradient: LinearGradient {
        LinearGradient(colors: [accent, accentSoft], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension Color {
    var rgbComponents: (Double, Double, Double)? {
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return (Double(nsColor.redComponent), Double(nsColor.greenComponent), Double(nsColor.blueComponent))
    }
}
