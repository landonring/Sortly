import Foundation
import AppKit
import Combine
import CryptoKit

/// Where the app looks for new versions. If the repository ever moves, change these two lines.
enum AppIdentity {
    static let repository = "landonring/Sortwell"
    static let bundleName = "Sortwell.app"

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    static var releasesAPI: URL {
        URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    }

    static var releasesPage: URL {
        URL(string: "https://github.com/\(repository)/releases/latest")!
    }
}

/// A published release that is newer than the copy of the app that's running.
struct ReleaseInfo: Equatable {
    let version: String
    let notes: String
    let packageURL: URL?
    let checksumsURL: URL?
    let pageURL: URL
}

enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(version: String)
    case available(ReleaseInfo)
    case downloading(version: String, progress: Double)
    case installing(version: String)
    case failed(message: String, pageURL: URL?)
}

enum UpdateError: LocalizedError {
    case network(String)
    case badResponse
    case missingChecksum
    case checksumMismatch
    case unpackFailed(String)
    case signatureFailed(String)
    case notWritable(String)
    case translocated
    case toolFailed(String)

    var errorDescription: String? {
        switch self {
        case .network(let detail):
            return "Couldn't reach GitHub. \(detail)"
        case .badResponse:
            return "GitHub didn't answer as expected. Try again in a moment."
        case .missingChecksum:
            return "This release has no published checksum, so the download couldn't be verified."
        case .checksumMismatch:
            return "The download didn't match its published checksum, so nothing was installed."
        case .unpackFailed(let detail):
            return "The download couldn't be unpacked. \(detail)"
        case .signatureFailed(let detail):
            return "The downloaded app's signature didn't verify. \(detail)"
        case .notWritable(let path):
            return "Sortwell can't replace itself in \(path). Move it to /Applications, or reinstall with install.sh."
        case .translocated:
            return "macOS is running Sortwell from a temporary location. Reinstall with install.sh to turn on in-app updates."
        case .toolFailed(let detail):
            return detail
        }
    }
}

