import Foundation
import AppKit

struct SeenStamp: Codable, Equatable {
    var size: Int64
    var mtime: Double
}

private struct SeenIndexFile: Codable {
    var stamps: [String: SeenStamp] = [:]
    var swept: [String: String]?
}

/// Remembers which files have already been looked at, plus the rule setup that last
/// swept each folder, so a folder is only re-checked in full when a rule changes.
final class SeenIndex {
    private(set) var stamps: [String: SeenStamp] = [:]
    private(set) var sweptRules: [String: String] = [:]
    private var dirty = false

    func sweepSignature(for ruleID: String) -> String? { sweptRules[ruleID] }

    func resetSweeps() {
        guard !sweptRules.isEmpty else { return }
        sweptRules.removeAll()
        dirty = true
    }

    func markSwept(_ ruleID: String, _ signature: String) {
        guard sweptRules[ruleID] != signature else { return }
        sweptRules[ruleID] = signature
        dirty = true
    }

    func stamp(for path: String) -> SeenStamp? { stamps[path] }

    func set(_ path: String, _ stamp: SeenStamp?) {
        if let stamp {
            if stamps[path] != stamp {
                stamps[path] = stamp
                dirty = true
            }
        } else if stamps.removeValue(forKey: path) != nil {
            dirty = true
        }
    }

    func prune(folder: String, existing: Set<String>) {
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        let stale = stamps.keys.filter { $0.hasPrefix(prefix) && !existing.contains($0) }
        for key in stale { stamps.removeValue(forKey: key) }
        if !stale.isEmpty { dirty = true }
    }

    func takeDirty() -> Bool {
        defer { dirty = false }
        return dirty
    }

    func load(from url: URL) {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(SeenIndexFile.self, from: data) else { return }
        stamps = decoded.stamps
        sweptRules = decoded.swept ?? [:]
    }

