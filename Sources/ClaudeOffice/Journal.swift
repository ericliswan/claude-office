import Foundation

struct Prompt: Codable, Equatable {
    var at: Date
    var text: String

    // /clear, /model and friends
    var isCommand: Bool { text.hasPrefix("/") }
}

struct PullRequest: Codable, Hashable {
    var number: Int
    var url: String
    var repo: String
}

struct Tokens: Codable, Equatable {
    /// everything claude read, cached or not
    var read = 0
    var written = 0

    static func + (a: Tokens, b: Tokens) -> Tokens {
        Tokens(read: a.read + b.read, written: a.written + b.written)
    }
}

struct SavedSession: Codable, Identifiable, Equatable {
    let id: String
    var folder: String
    var name: String?
    var branch: String?
    var prompts: [Prompt] = []
    var pullRequests: [PullRequest] = []
    /// by local day, like 2026-12-31
    var tokens: [String: Tokens] = [:]
    var lastReply: Date?
    /// claude cant resume a session once its transcript is gone
    var hasTranscript = false

    var project: String { URL(filePath: folder).lastPathComponent }
    var realPrompts: [Prompt] { prompts.filter { !$0.isCommand } }
    var lastActive: Date { max(prompts.last?.at ?? .distantPast, lastReply ?? .distantPast) }

    var title: String {
        if let name { return name }
        let first = realPrompts.first?.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Untitled"
        return first.count > 80 ? first.prefix(79) + "…" : first
    }

    var resumeCommand: String { LiveSession.resumeCommand(folder: folder, sessionId: id) }

    /// Every word has to turn up somewhere
    func matches(_ search: String) -> Bool {
        search.split(separator: " ").allSatisfy { word in
            title.localizedStandardContains(word) || folder.localizedStandardContains(word)
                || (branch?.localizedStandardContains(word) ?? false)
                || prompts.contains { $0.text.localizedStandardContains(word) }
                || pullRequests.contains { "#\($0.number)" == word }
        }
    }
}

/// Our own copy of what matters, because claude deletes transcripts after 30 days
struct Journal: Codable, Equatable {
    /// How far through a transcript we are, and which messages we already counted
    struct Mark: Codable, Equatable {
        var offset: UInt64 = 0
        var counted: Set<String> = []
    }

    var sessions: [String: SavedSession] = [:]
    var marks: [String: Mark] = [:]

    mutating func refresh(claude: URL, calendar: Calendar = .current) {
        readHistory(claude.appending(path: "history.jsonl"))

        let projects = claude.appending(path: "projects")
        let files = Self.transcripts(in: projects)
        let open = Set(files.filter { $0.path.count == 2 }.map(\.session))
        for id in sessions.keys { sessions[id]?.hasTranscript = open.contains(id) }

        let known = Set(files.map(\.key))
        marks = marks.filter { known.contains($0.key) }
        // resuming can copy messages into a new file, so check against all of them
        var counted = marks.values.reduce(into: Set<String>()) { $0.formUnion($1.counted) }
        for file in files { read(file, counted: &counted, calendar: calendar) }
    }

    // MARK: history

    private struct HistoryLine: Decodable {
        var display: String
        var timestamp: Double
        var project: String
        var sessionId: String
    }

