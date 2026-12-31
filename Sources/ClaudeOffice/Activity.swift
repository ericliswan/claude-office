import Foundation

enum Activity: CaseIterable {
    case thinking, editing, running, reading, browsing

    init(tool: String) {
        self = switch tool {
        case "Edit", "Write", "NotebookEdit": .editing
        case "Bash", "BashOutput", "Monitor": .running
        case "Read", "Grep", "Glob", "LSP", "ToolSearch", "Skill": .reading
        case "WebSearch", "WebFetch": .browsing
        default: .thinking
        }
    }
}

/// What a session is up to right now, going by its transcript
struct Doing: Equatable {
    var activity = Activity.thinking
    /// subagents working at the moment
    var helpers = 0
}

/// The last tool a transcript mentions, and when it finished
struct LastTool: Equatable {
    var name: String
    var finished: Date?

    // most tools are over in a blink, so hold the pose long enough to see it
    static let hold: TimeInterval = 6

    func activity(at now: Date) -> Activity {
        if let finished, now.timeIntervalSince(finished) > Self.hold { return .thinking }
        return Activity(tool: name)
    }
}

extension LastTool {
    /// Reads whole lines from the end of a transcript. The first one is usually cut in half, so it gets skipped
    init?(tail: Data) {
        var results: [String: Date] = [:]
        for line in tail.split(separator: UInt8(ascii: "\n")).reversed() {
            guard let record = try? JSONDecoder().decode(Record.self, from: line),
                  case .blocks(let blocks)? = record.message?.content else { continue }
            for block in blocks.reversed() {
                if block.type == "tool_result", let id = block.toolUseId {
                    results[id] = record.timestamp.flatMap(Self.date) ?? .distantPast
                } else if block.type == "tool_use", let id = block.id, let name = block.name {
                    self.name = name
                    finished = results[id]
                    return
                }
            }
        }
        return nil
    }

    static func date(_ text: String) -> Date? {
        try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true))
    }

    private struct Record: Decodable {
        var timestamp: String?
        var message: Message?
    }

    private struct Message: Decodable {
        var content: Content?
    }

    // content is plain text for prompts and a list for everything else
    private enum Content: Decodable {
        case text, blocks([Block])

        init(from decoder: Decoder) throws {
            self = (try? .blocks([Block](from: decoder))) ?? .text
        }
    }

    private struct Block: Decodable {
        var type: String
        var id: String?
        var name: String?
        var toolUseId: String?

        enum CodingKeys: String, CodingKey {
            case type, id, name, toolUseId = "tool_use_id"
        }
    }
}

/// Watches the transcripts of working sessions, off the main thread
actor Watcher {
    private struct Seen {
        var file: URL
        var changed: Date
        var tool: LastTool?
    }

    private let projects: URL
    private var seen: [String: Seen] = [:]
    // big enough to usually hold the last few tool calls
    private static let tailLength: UInt64 = 256 * 1024
    private static let helperTimeout: TimeInterval = 20

    init(projects: URL = .homeDirectory.appending(path: ".claude/projects")) {
        self.projects = projects
    }

    func look(at sessionIds: [String], now: Date = .now) -> [String: Doing] {
        seen = seen.filter { sessionIds.contains($0.key) }
        return Dictionary(uniqueKeysWithValues: Set(sessionIds).map { ($0, doing($0, now: now)) })
    }

    private func doing(_ id: String, now: Date) -> Doing {
        guard let file = seen[id]?.file ?? find(id), let changed = Self.changed(file) else { return Doing() }
        if seen[id]?.changed != changed {
            seen[id] = Seen(file: file, changed: changed, tool: Self.tail(of: file).flatMap(LastTool.init))
        }
        return Doing(activity: seen[id]?.tool?.activity(at: now) ?? .thinking, helpers: helpers(file, now: now))
    }

    private func find(_ id: String) -> URL? {
        let folders = (try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? []
        return folders.lazy.map { $0.appending(path: "\(id).jsonl") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func helpers(_ file: URL, now: Date) -> Int {
        let folder = file.deletingPathExtension().appending(path: "subagents")
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.count { file in
            guard file.pathExtension == "jsonl", let changed = Self.changed(file) else { return false }
            return now.timeIntervalSince(changed) < Self.helperTimeout
        }
    }

    // not resourceValues, a URL remembers those and the date would never move
    private static func changed(_ file: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    private static func tail(of file: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: end > tailLength ? end - tailLength : 0)
        return try? handle.readToEnd()
    }
}
