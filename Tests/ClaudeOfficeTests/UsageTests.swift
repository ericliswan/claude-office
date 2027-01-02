import Foundation
import Testing
@testable import ClaudeOffice

private let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../scripts/save-usage.sh").standardized

/// Runs the status line script with a made up home folder and hands back what the app would read
private func save(_ json: String, home: URL) throws -> Usage? {
    let process = Process()
    let input = Pipe(), output = Pipe()
    process.executableURL = script
    process.environment = ["HOME": home.path, "PATH": "/usr/bin:/bin"]
    process.standardInput = input
    process.standardOutput = output
    try process.run()
    try input.fileHandleForWriting.write(contentsOf: Data(json.utf8))
    try input.fileHandleForWriting.close()
    let printed = try output.fileHandleForReading.readToEnd() ?? Data()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
    // anything printed would turn up in claude code
    #expect(printed.isEmpty)
    return Usage.load(from: home.appending(path: "Library/Application Support/ClaudeOffice/usage.json"))
}

private func limits(_ windows: String) -> String { #"{"session_id":"abc","rate_limits":{\#(windows)}}"# }

private func emptyHome() throws -> URL {
    let home = URL.temporaryDirectory.appending(path: "office-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    return home
}

@Test func savesLimitsFromTheStatusLine() throws {
    let home = try emptyHome()
    defer { try? FileManager.default.removeItem(at: home) }

    // before the first reply there are no limits
    #expect(try save(#"{"session_id":"abc"}"#, home: home) == nil)

    let first = try save(limits(#""five_hour":{"used_percentage":23.5,"resets_at":20000},"seven_day":{"used_percentage":41,"resets_at":90000}"#), home: home)
    #expect(first?.fiveHour == Usage.Window(used: 23.5, resetsAt: Date(timeIntervalSince1970: 20000)))
    #expect(first?.week?.used == 41)
    #expect(abs(first?.savedAt.timeIntervalSinceNow ?? 100) < 10)

    // the new window starts low, and a missing one keeps what it had
    let next = try save(limits(#""five_hour":{"used_percentage":2,"resets_at":38000}"#), home: home)
    #expect((next?.fiveHour?.used, next?.week?.used) == (2, 41))

    // an idle session still has the old window
    let idle = try save(limits(#""five_hour":{"used_percentage":99,"resets_at":20000}"#), home: home)
    #expect(idle?.fiveHour?.used == 2)

    let folder = home.appending(path: "Library/Application Support/ClaudeOffice").path
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder) == ["usage.json"])
}

@Test func hidesLimitsThatHaveReset() {
    let now = Date(timeIntervalSince1970: 50000)
    let usage = Usage(
        savedAt: now, fiveHour: Usage.Window(used: 80, resetsAt: now), week: Usage.Window(used: 41, resetsAt: now + 7800))
    #expect(usage.current(at: now).map(\.name) == ["Week"])
    #expect(usage.week?.resets(from: now) == "resets in 2h 10m")
    #expect(usage.current(at: now + 7800).isEmpty)
}
