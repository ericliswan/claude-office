import Foundation
import Testing
@testable import ClaudeOffice

private let start = LastTool.date("2026-01-01T10:00:00.000Z")!

private func use(_ id: String, _ name: String) -> String {
    #"{"type":"assistant","timestamp":"2026-01-01T09:59:00.000Z","message":{"content":[{"type":"tool_use","id":"\#(id)","name":"\#(name)","input":{}}]}}"#
}

private func result(_ id: String) -> String {
    #"{"type":"user","timestamp":"2026-01-01T10:00:00.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"\#(id)","content":"ok"}]}}"#
}

private func tail(_ lines: String...) -> Data { Data(lines.joined(separator: "\n").utf8) }

@Test func runningToolKeepsItsPose() {
    let tool = LastTool(tail: tail(use("1", "Read"), result("1"), use("2", "Bash")))
    #expect(tool == LastTool(name: "Bash", finished: nil))
    #expect(tool?.activity(at: start + 600) == .running)
}

@Test func finishedToolGoesBackToThinking() {
    let tool = LastTool(tail: tail(use("1", "Edit"), result("1"), #"{"type":"ai-title","aiTitle":"x"}"#))
    #expect(tool?.activity(at: start + 2) == .editing)
    #expect(tool?.activity(at: start + 10) == .thinking)
}

@Test func halfLinesAndPlainPromptsAreSkipped() {
    let prompt = #"{"type":"user","message":{"content":"hello"}}"#
    #expect(LastTool(tail: tail(#"put":{}}]}}"#, use("1", "WebFetch"), prompt, #"{"type":"assis"#))?.name == "WebFetch")
    #expect(LastTool(tail: tail(prompt)) == nil)
}

@Test func watcherFollowsTheTranscriptAndCountsHelpers() async throws {
    let projects = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let helpers = projects.appending(path: "-tmp-pond/abc/subagents")
    try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: projects) }

    let transcript = projects.appending(path: "-tmp-pond/abc.jsonl")
    let watcher = Watcher(projects: projects)
    #expect(await watcher.look(at: ["abc"]) == ["abc": Doing()])

    try tail(use("1", "Bash")).write(to: transcript)
    for name in ["agent-1.jsonl", "agent-2.jsonl", "agent-1.meta.json"] {
        try Data().write(to: helpers.appending(path: name))
    }
    #expect(await watcher.look(at: ["abc"]) == ["abc": Doing(activity: .running, helpers: 2)])
    #expect(await watcher.look(at: ["abc"], now: .now + 60)["abc"]?.helpers == 0)

    try tail(use("1", "Bash"), use("2", "Edit")).write(to: transcript)
    #expect(await watcher.look(at: ["abc"])["abc"]?.activity == .editing)
}
