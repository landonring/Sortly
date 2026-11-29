import Foundation
import CoreServices

enum FileMatcher {
    /// Extensions we never touch: half-finished downloads, swap files, metadata.
    private static let ignoredExtensions: Set<String> = [
        "download", "crdownload", "part", "partial", "tmp", "temp", "swp", "swo", "lock"
    ]

    static func isCandidate(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        if name.hasPrefix(".") { return false }
        if ignoredExtensions.contains(url.pathExtension.lowercased()) { return false }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return false }
        return !isDirectory.boolValue
    }

    static func matches(url: URL, rule: Rule) -> Bool {
        switch rule.matchKind {
        case .anyFile:
            return true

        case .fileExtension:
            let wanted = rule.pattern
                .split(whereSeparator: { $0 == "," || $0 == " " })
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased() }
                .filter { !$0.isEmpty }
            guard !wanted.isEmpty else { return false }
            return wanted.contains(url.pathExtension.lowercased())

        case .nameContains:
            let needle = rule.trimmedPattern
            guard !needle.isEmpty else { return false }
            return url.lastPathComponent.range(of: needle, options: .caseInsensitive) != nil

        case .regex:
            guard let regex = RegexCache.shared.regex(for: rule.pattern) else { return false }
            let name = url.lastPathComponent
            let range = NSRange(name.startIndex..<name.endIndex, in: name)
            return regex.firstMatch(in: name, options: [], range: range) != nil

        case .screenshot:
            return isScreenshot(url)
        }
    }

    /// macOS stamps screenshots with a Spotlight/extended attribute; fall back to
    /// Spotlight metadata and finally to the file name so third-party tools still match.
    static func isScreenshot(_ url: URL) -> Bool {
        if let flag = boolXattr(url, name: "com.apple.metadata:kMDItemIsScreenCapture"), flag {
            return true
        }
        if let item = MDItemCreateWithURL(nil, url as CFURL),
           let value = MDItemCopyAttribute(item, "kMDItemIsScreenCapture" as CFString) {
            if let number = value as? NSNumber, number.boolValue { return true }
            if let text = value as? String, text == "1" { return true }
        }
        let lowered = url.lastPathComponent.lowercased()
        for needle in ["screenshot", "screen shot", "cleanshot", "simulator screen", "snip"] where lowered.contains(needle) {
            return true
        }
        return false
    }

    private static func boolXattr(_ url: URL, name: String) -> Bool? {
        let path = url.path
        let size = getxattr(path, name, nil, 0, 0, 0)
        guard size > 0 else { return nil }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { buffer -> Int in
            guard let base = buffer.baseAddress else { return -1 }
            return getxattr(path, name, base, size, 0, 0)
        }
        guard read > 0 else { return nil }
        if let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) {
            if let number = plist as? NSNumber { return number.boolValue }
            if let text = plist as? String { return text == "1" || text.lowercased() == "true" }
        }
        return nil
    }
}

final class RegexCache {
    static let shared = RegexCache()
    private var cache: [String: NSRegularExpression] = [:]
    private let lock = NSLock()

    func regex(for pattern: String) -> NSRegularExpression? {
        let key = pattern
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let compiled = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        lock.lock()
        cache[key] = compiled
        lock.unlock()
        return compiled
    }
}
