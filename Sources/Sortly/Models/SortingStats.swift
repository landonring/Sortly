import Foundation

struct RuleTally: Codable, Equatable {
    var count: Int = 0
    var bytes: Int64 = 0
}

/// Lifetime totals, kept even when the activity log is cleared.
struct SortingStats: Codable, Equatable {
    var filesMoved: Int = 0
    var bytesMoved: Int64 = 0
    var firstMove: Date?
    var byRule: [String: RuleTally] = [:]

    enum CodingKeys: String, CodingKey {
        case filesMoved, bytesMoved, firstMove, byRule
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        filesMoved = try container.decodeIfPresent(Int.self, forKey: .filesMoved) ?? 0
        bytesMoved = try container.decodeIfPresent(Int64.self, forKey: .bytesMoved) ?? 0
        firstMove = try container.decodeIfPresent(Date.self, forKey: .firstMove)
        byRule = try container.decodeIfPresent([String: RuleTally].self, forKey: .byRule) ?? [:]
    }

    mutating func record(ruleID: UUID?, bytes: Int64, date: Date) {
        filesMoved += 1
        bytesMoved += max(bytes, 0)
        if firstMove == nil { firstMove = date }
        guard let ruleID else { return }
        var tally = byRule[ruleID.uuidString] ?? RuleTally()
        tally.count += 1
        tally.bytes += max(bytes, 0)
        byRule[ruleID.uuidString] = tally
    }

    mutating func unrecord(ruleID: UUID?, bytes: Int64) {
        filesMoved = max(filesMoved - 1, 0)
        bytesMoved = max(bytesMoved - max(bytes, 0), 0)
        guard let ruleID, var tally = byRule[ruleID.uuidString] else { return }
        tally.count = max(tally.count - 1, 0)
        tally.bytes = max(tally.bytes - max(bytes, 0), 0)
        byRule[ruleID.uuidString] = tally
    }

    func tally(for ruleID: UUID) -> RuleTally {
        byRule[ruleID.uuidString] ?? RuleTally()
    }
}
