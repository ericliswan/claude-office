import AppKit
import SwiftUI
import Testing
@testable import ClaudeOffice

@Test func journalGroupsByHowLongAgo() {
    let calendar = Calendar.current
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!
    let sessions = [0, 0, 1, 5, 7, 40].enumerated().map { index, days in
        SavedSession(
            id: "\(index)", folder: "/tmp/pond",
            prompts: [Prompt(at: calendar.date(byAdding: .day, value: -days, to: now)!, text: "hi")])
    }
    let sections = JournalView.sections(sessions, now: now)
    #expect(sections.map(\.sessions.count) == [2, 1, 1, 1, 1])
    #expect(sections.prefix(3).map(\.title) == ["Today", "Yesterday", "Last 7 days"])
}

@Test func hoursReadLikeAClock() {
    #expect([0, 9, 12, 23].map(StatsView.clock) == ["12am", "9am", "12pm", "11pm"])
}

/// Made up sessions, so a picture of the window never shows real ones
func pretendSessions() -> [SavedSession] {
    let work = [
        ("duck-pond", "Stop the ducks overlapping", "make the ripples slower at night"),
        ("recipe-box", "Add a shopping list", "group the list by aisle"),
        ("tiny-synth", "Fix the clicking on key up", "try a longer release"),
        ("star-map", "Label the southern constellations", "the crux label is in the wrong spot"),
    ]
    var random = SystemRandomNumberGenerator()
    return (0..<120).map { index in
        let (folder, name, text) = work[[0, 1, 2, 0, 3, 0, 1][index % 7]]
        let start = Date.now.addingTimeInterval(-Double(index) * 100_000 - 3000)
        let prompts = (0..<Int.random(in: 1...12, using: &random)).map {
            Prompt(at: start.addingTimeInterval(Double($0) * -400), text: $0 == 0 ? text : "\(name.lowercased()), part \($0)")
        }
        return SavedSession(
            id: "\(index)", folder: "/Users/me/\(folder)", name: name, branch: index % 3 == 0 ? "main" : nil,
            prompts: prompts.reversed(),
            pullRequests: index == 0 ? [PullRequest(number: 12, url: "https://example.com", repo: "me/duck-pond")] : [],
            tokens: index < 25 ? [Journal.day(start, .current): Tokens(read: 4_000_000, written: 9000 * (1 + index % 5))] : [:],
            hasTranscript: index < 25)
    }
}

@MainActor private func picture(_ view: some View, dark: Bool, size: CGSize, to path: String) async throws {
    let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).background(.background))
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    // lists fill themselves in a moment later
    try await Task.sleep(for: .milliseconds(300))
    host.layoutSubtreeIfNeeded()
    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try #require(bitmap.representation(using: .png, properties: [:])).write(to: URL(filePath: path))
}

// OFFICE_WINDOWS=/tmp swift test draws the journal and stats with made up sessions
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["OFFICE_WINDOWS"] != nil))
func windowPictures() async throws {
    let folder = ProcessInfo.processInfo.environment["OFFICE_WINDOWS"]!
    let sessions = pretendSessions()
    for dark in [false, true] {
        let mode = dark ? "dark" : "light"
        try await picture(
            JournalView(library: Library(sessions: sessions), office: Office()), dark: dark,
            size: CGSize(width: 960, height: 600), to: "\(folder)/journal-\(mode).png")
        try await picture(
            StatsView(sessions: sessions), dark: dark, size: CGSize(width: 800, height: 860), to: "\(folder)/stats-\(mode).png")
    }
}