    func save(to url: URL) {
        let payload = SeenIndexFile(stamps: stamps, swept: sweptRules)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

@MainActor
final class RuleEngine {
    private let store: RuleStore
    private let seen = SeenIndex()
    private var watchers: [String: FolderWatcher] = [:]
    private var observations: [String: Observation] = [:]
    private var recentDestinations: [String: Date] = [:]
    private var syncWork: DispatchWorkItem?
    private var rescanWork: DispatchWorkItem?
    private var persistWork: DispatchWorkItem?
    private var heartbeat: Timer?
    private var idleTicker: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var started = false
    private var lastActivity = Date()
    private var isIdle = false

    private struct Observation {
        var stamp: SeenStamp
        var date: Date
    }

    init(store: RuleStore) {
        self.store = store
    }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true
        seen.load(from: SupportPaths.indexFile)

        if !store.isPaused {
            syncWatchers()
            rescanAll()
        }

        scheduleHeartbeat(interval: 30)
        startIdleTicker()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleWake()
            }
        }
    }

    func persistNow() {
        sawIndexSave(force: true)
        store.saveNow()
    }

    private func handleWake() {
        guard !store.isPaused else { return }
        noteActivity()
        syncWatchers()
        rescanAll()
    }

    // MARK: - Idle

    /// Any sign of life cancels idle mode and puts the live watchers back.
    func noteActivity() {
        lastActivity = Date()
        if isIdle { exitIdle() }
    }

    func applyIdleSetting() {
        lastActivity = Date()
        if store.idleMinutes == 0, isIdle {
            exitIdle()
            return
        }
        evaluateIdle()
    }

    private func startIdleTicker() {
        idleTicker?.invalidate()
        idleTicker = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.evaluateIdle()
            }
        }
    }

    private func evaluateIdle() {
        guard !store.isPaused, store.idleMinutes > 0 else { return }
        guard !isIdle else { return }
        if Date().timeIntervalSince(lastActivity) >= Double(store.idleMinutes) * 60 {
            enterIdle()
        }
    }

    /// Drops the live FSEvents streams and slows the background scan right down.
    /// Files are still picked up, just on the next poll (or the moment a file lands
    /// if the app is woken again).
    private func enterIdle() {
        guard !isIdle else { return }
        isIdle = true
        store.isEngineIdle = true
        stopWatchers()
        scheduleHeartbeat(interval: 90)
    }

    private func exitIdle() {
        guard isIdle else { return }
        isIdle = false
        store.isEngineIdle = false
        scheduleHeartbeat(interval: 30)
        guard !store.isPaused else { return }
        syncWatchers()
        rescanAll()
    }

    private func scheduleHeartbeat(interval: TimeInterval) {
        heartbeat?.invalidate()
        heartbeat = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.rescanAll()
            }
        }
    }

    // MARK: - Rule changes

    /// Debounced reaction to edits so typing in the editor doesn't thrash watchers.
    func scheduleSync() {
        syncWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.syncWork = nil
            guard !self.store.isPaused else { return }
            self.noteActivity()
            self.syncWatchers()
            self.rescanAll()
        }
        syncWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Menu action: re-check every watched folder right now, including files that an
    /// earlier pass already looked at and left alone.
    func sweepNow() {
        guard !store.isPaused else { return }
        noteActivity()
        seen.resetSweeps()
        syncWatchers()
        rescanAll()
    }

    func applyPauseState() {
        if store.isPaused {
            stopWatchers()
        } else {
            noteActivity()
            syncWatchers()
            rescanAll()
        }
    }

    // MARK: - Watchers

    private func syncWatchers() {
        let wanted = Set(store.watchedFolders)
        for (path, watcher) in watchers where !wanted.contains(path) {
            watcher.stop()
            watchers.removeValue(forKey: path)
        }
        for path in wanted where watchers[path] == nil {
            let watcher = FolderWatcher(path: path) { [weak self] _ in
                Task { @MainActor in
                    self?.noteActivity()
                    self?.scheduleRescan(after: 0.35)
                }
            }
            if let watcher { watchers[path] = watcher }
        }
    }

    private func stopWatchers() {
        for watcher in watchers.values { watcher.stop() }
        watchers.removeAll()
    }

    private func scheduleRescan(after delay: TimeInterval) {
        rescanWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.rescanWork = nil
            guard !self.store.isPaused else { return }
            self.rescanAll()
        }
        rescanWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Scanning

    private func rescanAll() {
        guard !store.isPaused else { return }
        var grouped: [String: [Rule]] = [:]
        for rule in store.activeRules {
            for folder in rule.sourceFolders where !folder.isEmpty {
                grouped[folder, default: []].append(rule)
            }
        }
        for (folder, folderRules) in grouped {
            scan(folder: folder, rules: folderRules)
        }
        sawIndexSave(force: false)
    }

    private func scan(folder: String, rules: [Rule]) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory), isDirectory.boolValue else {
            return
        }

        // A rule whose setup changed since the last pass re-checks the whole folder,
        // so files that were already sitting there move too — not just new arrivals.
        let pendingSweeps = rules.filter { seen.sweepSignature(for: $0.id.uuidString) != $0.sweepSignature }
        let sweeping = !pendingSweeps.isEmpty

        let folderURL = URL(fileURLWithPath: folder, isDirectory: true)
        let recursive = rules.contains { $0.includeSubfolders }
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        let destinations = Set(rules.compactMap { rule -> String? in
            guard !rule.destinationFolder.isEmpty else { return nil }
            return standardized(rule.destinationFolder)
        })

        var files: [URL] = []
        if recursive {
            if let enumerator = FileManager.default.enumerator(
                at: folderURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) {
                for case let url as URL in enumerator where FileMatcher.isCandidate(url) {
                    files.append(url)
                }
            }
        } else {
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            )) ?? []
            files = contents.filter { FileMatcher.isCandidate($0) }
        }

        var needsRecheck = false
        var sawChange = false
        for url in files {
            let path = url.path
            if isInsideDestination(path, destinations: destinations) { continue }

            let values = try? url.resourceValues(forKeys: Set(keys))
            let size = Int64(values?.fileSize ?? 0)
            let modified = values?.contentModificationDate ?? .distantPast
            let stamp = SeenStamp(size: size, mtime: modified.timeIntervalSince1970)

            if !sweeping, seen.stamp(for: path) == stamp { continue }
            if !isStable(path: path, stamp: stamp, modified: modified) {
                needsRecheck = true
                continue
            }

            seen.set(path, stamp)
            sawChange = true
            apply(rules: rules, to: url)
            observations[path] = nil
        }

        for rule in pendingSweeps {
            seen.markSwept(rule.id.uuidString, rule.sweepSignature)
        }
        seen.prune(folder: folder, existing: Set(files.map(\.path)))
        sawIndexSave(force: false)

        if sawChange {
            // Deferred so waking from idle can't re-enter this scan.
            Task { @MainActor in self.noteActivity() }
        }
        if needsRecheck { scheduleRescan(after: 1.0) }
    }

    private func isInsideDestination(_ path: String, destinations: Set<String>) -> Bool {
        for destination in destinations where path.hasPrefix(destination + "/") {
            return true
        }
        return false
    }

    /// A file is only moved once its size and modification date have stopped changing,
    /// so a slow copy is never yanked out mid-write.
    private func isStable(path: String, stamp: SeenStamp, modified: Date) -> Bool {
        let now = Date()
        if now.timeIntervalSince(modified) > 3.0 {
            observations[path] = nil
            return true
        }
        if let previous = observations[path], previous.stamp == stamp, now.timeIntervalSince(previous.date) >= 0.5 {
            return true
        }
        observations[path] = Observation(stamp: stamp, date: now)
        return false
    }

    // MARK: - Moving

    private func apply(rules: [Rule], to url: URL) {
        for rule in rules where rule.isEnabled && rule.isRunnable {
            guard FileMatcher.matches(url: url, rule: rule) else { continue }
            move(file: url, rule: rule)
            return
        }
    }

    private func move(file url: URL, rule: Rule) {
        let fileManager = FileManager.default
        let destinationFolder = URL(fileURLWithPath: rule.destinationFolder, isDirectory: true)
        let sourceDirectory = url.deletingLastPathComponent().standardizedFileURL
        guard sourceDirectory.path != destinationFolder.standardizedFileURL.path else { return }

        if let recent = recentDestinations[url.path], Date().timeIntervalSince(recent) < 8 {
            store.log(ActivityEntry(
                fileName: url.lastPathComponent,
                ruleName: rule.displayName,
                ruleID: rule.id,
                originalPath: url.path,
                finalPath: url.path,
                destinationFolder: rule.destinationFolder,
                status: .skipped,
                note: "Loop protection — this file was just moved here."
            ))
            return
        }

        do {
            try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        } catch {
            store.log(ActivityEntry(
                fileName: url.lastPathComponent,
                ruleName: rule.displayName,
                ruleID: rule.id,
                originalPath: url.path,
                finalPath: url.path,
                destinationFolder: rule.destinationFolder,
                status: .failed,
                note: "Couldn't create the destination folder."
            ))
            return
        }

        var target = destinationFolder.appendingPathComponent(url.lastPathComponent)
        if fileManager.fileExists(atPath: target.path) {
            switch rule.conflictPolicy {
            case .skip:
                store.log(ActivityEntry(
                    fileName: url.lastPathComponent,
                    ruleName: rule.displayName,
                    ruleID: rule.id,
                    originalPath: url.path,
                    finalPath: target.path,
                    destinationFolder: rule.destinationFolder,
                    status: .skipped,
                    note: "A file named “\(url.lastPathComponent)” is already there."
                ))
                return
            case .replace:
                do {
                    try fileManager.removeItem(at: target)
                } catch {
                    store.log(ActivityEntry(
                        fileName: url.lastPathComponent,
                        ruleName: rule.displayName,
                        ruleID: rule.id,
                        originalPath: url.path,
                        finalPath: target.path,
                        destinationFolder: rule.destinationFolder,
                        status: .failed,
                        note: "Couldn't replace the existing file."
                    ))
                    return
                }
            case .keepBoth:
                target = uniqueDestination(for: target)
            }
        }

        let fileSize = ((try? fileManager.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0

        do {
            try fileManager.moveItem(at: url, to: target)
            recentDestinations[target.path] = Date()
            pruneRecentDestinations()
            store.log(ActivityEntry(
                fileName: url.lastPathComponent,
                ruleName: rule.displayName,
                ruleID: rule.id,
                originalPath: url.path,
                finalPath: target.path,
                destinationFolder: rule.destinationFolder,
                status: .moved,
                fileSize: fileSize
            ))
        } catch {
            store.log(ActivityEntry(
                fileName: url.lastPathComponent,
                ruleName: rule.displayName,
                ruleID: rule.id,
                originalPath: url.path,
                finalPath: target.path,
                destinationFolder: rule.destinationFolder,
                status: .failed,
                note: error.localizedDescription
            ))
        }
    }

    func undo(_ entry: ActivityEntry) {
        guard entry.status == .moved, !entry.undone else { return }
        let fileManager = FileManager.default
        let current = URL(fileURLWithPath: entry.finalPath)
        let original = URL(fileURLWithPath: entry.originalPath)

        guard fileManager.fileExists(atPath: current.path) else {
            store.markUndone(entry.id)
            store.log(ActivityEntry(
                fileName: entry.fileName,
                ruleName: entry.ruleName,
                ruleID: entry.ruleID,
                originalPath: entry.originalPath,
                finalPath: entry.finalPath,
                destinationFolder: entry.destinationFolder,
                status: .failed,
                note: "That file isn't where it was moved anymore."
            ))
            return
        }

        var target = original
        if fileManager.fileExists(atPath: target.path) {
            target = uniqueDestination(for: target)
        }

        do {
            try fileManager.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fileManager.moveItem(at: current, to: target)
            store.markUndone(entry.id)
            // The file is back where it came from; remember it so the rule doesn't
            // bounce it straight out again.
            if let values = try? target.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) {
                seen.set(target.path, SeenStamp(
                    size: Int64(values.fileSize ?? 0),
                    mtime: (values.contentModificationDate ?? Date()).timeIntervalSince1970
                ))
            }
            recentDestinations.removeValue(forKey: target.path)
        } catch {
            store.log(ActivityEntry(
                fileName: entry.fileName,
                ruleName: entry.ruleName,
                ruleID: entry.ruleID,
                originalPath: entry.originalPath,
                finalPath: entry.finalPath,
                destinationFolder: entry.destinationFolder,
                status: .failed,
                note: "Couldn't move it back: \(error.localizedDescription)"
            ))
        }
    }

    private func uniqueDestination(for url: URL) -> URL {
        let fileManager = FileManager.default
        let directory = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        var index = 2
        var candidate = url
        while fileManager.fileExists(atPath: candidate.path) {
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = directory.appendingPathComponent(name)
            index += 1
            if index > 9999 { break }
        }
        return candidate
    }

    private func pruneRecentDestinations() {
        let cutoff = Date().addingTimeInterval(-30)
        recentDestinations = recentDestinations.filter { $0.value > cutoff }
    }

    private func standardized(_ path: String) -> String {
        URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
    }

    // MARK: - Index persistence

    private func sawIndexSave(force: Bool) {
        if force {
            persistWork?.cancel()
            persistWork = nil
            seen.save(to: SupportPaths.indexFile)
            return
        }
        guard seen.takeDirty() else { return }
        persistWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.persistWork = nil
            self.seen.save(to: SupportPaths.indexFile)
        }
        persistWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }
}
