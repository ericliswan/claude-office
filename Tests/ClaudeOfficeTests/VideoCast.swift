import AppKit
import SwiftUI
import Testing
@testable import ClaudeOffice

/// The made up sessions in the showcase video
enum Cast {
    struct Member {
        var project: String
        var title: String
        var activity: Activity
        var folder: String { "/Users/me/code/\(project)" }
        var colour: UInt32 { BodyColour.forProject(folder) }
    }

    // these projects all land on different colours
    static let all = [
        Member(project: "chess-bot", title: "Teach it the opening book", activity: .editing),
        Member(project: "tiny-synth", title: "Fix the clicking on key up", activity: .running),
        Member(project: "recipe-box", title: "Add a shopping list", activity: .reading),
        Member(project: "star-map", title: "Label the southern stars", activity: .browsing),
        Member(project: "bird-log", title: "Sort sightings by season", activity: .thinking),
        Member(project: "bus-times", title: "Show the next three buses", activity: .editing),
    ]

    static func desks(answered: Bool = false) -> Desks {
        let now = Date.now.timeIntervalSince1970
        let ago: [Double] = [260, 75, 540, 130, 65, 190]
        func sessions(_ statuses: [String]) -> [LiveSession] {
            all.enumerated().map { index, member in
                let at = (now - ago[index]) * 1000
                return LiveSession(
                    pid: Int32(index + 1), sessionId: member.project, cwd: member.folder, startedAt: at,
                    name: member.title, status: statuses[index], statusUpdatedAt: at, promptedAt: at)
            }
        }
        var desks = Desks()
        _ = desks.update(with: sessions(Array(repeating: "busy", count: 6)))
        _ = desks.update(with: sessions(["busy", "busy", "busy", "busy", "idle", "waiting"]))
        if answered { _ = desks.update(with: sessions(["busy", "busy", "busy", "busy", "idle", "busy"])) }
        desks.update(doing: Dictionary(uniqueKeysWithValues: all.map {
            ($0.project, Doing(activity: $0.activity, helpers: $0.project == "recipe-box" ? 2 : 0))
        }))
        return desks
    }

    // the same numbers every time, so the video comes out the same
    struct Dice: RandomNumberGenerator {
        var state: UInt64 = 7
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    static func journal() -> [SavedSession] {
        let work: [(String, String, [String])] = [
            ("bus-times", "Show the next three buses", ["show the next three buses for each stop", "sort them by how soon they leave", "make the late ones red"]),
            ("duck-pond", "Stop the ducks overlapping", ["the ducks keep walking through each other, can you fix that", "give them a bit more room near the rocks", "make the ripples slower at night"]),
            ("chess-bot", "Teach it the opening book", ["load the opening book from a file", "only use it for the first ten moves"]),
            ("star-map", "Label the southern stars", ["add labels for the southern constellations", "the crux label is in the wrong spot"]),
            ("recipe-box", "Add a shopping list", ["make a shopping list from a recipe", "group the list by aisle", "the duck ragu recipe adds salt twice"]),
            ("tiny-synth", "Fix the clicking on key up", ["theres a click when i let go of a key", "try a longer release"]),
            ("bird-log", "Sort sightings by season", ["sort the sightings by season", "count the grey ducks separately"]),
            ("duck-pond", "Draw reflections in the water", ["draw wobbly reflections under the ducks", "skip every second row"]),
            ("chess-bot", "Undo a move", ["add an undo button", "undo should take back both moves"]),
            ("tiny-synth", "Add a second oscillator", ["add a second oscillator with detune"]),
            ("star-map", "Zoom with the trackpad", ["pinch to zoom around the cursor"]),
            ("duck-pond", "Let people throw bread", ["click to throw bread at the ducks", "the nearest three should race for it"]),
            ("recipe-box", "Scale a recipe up or down", ["let me change how many people its for"]),
            ("bus-times", "Remember my stops", ["save the stops i look at most"]),
        ]
        // heavier in the afternoon and evening
        let hours = [9, 10, 10, 11, 11, 13, 14, 14, 15, 15, 15, 16, 16, 17, 19, 20, 20, 21, 21, 21, 22, 23]
        let calendar = Calendar.current
        let now = Date.now
        var dice = Dice()
        var sessions: [SavedSession] = []
        for index in 0..<230 {
            let (project, title, texts) = work[index < work.count ? index : Int.random(in: 0..<work.count, using: &dice)]
            var start = now.addingTimeInterval(-1500 - Double(index) * 3900)
            if index > 1 {
                let day = calendar.date(byAdding: .day, value: -(1 + index * 175 / 230), to: calendar.startOfDay(for: now))!
                // days off now and then
                if [0, 1].contains(calendar.component(.weekday, from: day) % 7), Int.random(in: 0..<3, using: &dice) > 0 { continue }
                start = day.addingTimeInterval(Double(hours.randomElement(using: &dice)!) * 3600 + Double.random(in: 0..<3000, using: &dice))
            }
            let extra = index < work.count ? 0 : Int.random(in: 0...6, using: &dice)
            let prompts = (texts + (0..<extra).map { texts[$0 % texts.count] }).enumerated().map {
                Prompt(at: start.addingTimeInterval(Double($0) * 380 - 400), text: $1)
            }
            sessions.append(SavedSession(
                id: "\(index)", folder: "/Users/me/code/\(project)", name: title, branch: "main", prompts: prompts,
                tokens: [Journal.day(start, .current): Tokens(
                    read: Int.random(in: 1_000_000...6_000_000, using: &dice),
                    written: Int.random(in: 6000...60000, using: &dice) * (project == "duck-pond" ? 2 : 1))],
                hasTranscript: index < 60))
        }
        return sessions.sorted { $0.lastActive > $1.lastActive }
    }
}

// text gets drawn at the windows scale, so a normal one goes soft at 4k
private final class SharpWindow: NSWindow {
    var scale: CGFloat = 2
    override var backingScaleFactor: CGFloat { scale }
}

/// Real views from the app as sharp pictures, ready to go in the video
@MainActor final class Screen {
    let host: NSView
    let window: NSWindow
    private let scale: CGFloat

    init(_ view: some View, size: CGSize?, scale: CGFloat) async throws {
        let host = NSHostingView(rootView: view.background(.background).environment(\.displayScale, scale))
        let size = size ?? host.fittingSize
        let window = SharpWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.scale = scale
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        window.setContentSize(size)
        self.host = host
        self.window = window
        self.scale = scale
        // lists fill themselves in a moment later
        try await Task.sleep(for: .milliseconds(400))
    }

    func picture() throws -> CGImage {
        host.layoutSubtreeIfNeeded()
        let size = host.bounds.size
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.cgImage)
    }

    /// Types into the first text field, like a person would
    func type(_ text: String) async throws {
        let field = try #require(Self.field(in: host))
        if field.currentEditor() == nil { window.makeFirstResponder(field) }
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.insertText(text, replacementRange: NSRange(location: editor.string.utf16.count, length: 0))
        try await Task.sleep(for: .milliseconds(300))
    }

    private static func field(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap { field(in: $0) }.first
    }
}

func save(_ image: CGImage, to path: String) throws {
    try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: URL(filePath: path))
}
