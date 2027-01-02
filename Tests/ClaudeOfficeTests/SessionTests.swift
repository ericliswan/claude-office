import AppKit
import SwiftUI
import Testing
@testable import ClaudeOffice

@Test func skipsDeadSessionsReusedPidsAndJunk() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    let me = ProcessInfo.processInfo.processIdentifier
    let now = Date().timeIntervalSince1970 * 1000
    func write(_ name: String, pid: Int32, startedAt: Double) throws {
        let json = #"{"pid":\#(pid),"sessionId":"\#(name)","cwd":"/tmp/x","startedAt":\#(startedAt),"status":"busy","extra":[1]}"#
        try Data(json.utf8).write(to: folder.appending(path: "\(name).json"))
    }
    try write("alive", pid: me, startedAt: now)
    try write("dead", pid: 99_999_999, startedAt: now)
    try write("reused", pid: me, startedAt: 1000)
    try Data("{".utf8).write(to: folder.appending(path: "half-written.json"))
    try Data("secret".utf8).write(to: folder.appending(path: "1.key"))

    #expect(LiveSession.loadAll(from: folder).map(\.sessionId) == ["alive"])
}

@Test func resumeCommandQuotesTheFolder() {
    let session = LiveSession(pid: 1, sessionId: "abc", cwd: "/tmp/eric's pond", startedAt: 0)
    #expect(session.resumeCommand == #"cd '/tmp/eric'\''s pond' && claude --resume abc"#)
}

@Test func lengthsReadNicely() {
    #expect(Office.length(-1) == "0s")
    #expect(Office.length(59) == "59s")
    #expect(Office.length(150) == "2m")
    #expect(Office.length(3900) == "1h 5m")
    #expect(Office.length(200_000) == "2d")
}

@Test func spritesAre16x16WithKnownColours() {
    let sprites = Mood.allCases.flatMap { Sprite.frames(for: $0) } + Activity.allCases.flatMap { Sprite.frames(for: $0) } + [.window, .plant]
    for sprite in sprites {
        #expect(sprite.rows.count == 16)
        for row in sprite.rows {
            #expect(row.count == 16, "\(row)")
            #expect(row.allSatisfy { ".BS".contains($0) || Sprite.palette[$0] != nil }, "\(row)")
        }
    }
}

// OFFICE_SNAPSHOT=/tmp/office.png swift test draws every avatar into a picture
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["OFFICE_SNAPSHOT"] != nil))
func snapshot() throws {
    let office = Office()
    let moods: [(Mood, String)] = [(.working, "busy"), (.needsYou, "waiting"), (.done, "busy"), (.asleep, "idle")]
    let sheet = VStack(alignment: .leading, spacing: 12) {
        ForEach(0..<2, id: \.self) { frame in
            HStack(spacing: 0) {
                ForEach(Array(moods.enumerated()), id: \.offset) { index, mood in
                    let session = LiveSession(
                        pid: Int32(index), sessionId: "abc", cwd: "/tmp/project-\(index)",
                        startedAt: (Date().timeIntervalSince1970 - 250) * 1000, name: "Mac app for tracking sessions")
                    DeskView(
                        desk: Desk(session: session, mood: mood.0), office: office,
                        frame: mood.0 == .asleep ? frame * 3 : frame, hasWindow: index.isMultiple(of: 2))
                }
            }
        }
        ForEach(0..<2, id: \.self) { frame in
            HStack(spacing: 0) {
                ForEach(Array(Activity.allCases.enumerated()), id: \.offset) { index, activity in
                    let session = LiveSession(
                        pid: Int32(index), sessionId: "abc", cwd: "/tmp/project-\(index)",
                        startedAt: (Date().timeIntervalSince1970 - 250) * 1000, name: "\(activity)")
                    DeskView(
                        desk: Desk(session: session, mood: .working, doing: Doing(activity: activity, helpers: index == 1 ? 1 : index == 3 ? 4 : 0)),
                        office: office, frame: frame, hasWindow: index.isMultiple(of: 2))
                }
            }
        }
        OfficeView(office: Office(usage: Usage(
            savedAt: .now, fiveHour: Usage.Window(used: 42, resetsAt: .now + 7830),
            week: Usage.Window(used: 8, resetsAt: .now + 300_000))))
        OfficeView(office: Office(usage: Usage(
            savedAt: .now - 4000, fiveHour: Usage.Window(used: 94, resetsAt: .now + 1230),
            week: Usage.Window(used: 100, resetsAt: .now + 300_000))))
        HStack {
            ForEach(BodyColour.all, id: \.self) { PixelArt(sprite: Sprite.editing[0], colour: $0, size: 18) }
        }
    }
    let renderer = ImageRenderer(content: sheet.background(.white))
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    try png.write(to: URL(filePath: ProcessInfo.processInfo.environment["OFFICE_SNAPSHOT"]!))
}
