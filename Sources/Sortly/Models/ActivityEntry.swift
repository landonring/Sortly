import Foundation

enum ActivityStatus: String, Codable {
    case moved
    case skipped
    case failed

    var symbol: String {
        switch self {
        case .moved: return "arrow.right"
        case .skipped: return "minus"
        case .failed: return "exclamationmark"
        }
    }
}

struct ActivityEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var date: Date = Date()
    var fileName: String
    var ruleName: String
    var ruleID: UUID?
    var originalPath: String
    var finalPath: String
    var destinationFolder: String
    var status: ActivityStatus = .moved
    var note: String?
    var undone: Bool = false
    var fileSize: Int64 = 0

    enum CodingKeys: String, CodingKey {
        case id, date, fileName, ruleName, ruleID, originalPath, finalPath, destinationFolder, status, note, undone, fileSize
    }

    init(fileName: String,
         ruleName: String,
         ruleID: UUID?,
         originalPath: String,
         finalPath: String,
         destinationFolder: String,
         status: ActivityStatus = .moved,
         note: String? = nil,
         fileSize: Int64 = 0) {
        self.fileName = fileName
        self.ruleName = ruleName
        self.ruleID = ruleID
        self.originalPath = originalPath
        self.finalPath = finalPath
        self.destinationFolder = destinationFolder
        self.status = status
        self.note = note
        self.fileSize = fileSize
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try container.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        fileName = try container.decodeIfPresent(String.self, forKey: .fileName) ?? ""
        ruleName = try container.decodeIfPresent(String.self, forKey: .ruleName) ?? ""
        ruleID = try container.decodeIfPresent(UUID.self, forKey: .ruleID)
        originalPath = try container.decodeIfPresent(String.self, forKey: .originalPath) ?? ""
        finalPath = try container.decodeIfPresent(String.self, forKey: .finalPath) ?? ""
        destinationFolder = try container.decodeIfPresent(String.self, forKey: .destinationFolder) ?? ""
        status = try container.decodeIfPresent(ActivityStatus.self, forKey: .status) ?? .moved
        note = try container.decodeIfPresent(String.self, forKey: .note)
        undone = try container.decodeIfPresent(Bool.self, forKey: .undone) ?? false
        fileSize = try container.decodeIfPresent(Int64.self, forKey: .fileSize) ?? 0
    }

    var subtitle: String {
        switch status {
        case .moved:
            let folder = (finalPath as NSString).deletingLastPathComponent
            return "→ \((folder as NSString).lastPathComponent) · \(ruleName)"
        case .skipped:
            return note ?? "Skipped"
        case .failed:
            return note ?? "Couldn't move this file"
        }
    }
}
