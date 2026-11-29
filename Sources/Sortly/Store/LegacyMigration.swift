import Foundation

/// Takes over a Mac Organizer install the first time Sortly runs: rules, activity,
/// totals and appearance settings move across, and the old support folder is retired.
///
/// The installer does the same job with shell commands, so this is the path for people
/// who drag Sortly into /Applications or update from inside the app. Every step is
/// idempotent — once the old folder is gone, these calls do nothing.
enum LegacyMigration {
    static let legacyFolderName = "Mac Organizer"
    static let legacyDomain = "com.landonring.macorganizer"

    static func runIfNeeded() {
        adoptSupportFolder()
        adoptDefaults()
    }

    private static func supportBase() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    }

    private static func adoptSupportFolder() {
        // A test or power user pointed Sortly somewhere else; don't rummage through their home.
        guard ProcessInfo.processInfo.environment["SORTLY_SUPPORT_DIR"] == nil else { return }
        let fileManager = FileManager.default
        guard let base = supportBase() else { return }

        let legacy = base.appendingPathComponent(legacyFolderName, isDirectory: true)
        let current = base.appendingPathComponent("Sortly", isDirectory: true)
        guard fileManager.fileExists(atPath: legacy.path) else { return }

        if !hasRules(in: current) {
            // Nothing of Sortly's own to protect — an empty rule list doesn't count.
            let contents = (try? fileManager.contentsOfDirectory(atPath: current.path)) ?? []
            if !contents.isEmpty {
                let backup = current.appendingPathComponent(".before-migration", isDirectory: true)
                try? fileManager.createDirectory(at: backup, withIntermediateDirectories: true)
                for name in contents {
                    try? fileManager.moveItem(
                        at: current.appendingPathComponent(name),
                        to: backup.appendingPathComponent(name)
                    )
                }
            } else {
                try? fileManager.removeItem(at: current)
            }
            try? fileManager.moveItem(at: legacy, to: current)
            return
        }

        // Sortly already has rules of its own. Keep them and park the old files beside them
        // rather than merging two rule lists behind the user's back.
        let parked = current.appendingPathComponent("imported-from-mac-organizer", isDirectory: true)
        try? fileManager.createDirectory(at: parked, withIntermediateDirectories: true)
        let files = (try? fileManager.contentsOfDirectory(at: legacy, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            try? fileManager.moveItem(at: file, to: parked.appendingPathComponent(file.lastPathComponent))
        }
        try? fileManager.removeItem(at: legacy)
    }

    /// The old app's colours, pause state and idle timeout live in its own defaults
    /// domain; carry them over to the keys Sortly reads.
    /// A folder holding only an empty `rules.json` is treated as untouched.
    private static func hasRules(in directory: URL) -> Bool {
        let url = directory.appendingPathComponent("rules.json")
        guard let data = try? Data(contentsOf: url),
              let rules = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return false
        }
        return !rules.isEmpty
    }

    private static func adoptDefaults() {
        let defaults = UserDefaults.standard
        guard let old = defaults.persistentDomain(forName: legacyDomain) else { return }

        let pairs = [
            ("MacOrganizer.isPaused", "Sortly.isPaused"),
            ("MacOrganizer.idleMinutes", "Sortly.idleMinutes"),
            ("MacOrganizer.accentRGB", "Sortly.accentRGB"),
            ("MacOrganizer.accentSoftRGB", "Sortly.accentSoftRGB")
        ]
        for (oldKey, newKey) in pairs where defaults.object(forKey: newKey) == nil {
            if let value = old[oldKey] { defaults.set(value, forKey: newKey) }
        }
    }
}