    private mutating func readHistory(_ file: URL) {
        guard let data = try? Data(contentsOf: file) else { return }
        let decoder = JSONDecoder()
        var found: [String: [HistoryLine]] = [:]
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let entry = try? decoder.decode(HistoryLine.self, from: line) else { continue }
            found[entry.sessionId, default: []].append(entry)
        }
        for (id, lines) in found {
            var session = sessions[id] ?? SavedSession(id: id, folder: lines[0].project)
            // you can only resume from the folder it started in
            session.folder = lines[0].project
            var prompts = Dictionary(session.prompts.map { ($0.at, $0) }, uniquingKeysWith: { $1 })
            for line in lines {
                let at = Date(timeIntervalSince1970: line.timestamp / 1000)
                prompts[at] = Prompt(at: at, text: line.display)
            }
            session.prompts = prompts.values.sorted { $0.at < $1.at }
            sessions[id] = session
        }
    }

    // MARK: transcripts

    private struct Transcript {
        var url: URL
        var path: [String]
        var key: String { path.joined(separator: "/") }
        // project/session.jsonl, or project/session/subagents/agent.jsonl
        var session: String { path[1].replacingOccurrences(of: ".jsonl", with: "") }
        var isMain: Bool { path.count == 2 }
    }

    private static func transcripts(in projects: URL) -> [Transcript] {
        guard let all = FileManager.default.enumerator(atPath: projects.path) else { return [] }
        return all.compactMap { $0 as? String }
            .filter { $0.hasSuffix(".jsonl") }
            .map { Transcript(url: projects.appending(path: $0), path: $0.components(separatedBy: "/")) }
            .filter { $0.path.count >= 2 }
            // main ones first, so a session exists before its subagents add to it
            .sorted { ($0.path.count, $0.key) < ($1.path.count, $1.key) }
    }

    private struct Line: Decodable {
        var type: String
        var timestamp: String?
        var cwd: String?
        var gitBranch: String?
        var aiTitle: String?
        var customTitle: String?
        var prNumber: Int?
        var prUrl: String?
        var prRepository: String?
        var message: Message?

        struct Message: Decodable {
            var id: String?
            var usage: Usage?
        }

        struct Usage: Decodable {
            var input_tokens: Int?
            var output_tokens: Int?
            var cache_creation_input_tokens: Int?
            var cache_read_input_tokens: Int?
        }
    }

    // most of a transcript is tool output, so only decode lines with one of these in them
    private static let interesting = [#""usage":"#, #""aiTitle":"#, #""customTitle":"#, #""prUrl":"#].map { Data($0.utf8) }

    private mutating func read(_ file: Transcript, counted: inout Set<String>, calendar: Calendar) {
        var mark = marks[file.key] ?? Mark()
        guard let handle = try? FileHandle(forReadingFrom: file.url) else { return }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd(), end != mark.offset else { return }
        // it got shorter, so its been rewritten. `counted` stops anything counting twice
        if end < mark.offset { mark.offset = 0 }
        try? handle.seek(toOffset: mark.offset)

        let decoder = JSONDecoder()
        var session = sessions[file.session] ?? SavedSession(id: file.session, folder: "")
        if file.isMain { session.hasTranscript = true }

        var rest = Data()
        while let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            rest.append(chunk)
            // the last line might still be being written, leave it for next time
            let whole = Self.eachLine(in: rest) { data in
                guard let line = try? decoder.decode(Line.self, from: data) else { return }
                Self.add(line, isMain: file.isMain, to: &session, mark: &mark, counted: &counted, calendar: calendar)
            }
            mark.offset += UInt64(whole)
            rest = Data(rest.dropFirst(whole))
        }
        marks[file.key] = mark
        sessions[file.session] = session
    }

    /// Hands over the interesting lines, and says how many bytes of whole lines there were.
    /// Uses memchr and memmem because Data's own searching takes minutes on a few hundred mb
    private static func eachLine(in data: Data, _ body: (Data) -> Void) -> Int {
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return 0 }
            var start = 0
            while start < bytes.count, let newline = memchr(base + start, 0x0A, bytes.count - start) {
                let end = base.distance(to: UnsafeRawPointer(newline))
                let wanted = interesting.contains { marker in
                    marker.withUnsafeBytes { memmem(base + start, end - start, $0.baseAddress!, $0.count) != nil }
                }
                if wanted { body(Data(bytes: base + start, count: end - start)) }
                start = end + 1
            }
            return start
        }
    }

    private static func add(
        _ line: Line, isMain: Bool, to session: inout SavedSession, mark: inout Mark, counted: inout Set<String>,
        calendar: Calendar
    ) {
        if isMain {
            if let title = line.customTitle ?? line.aiTitle { session.name = title }
            if let number = line.prNumber, let url = line.prUrl, let repo = line.prRepository {
                let link = PullRequest(number: number, url: url, repo: repo)
                if !session.pullRequests.contains(link) { session.pullRequests.append(link) }
            }
            if session.folder.isEmpty, let cwd = line.cwd { session.folder = cwd }
            // HEAD is what you get when its not on a branch
            if let branch = line.gitBranch, !branch.isEmpty, branch != "HEAD" { session.branch = branch }
        }
        // one message gets written as several lines, all with the same usage
        guard line.type == "assistant", let id = line.message?.id, let usage = line.message?.usage,
              !counted.contains(id), let date = line.timestamp.flatMap(LastTool.date) else { return }
        counted.insert(id)
        mark.counted.insert(id)
        session.lastReply = max(session.lastReply ?? .distantPast, date)
        let read = (usage.input_tokens ?? 0) + (usage.cache_creation_input_tokens ?? 0) + (usage.cache_read_input_tokens ?? 0)
        let day = Self.day(date, calendar)
        session.tokens[day] = (session.tokens[day] ?? Tokens()) + Tokens(read: read, written: usage.output_tokens ?? 0)
    }

    static func day(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}

/// Keeps the journal on disk and does the reading off the main thread
actor Archive {
    private let claude: URL
    private let file: URL
    private var journal: Journal?

    init(
        claude: URL = .homeDirectory.appending(path: ".claude"),
        file: URL = .applicationSupportDirectory.appending(path: "ClaudeOffice/journal.json")
    ) {
        self.claude = claude
        self.file = file
    }

    func refresh() throws -> [SavedSession] {
        let before = try journal ?? load()
        var after = before
        after.refresh(claude: claude)
        if after != before { try save(after) }
        journal = after
        return after.sessions.values.sorted { $0.lastActive > $1.lastActive }
    }

    private func load() throws -> Journal {
        guard FileManager.default.fileExists(atPath: file.path) else { return Journal() }
        let data = try Data(contentsOf: file)
        do {
            return try JSONDecoder().decode(Journal.self, from: data)
        } catch {
            // old sessions only live in here, so never write over one we cant read
            let aside = file.deletingLastPathComponent().appending(path: "journal-unreadable-\(UUID().uuidString).json")
            try FileManager.default.moveItem(at: file, to: aside)
            return Journal()
        }
    }

    private func save(_ journal: Journal) throws {
        // prompts can be private, so keep other accounts out
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(journal).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
