import Foundation

/// How much of the plan limits are gone, saved by `scripts/save-usage.sh`
struct Usage: Decodable, Equatable {
    struct Window: Decodable, Equatable {
        /// 0 to 100
        var used: Double
        var resetsAt: Date

        enum CodingKeys: String, CodingKey {
            case used = "used_percentage", resetsAt = "resets_at"
        }

        func resets(from now: Date) -> String {
            let left = resetsAt.timeIntervalSince(now)
            return left < 86400
                ? "resets in \(Office.length(left))"
                : "resets \(resetsAt.formatted(.dateTime.weekday().hour().minute()))"
        }
    }

    var savedAt: Date
    var fiveHour: Window?
    var week: Window?

    enum CodingKeys: String, CodingKey {
        case savedAt = "saved_at", fiveHour = "five_hour", week = "seven_day"
    }

    /// Once a window resets its old number means nothing, so leave it out
    func current(at now: Date) -> [(name: String, window: Window)] {
        [("5 hours", fiveHour), ("Week", week)].compactMap { name, window in
            window.flatMap { $0.resetsAt > now ? (name, $0) : nil }
        }
    }

    static let file = URL.applicationSupportDirectory.appending(path: "ClaudeOffice/usage.json")

    static func load(from file: URL = file) -> Usage? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(Usage.self, from: Data(contentsOf: file))
    }
}
