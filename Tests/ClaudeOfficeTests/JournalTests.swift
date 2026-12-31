import Foundation
import Testing
@testable import ClaudeOffice

/// A pretend ~/.claude
private struct Fake {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var claude: URL { root.appending(path: "claude") }
    var saved: URL { root.appending(path: "saved/journal.json") }

    init(history: [String] = [], transcripts: [String: [String]] = [:]) throws {
        try write("history.jsonl", history)
        for (path, lines) in transcripts { try write("projects/\(path)", lines) }
    }

    func write(_ path: String, _ lines: [String]) throws {
        let file = claude.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: file)
    }

    func append(_ path: String, _ text: String) throws {
        let handle = try FileHandle(forWritingTo: claude.appending(path: path))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
        try handle.close()
    }

    func remove() { try? FileManager.default.removeItem(at: root) }
}

private func prompt(_ text: String, session: String = "abc", at: Int = 1000) -> String {
    #"{"display":"\#(text)","pastedContents":{},"timestamp":\#(at),"project":"/tmp/pond","sessionId":"\#(session)"}"#
}

private func reply(_ id: String, written: Int = 10) -> String {
    #"{"type":"assistant","timestamp":"2026-01-01T10:00:00.000Z","cwd":"/tmp/pond/src","gitBranch":"ripples","message":{"id":"\#(id)","usage":{"input_tokens":1,"output_tokens":\#(written),"cache_read_input_tokens":100}}}"#
}

private let title = #"{"type":"ai-title","aiTitle":"Fix the pond","sessionId":"abc"}"#

private func total(_ journal: Journal) -> Tokens {
    journal.sessions.values.flatMap(\.tokens.values).reduce(Tokens(), +)
}

@Test func joinsHistoryAndTranscript() throws {
    let link = #"{"type":"pr-link","sessionId":"abc","prNumber":4,"prUrl":"https://example.com/4","prRepository":"me/pond"}"#
    let fake = try Fake(
        history: [prompt("/clear", at: 1), prompt("make it wider", at: 2000), prompt("old one", session: "gone")],
        transcripts: ["-tmp-pond/abc.jsonl": [title, reply("1"), link, link]])
    defer { fake.remove() }
    var journal = Journal()
    journal.refresh(claude: fake.claude)

    let session = try #require(journal.sessions["abc"])
    #expect(session.title == "Fix the pond")
    #expect(session.folder == "/tmp/pond")
    #expect(session.branch == "ripples")
    #expect(session.pullRequests.map(\.number) == [4])
    #expect(session.realPrompts.map(\.text) == ["make it wider"])
    #expect(session.hasTranscript)
    #expect(journal.sessions["gone"]?.title == "old one")
    #expect(journal.sessions["gone"]?.hasTranscript == false)
}

@Test func countsEachMessageOnce() throws {
    let fake = try Fake(transcripts: [
        "-tmp-pond/abc.jsonl": [reply("1"), reply("1"), reply("2")],
        "-tmp-pond/copy.jsonl": [reply("1"), reply("3")],
        "-tmp-pond/abc/subagents/agent-1.jsonl": [reply("4", written: 5)],
    ])
    defer { fake.remove() }
    var journal = Journal()
    journal.refresh(claude: fake.claude)
    #expect(total(journal) == Tokens(read: 404, written: 35))
    #expect(Set(journal.sessions.keys) == ["abc", "copy"])

    let before = journal
    journal.refresh(claude: fake.claude)
    #expect(journal == before)
}

@Test func picksUpHalfWrittenLinesNextTime() throws {
    let path = "-tmp-pond/abc.jsonl"
    let fake = try Fake(transcripts: [path: [reply("1")]])
    defer { fake.remove() }
    let line = reply("2")
    try fake.append("projects/\(path)", String(line.prefix(60)))
    var journal = Journal()
    journal.refresh(claude: fake.claude)
    #expect(total(journal).written == 10)

    try fake.append("projects/\(path)", line.dropFirst(60) + "\n")
    journal.refresh(claude: fake.claude)
    #expect(total(journal).written == 20)
}

@Test func rewrittenTranscriptDoesntCountTwice() throws {
    let path = "-tmp-pond/abc.jsonl"
    let fake = try Fake(transcripts: [path: [reply("1"), reply("2")]])
    defer { fake.remove() }
    var journal = Journal()
    journal.refresh(claude: fake.claude)
    try fake.write("projects/\(path)", [reply("2")])
    journal.refresh(claude: fake.claude)
    #expect(total(journal).written == 20)
}

@Test func remembersSessionsAfterClaudeDeletesThem() async throws {
    let fake = try Fake(history: [prompt("make it wider")], transcripts: ["-tmp-pond/abc.jsonl": [title, reply("1")]])
    defer { fake.remove() }
    _ = try await Archive(claude: fake.claude, file: fake.saved).refresh()
    try FileManager.default.removeItem(at: fake.claude)

    let sessions = try await Archive(claude: fake.claude, file: fake.saved).refresh()
    #expect(sessions.map(\.title) == ["Fix the pond"])
    #expect(sessions[0].hasTranscript == false)
    #expect(sessions[0].tokens.values.map(\.written) == [10])
    let mode = try FileManager.default.attributesOfItem(atPath: fake.saved.path)[.posixPermissions] as? Int
    #expect(mode == 0o600)
}

@Test func unreadableJournalIsKept() async throws {
    let fake = try Fake(history: [prompt("make it wider")])
    defer { fake.remove() }
    let folder = fake.saved.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("{oops".utf8).write(to: fake.saved)
    #expect(try await Archive(claude: fake.claude, file: fake.saved).refresh().count == 1)
    let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains("unreadable") }
    #expect(aside.count == 1)
}

@Test func searchNeedsEveryWord() {
    let session = SavedSession(
        id: "abc", folder: "/tmp/pond", name: "Fix the ripples", prompts: [Prompt(at: .now, text: "Make it wider")],
        pullRequests: [PullRequest(number: 12, url: "", repo: "")])
    #expect(session.matches(""))
    #expect(session.matches("POND wider"))
    #expect(session.matches("#12"))
    #expect(!session.matches("pond taller"))
}

// OFFICE_REAL=1 swift test times it against your own sessions, without saving anything you keep
@Test(.enabled(if: ProcessInfo.processInfo.environment["OFFICE_REAL"] != nil))
func realSessions() async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/journal.json")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let archive = Archive(file: file)
    let clock = ContinuousClock()
    var sessions: [SavedSession] = []
    let first = try await clock.measure { sessions = try await archive.refresh() }
    let second = try await clock.measure { _ = try await archive.refresh() }
    let size = try Data(contentsOf: file).count
    let tokens = sessions.flatMap(\.tokens.values).reduce(Tokens(), +)
    print("first \(first), again \(second), \(size / 1024) KB, \(sessions.count) sessions, \(tokens)")
}
