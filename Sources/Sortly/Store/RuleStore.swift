import Foundation
import Combine

enum SupportPaths {
    static var directory: URL {
        if let override = ProcessInfo.processInfo.environment["SORTLY_SUPPORT_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("Sortly", isDirectory: true)
    }

    static var rulesFile: URL { directory.appendingPathComponent("rules.json") }
    static var activityFile: URL { directory.appendingPathComponent("activity.json") }
    static var indexFile: URL { directory.appendingPathComponent("index.json") }
    static var statsFile: URL { directory.appendingPathComponent("stats.json") }
}

/// A request from the menu bar to bring the window up on a particular pane.
struct PaneRequest: Equatable {
    var id = UUID()
    var pane: String
    var ruleID: UUID?
}

@MainActor
final class RuleStore: ObservableObject {
    @Published var rules: [Rule] = [] {
        didSet {
            guard !isLoading else { return }
            scheduleSave()
            engine?.scheduleSync()
        }
    }

    @Published var activity: [ActivityEntry] = [] {
        didSet {
            guard !isLoading else { return }
            scheduleSave()
        }
    }

    @Published var isPaused: Bool = false {
        didSet {
            guard !isLoading else { return }
            UserDefaults.standard.set(isPaused, forKey: Self.pausedKey)
            engine?.applyPauseState()
        }
    }

    /// Minutes of quiet before the engine stops listening live. 0 disables it.
    @Published var idleMinutes: Int = 5 {
        didSet {
            guard !isLoading else { return }
            UserDefaults.standard.set(idleMinutes, forKey: Self.idleKey)
            engine?.applyIdleSetting()
        }
    }

    /// Set by the engine when it has gone quiet.
    @Published var isEngineIdle: Bool = false

    /// Lifetime sorting totals, kept even when the activity log is cleared.
    @Published var stats = SortingStats()

    /// Set by the menu bar; the window applies it and clears it.
    @Published var paneRequest: PaneRequest?

    weak var engine: RuleEngine?

    private static let pausedKey = "Sortly.isPaused"
    private static let idleKey = "Sortly.idleMinutes"
    private static let maxActivity = 500
    private var isLoading = false
    private var saveWork: DispatchWorkItem?

    init() {
        LegacyMigration.runIfNeeded()
        load()
    }

    // MARK: - Persistence

    func load() {
        isLoading = true
        defer { isLoading = false }

        try? FileManager.default.createDirectory(at: SupportPaths.directory, withIntermediateDirectories: true)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: SupportPaths.rulesFile),
           let decoded = try? decoder.decode([Rule].self, from: data) {
            rules = decoded
        }
        if let data = try? Data(contentsOf: SupportPaths.activityFile),
           let decoded = try? decoder.decode([ActivityEntry].self, from: data) {
            activity = decoded
        }
        if let data = try? Data(contentsOf: SupportPaths.statsFile),
           let decoded = try? decoder.decode(SortingStats.self, from: data) {
            stats = decoded
        }
        isPaused = UserDefaults.standard.bool(forKey: Self.pausedKey)
        if UserDefaults.standard.object(forKey: Self.idleKey) != nil {
            idleMinutes = UserDefaults.standard.integer(forKey: Self.idleKey)
        }
        if let override = ProcessInfo.processInfo.environment["SORTLY_IDLE_MINUTES"], let minutes = Int(override) {
            idleMinutes = minutes
        }
    }

    func saveNow() {
        saveWork?.cancel()
        saveWork = nil
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: SupportPaths.directory, withIntermediateDirectories: true)
        if let data = try? encoder.encode(rules) {
            try? data.write(to: SupportPaths.rulesFile, options: .atomic)
        }
        if let data = try? encoder.encode(activity) {
            try? data.write(to: SupportPaths.activityFile, options: .atomic)
        }
        if let data = try? encoder.encode(stats) {
            try? data.write(to: SupportPaths.statsFile, options: .atomic)
        }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.saveWork = nil
            self.saveNow()
        }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    // MARK: - Rules

    @discardableResult
    func addRule() -> Rule {
        var rule = Rule()
        rule.name = "New rule"
        rules.append(rule)
        return rule
    }

    func delete(_ id: UUID) {
        rules.removeAll { $0.id == id }
    }

    /// Copies a rule, folders and all, right below the original.
    @discardableResult
    func duplicate(_ id: UUID) -> Rule? {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return nil }
        var copy = rules[index]
        copy.id = UUID()
        copy.name = "\(rules[index].displayName) copy"
        rules.insert(copy, at: index + 1)
        return copy
    }

    func moveRule(_ id: UUID, by offset: Int) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        let target = index + offset
        guard rules.indices.contains(target) else { return }
        rules.swapAt(index, target)
    }

    func index(of id: UUID) -> Int? {
        rules.firstIndex { $0.id == id }
    }

    var activeRules: [Rule] {
        rules.filter { $0.isEnabled && $0.isRunnable }
    }

    var activeRuleCount: Int { activeRules.count }

    var watchedFolders: [String] {
        Array(Set(activeRules.flatMap(\.sourceFolders).filter { !$0.isEmpty })).sorted()
    }

    // MARK: - Activity

    func log(_ entry: ActivityEntry) {
        activity.insert(entry, at: 0)
        if activity.count > Self.maxActivity {
            activity.removeLast(activity.count - Self.maxActivity)
        }
        if entry.status == .moved {
            stats.record(ruleID: entry.ruleID, bytes: entry.fileSize, date: entry.date)
        }
    }

    func markUndone(_ id: UUID) {
        guard let index = activity.firstIndex(where: { $0.id == id }) else { return }
        activity[index].undone = true
        stats.unrecord(ruleID: activity[index].ruleID, bytes: activity[index].fileSize)
    }

    func clearActivity() {
        activity.removeAll()
    }

    func clearActivity(for ruleID: UUID) {
        activity.removeAll { $0.ruleID == ruleID }
    }
}