/// Compares `1.2.10` style version numbers, and tolerates a leading `v`.
enum Version {
    static func normalized(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") {
            value.removeFirst()
        }
        return value
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        compare(candidate, current) == .orderedDescending
    }

    static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = parts(lhs)
        let right = parts(rhs)
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b ? .orderedDescending : .orderedAscending }
        }
        return .orderedSame
    }

    private static func parts(_ value: String) -> [Int] {
        value
            .split(whereSeparator: { $0 == "." || $0 == "-" || $0 == "+" })
            .map { Int($0.prefix(while: { $0.isNumber })) ?? 0 }
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    @Published private(set) var state: UpdateState = .idle

    /// The prompt is hidden only while nothing is going on.
    var showsPrompt: Bool {
        if case .idle = state { return false }
        return true
    }

    private var timer: Timer?
    private var busy = false
    private static var activeDownloader: ProgressDownloader?

    // MARK: - Scheduling

    /// One check a few seconds after launch, then every six hours.
    func startAutomaticChecks() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check(manual: false) }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 10 * 1_000_000_000)
            self.check(manual: false)
        }
    }

    func dismiss() {
        switch state {
        case .downloading, .installing:
            return
        default:
            state = .idle
        }
    }

    func openPage(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    // MARK: - Checking

    func check(manual: Bool) {
        guard !busy else { return }
        busy = true
        if manual { state = .checking }

        Task { @MainActor in
            defer { self.busy = false }
            do {
                guard let release = try await Self.fetchLatestRelease() else {
                    self.state = manual ? .upToDate(version: AppIdentity.currentVersion) : .idle
                    return
                }
                self.state = .available(release)
            } catch {
                self.state = manual
                    ? .failed(message: Self.message(for: error), pageURL: AppIdentity.releasesPage)
                    : .idle
            }
        }
    }

    static func fetchLatestRelease() async throws -> ReleaseInfo? {
        var request = URLRequest(url: AppIdentity.releasesAPI)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Sortwell/\(AppIdentity.currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw UpdateError.badResponse
            }
            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            guard release.draft != true, release.prerelease != true else { return nil }

            let version = Version.normalized(release.tag_name)
            guard Version.isNewer(version, than: AppIdentity.currentVersion) else { return nil }

            let expected = "Sortwell-\(version).zip"
            let package = release.assets.first { $0.name == expected }
                ?? release.assets.first { $0.name.hasSuffix(".zip") }
            let checksums = release.assets.first { $0.name == "SHA256SUMS" }

            return ReleaseInfo(
                version: version,
                notes: release.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                packageURL: package?.browser_download_url,
                checksumsURL: checksums?.browser_download_url,
                pageURL: release.html_url
            )
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.network(error.localizedDescription)
        }
    }

    // MARK: - Installing

    func install(_ release: ReleaseInfo) {
        guard !busy else { return }
        guard let packageURL = release.packageURL else {
            state = .failed(
                message: "This release doesn't include a Sortwell package yet. You can download it from GitHub.",
                pageURL: release.pageURL
            )
            return
        }

        busy = true
        state = .downloading(version: release.version, progress: 0)

        Task { @MainActor in
            do {
                let work = try Self.makeWorkDirectory()
                let zip = try await Self.download(packageURL, into: work) { fraction in
                    Task { @MainActor in
                        guard case .downloading(let version, _) = self.state else { return }
                        self.state = .downloading(version: version, progress: fraction)
                    }
                }
                try await Self.verifyChecksum(of: zip, release: release)
                let staged = try Self.unpack(zip: zip, into: work)
                try Self.verifySignature(staged)
                self.state = .installing(version: release.version)
                try Self.handOffToInstaller(staged: staged, workDirectory: work, page: release.pageURL)
                self.busy = false
                NSApp.terminate(nil)
            } catch {
                self.busy = false
                self.state = .failed(message: Self.message(for: error), pageURL: release.pageURL)
            }
        }
    }

    // MARK: - Download and verify

    private static func download(
        _ url: URL,
        into directory: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let destination = directory.appendingPathComponent(url.lastPathComponent)
        let downloader = ProgressDownloader(destination: destination, onProgress: progress)
        activeDownloader = downloader
        defer { activeDownloader = nil }
        do {
            return try await downloader.download(url)
        } catch let error as UpdateError {
            throw error
        } catch {
            throw UpdateError.network(error.localizedDescription)
        }
    }

    private static func verifyChecksum(of zip: URL, release: ReleaseInfo) async throws {
        guard let checksumsURL = release.checksumsURL else { throw UpdateError.missingChecksum }
        let (data, response) = try await URLSession.shared.data(from: checksumsURL)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.badResponse }
        let text = String(decoding: data, as: UTF8.self)
        guard let expected = parseChecksums(text)[zip.lastPathComponent] else {
            throw UpdateError.missingChecksum
        }
        guard sha256Hex(of: zip).caseInsensitiveCompare(expected) == .orderedSame else {
            throw UpdateError.checksumMismatch
        }
    }

    /// Reads the same `SHA256SUMS` file the terminal installer uses (`<hash>  <file>`).
    static func parseChecksums(_ text: String) -> [String: String] {
        var map: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard parts.count >= 2, parts[0].count == 64 else { continue }
            var name = parts[1]
            if name.hasPrefix("*") { name.removeFirst() }
            map[name] = parts[0]
        }
        return map
    }

    private static func sha256Hex(of url: URL) -> String {
        guard let data = try? Data(contentsOf: url) else { return "" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func unpack(zip: URL, into directory: URL) throws -> URL {
        let target = directory.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let result = try run("/usr/bin/ditto", ["-x", "-k", zip.path, target.path])
        guard result.status == 0 else { throw UpdateError.unpackFailed(result.output) }
        let expected = target.appendingPathComponent(AppIdentity.bundleName, isDirectory: true)
        if FileManager.default.fileExists(atPath: expected.path) { return expected }
        // A renamed bundle still updates: take whatever .app the archive contains.
        let contents = (try? FileManager.default.contentsOfDirectory(at: target, includingPropertiesForKeys: nil)) ?? []
        guard let found = contents.first(where: { $0.pathExtension == "app" }) else {
            throw UpdateError.unpackFailed("The download didn't contain an app bundle.")
        }
        return found
    }

    private static func verifySignature(_ app: URL) throws {
        let result = try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
        guard result.status == 0 else { throw UpdateError.signatureFailed(result.output) }
    }

    // MARK: - Swapping the app

    /// A tiny script that waits for this process to quit, swaps the bundles, removes the
    /// quarantine flag and reopens the app. Replacing a running bundle in place is the part
    /// that can't be done from inside the process that's being replaced.
    private static func handOffToInstaller(staged: URL, workDirectory: URL, page: URL) throws {
        let destination = Bundle.main.bundleURL
        if destination.path.contains("AppTranslocation") { throw UpdateError.translocated }
        let parent = destination.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            throw UpdateError.notWritable(parent.path)
        }

        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SortwellUpdate-\(UUID().uuidString).sh")

        let script = """
        #!/bin/bash
        NEW=\(shellQuoted(staged.path))
        DEST=\(shellQuoted(destination.path))
        WORK=\(shellQuoted(workDirectory.path))
        SELF=\(shellQuoted(scriptURL.path))
        PID=\(ProcessInfo.processInfo.processIdentifier)

        for _ in $(seq 1 300); do
          kill -0 "$PID" 2>/dev/null || break
          sleep 0.2
        done

        BACKUP="${TMPDIR:-/tmp}/Sortwell-backup-$$.app"
        if mv "$DEST" "$BACKUP" 2>/dev/null; then
          if /usr/bin/ditto "$NEW" "$DEST"; then
            /usr/bin/xattr -dr com.apple.quarantine "$DEST" >/dev/null 2>&1 || true
            rm -rf "$BACKUP"
          else
            rm -rf "$DEST"
            mv "$BACKUP" "$DEST"
            rm -rf "$WORK" "$SELF"
            exit 1
          fi
        else
          rm -rf "$WORK" "$SELF"
          exit 1
        fi

        rm -rf "$WORK" "$SELF"
        /usr/bin/open "$DEST"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [scriptURL.path]
        try process.run()
    }

    // MARK: - Helpers

    private static func makeWorkDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SortwellUpdate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func run(_ tool: String, _ arguments: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            throw UpdateError.toolFailed("\(tool): \(error.localizedDescription)")
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func message(for error: Error) -> String {
        if let update = error as? UpdateError {
            return update.errorDescription ?? "The update failed."
        }
        return error.localizedDescription
    }
}

private struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
    }

    let tag_name: String
    let body: String?
    let draft: Bool?
    let prerelease: Bool?
    let html_url: URL
    let assets: [Asset]
}

/// `URLSessionDownloadTask` with a progress callback, so the popup can show the bar moving.
private final class ProgressDownloader: NSObject, URLSessionDownloadDelegate {
    private let destination: URL
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var session: URLSession?

    init(destination: URL, onProgress: @escaping @Sendable (Double) -> Void) {
        self.destination = destination
        self.onProgress = onProgress
        super.init()
    }

    func download(_ url: URL) async throws -> URL {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            session.downloadTask(with: URLRequest(url: url)).resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            finish(.failure(UpdateError.badResponse))
            return
        }
        do {
            try FileManager.default.moveItem(at: location, to: destination)
            finish(.success(destination))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { finish(.failure(error)) }
    }

    private func finish(_ result: Result<URL, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        session?.finishTasksAndInvalidate()
        session = nil
        continuation.resume(with: result)
    }
}
