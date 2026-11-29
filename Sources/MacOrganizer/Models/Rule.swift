import Foundation

enum MatchKind: String, Codable, CaseIterable, Identifiable {
    case fileExtension
    case screenshot
    case nameContains
    case regex
    case anyFile

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fileExtension: return "Ends with"
        case .screenshot: return "Screenshot"
        case .nameContains: return "Name contains"
        case .regex: return "Regex"
        case .anyFile: return "Any file"
        }
    }

    var symbol: String {
        switch self {
        case .fileExtension: return "doc.text"
        case .screenshot: return "camera.viewfinder"
        case .nameContains: return "textformat"
        case .regex: return "chevron.left.forwardslash.chevron.right"
        case .anyFile: return "tray.full"
        }
    }

    var placeholder: String {
        switch self {
        case .fileExtension: return "3mf, step, stl"
        case .screenshot: return ""
        case .nameContains: return "invoice"
        case .regex: return #"^IMG_\d+\.jpe?g$"#
        case .anyFile: return ""
        }
    }

    var hint: String {
        switch self {
        case .fileExtension: return "Comma-separate several: 3mf, step"
        case .screenshot: return "Uses the screenshot flag macOS writes, then the file name"
        case .nameContains: return "Case-insensitive. Good for projects or clients."
        case .regex: return "Matches against the whole file name"
        case .anyFile: return "Every file that lands in the folder"
        }
    }

    var needsPattern: Bool {
        self == .fileExtension || self == .nameContains || self == .regex
    }
}

enum ConflictPolicy: String, Codable, CaseIterable, Identifiable {
    case keepBoth
    case replace
    case skip

    var id: String { rawValue }

    var label: String {
        switch self {
        case .keepBoth: return "Keep both"
        case .replace: return "Replace"
        case .skip: return "Skip"
        }
    }
}

struct Rule: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = ""
    var isEnabled: Bool = true
    var sourceFolders: [String] = []
    var matchKind: MatchKind = .fileExtension
    var pattern: String = ""
    var includeSubfolders: Bool = false
    var destinationFolder: String = ""
    var conflictPolicy: ConflictPolicy = .keepBoth

    enum CodingKeys: String, CodingKey {
        case id, name, isEnabled, sourceFolders, sourceFolder, matchKind, pattern, includeSubfolders, destinationFolder, conflictPolicy
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        if let list = try container.decodeIfPresent([String].self, forKey: .sourceFolders) {
            sourceFolders = list
        } else if let single = try container.decodeIfPresent(String.self, forKey: .sourceFolder), !single.isEmpty {
            // Files written by 1.0 watched a single folder.
            sourceFolders = [single]
        }
        matchKind = try container.decodeIfPresent(MatchKind.self, forKey: .matchKind) ?? .fileExtension
        pattern = try container.decodeIfPresent(String.self, forKey: .pattern) ?? ""
        includeSubfolders = try container.decodeIfPresent(Bool.self, forKey: .includeSubfolders) ?? false
        destinationFolder = try container.decodeIfPresent(String.self, forKey: .destinationFolder) ?? ""
        conflictPolicy = try container.decodeIfPresent(ConflictPolicy.self, forKey: .conflictPolicy) ?? .keepBoth
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(sourceFolders, forKey: .sourceFolders)
        // Keep the single-folder key in sync so older builds can still read the file.
        try container.encode(sourceFolders.first ?? "", forKey: .sourceFolder)
        try container.encode(matchKind, forKey: .matchKind)
        try container.encode(pattern, forKey: .pattern)
        try container.encode(includeSubfolders, forKey: .includeSubfolders)
        try container.encode(destinationFolder, forKey: .destinationFolder)
        try container.encode(conflictPolicy, forKey: .conflictPolicy)
    }
}

extension Rule {
    var trimmedPattern: String { pattern.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Folders actually watched — blank rows in the editor are ignored.
    var cleanSources: [String] { sourceFolders.filter { !$0.isEmpty } }

    var isRunnable: Bool {
        guard !cleanSources.isEmpty, !destinationFolder.isEmpty else { return false }
        return matchKind.needsPattern ? !trimmedPattern.isEmpty : true
    }

    /// Changes whenever anything that decides which files get moved changes, so the
    /// engine knows to re-check the whole folder (including files that were already
    /// sitting there) instead of only watching for new arrivals.
    var sweepSignature: String {
        [
            cleanSources.joined(separator: ","),
            matchKind.rawValue,
            trimmedPattern.lowercased(),
            includeSubfolders ? "1" : "0",
            destinationFolder,
            conflictPolicy.rawValue
        ].joined(separator: "|")
    }

    var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedName.isEmpty { return trimmedName }
        switch matchKind {
        case .fileExtension: return trimmedPattern.isEmpty ? "New rule" : trimmedPattern
        case .screenshot: return "Screenshots"
        case .nameContains: return trimmedPattern.isEmpty ? "Name rule" : trimmedPattern
        case .regex: return "Pattern rule"
        case .anyFile: return "Everything"
        }
    }

    var matchBadge: String {
        switch matchKind {
        case .fileExtension:
            return trimmedPattern.isEmpty ? "any extension" : trimmedPattern
        case .screenshot:
            return "screenshot"
        case .nameContains:
            return trimmedPattern.isEmpty ? "name" : "“\(trimmedPattern)”"
        case .regex:
            return "regex"
        case .anyFile:
            return "any file"
        }
    }

    var sourceName: String {
        let sources = cleanSources
        if sources.isEmpty { return "No folder" }
        if sources.count == 1 { return (sources[0] as NSString).lastPathComponent }
        return "\(sources.count) folders"
    }

    /// "Desktop", "Desktop or Downloads", "Desktop, Downloads or Inbox".
    var sourcePhrase: String {
        let names = cleanSources.map { ($0 as NSString).lastPathComponent }
        switch names.count {
        case 0: return "the folder you choose"
        case 1: return names[0]
        case 2: return "\(names[0]) or \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + " or " + (names.last ?? "")
        }
    }

    var destinationName: String {
        destinationFolder.isEmpty ? "No destination" : (destinationFolder as NSString).lastPathComponent
    }

    var railSubtitle: String { "\(matchBadge) → \(destinationName)" }

    var sentence: String {
        let source = sourcePhrase
        let destination = destinationFolder.isEmpty ? "the destination you choose" : (destinationFolder as NSString).lastPathComponent
        switch matchKind {
        case .fileExtension:
            let pattern = trimmedPattern.isEmpty ? "…" : trimmedPattern
            return "When a file ending in \(pattern) arrives in \(source), move it to \(destination)."
        case .screenshot:
            return "When a screenshot arrives in \(source), move it to \(destination)."
        case .nameContains:
            let pattern = trimmedPattern.isEmpty ? "…" : trimmedPattern
            return "When a file with “\(pattern)” in its name arrives in \(source), move it to \(destination)."
        case .regex:
            let pattern = trimmedPattern.isEmpty ? "…" : trimmedPattern
            return "When a file name matches \(pattern) in \(source), move it to \(destination)."
        case .anyFile:
            return "When any file arrives in \(source), move it to \(destination)."
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Shortens `/Users/name/Library/...` to `~/Library/...` for display.
func abbreviatedPath(_ path: String) -> String {
    guard !path.isEmpty else { return "" }
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    if path == home { return "~" }
    if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
    return path
}
