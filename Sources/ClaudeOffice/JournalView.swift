import AppKit
import SwiftUI

struct LibraryWindow: View {
    static let id = "library"

    let library: Library
    let office: Office

    var body: some View {
        TabView {
            Tab("Journal", systemImage: "book") { JournalView(library: library, office: office) }
            Tab("Stats", systemImage: "chart.bar") {
                ScrollView { StatsView(sessions: library.sessions) }
            }
        }
        .frame(minWidth: 780, minHeight: 520)
        .task {
            while !Task.isCancelled {
                await library.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        }
        // without this the window has no dock icon and cant be found with cmd tab
        .onAppear { NSApp.setActivationPolicy(.regular) }
        .onDisappear { NSApp.setActivationPolicy(.accessory) }
    }
}

struct JournalView: View {
    let library: Library
    let office: Office
    @State private var search = ""
    @State private var selected: String?

    var body: some View {
        let shown = library.sessions.filter { !$0.realPrompts.isEmpty && $0.matches(search) }
        let session = shown.first { $0.id == selected } ?? shown.first
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                TextField("Search titles, projects and prompts", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding(10)
                List(selection: Binding { session?.id } set: { selected = $0 }) {
                    ForEach(Self.sections(shown), id: \.title) { section in
                        Section(section.title) {
                            ForEach(section.sessions) { JournalRow(session: $0) }
                        }
                    }
                }
                .overlay {
                    if shown.isEmpty {
                        Text(!library.loaded ? "Reading your sessions…" : search.isEmpty ? "No sessions yet" : "Nothing matches")
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                Text(library.problem ?? "\(shown.count) \(shown.count == 1 ? "session" : "sessions")")
                    .font(.caption)
                    .foregroundStyle(library.problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                    .padding(6)
            }
            .frame(width: 310)
            Divider()
            Group {
                if let session {
                    JournalPage(session: session, office: office).id(session.id)
                } else {
                    PixelArt(sprite: .plant, size: 96)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    nonisolated static func sections(
        _ sessions: [SavedSession], now: Date = .now, calendar: Calendar = .current
    ) -> [(title: String, sessions: [SavedSession])] {
        let today = calendar.startOfDay(for: now)
        var result: [(title: String, sessions: [SavedSession])] = []
        for session in sessions {
            let day = calendar.startOfDay(for: session.lastActive)
            let days = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            let title = switch days {
            case ...0: "Today"
            case 1: "Yesterday"
            case 2..<7: "Last 7 days"
            default: day.formatted(.dateTime.month(.wide).year())
            }
            if result.last?.title == title {
                result[result.count - 1].sessions.append(session)
            } else {
                result.append((title, [session]))
            }
        }
        return result
    }
}

private struct JournalRow: View {
    let session: SavedSession

    var body: some View {
        HStack(spacing: 8) {
            PixelArt(sprite: Sprite.editing[0], colour: BodyColour.forProject(session.folder), size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.title).lineLimit(1)
                Text("\(session.project), \(session.lastActive.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct JournalPage: View {
    let session: SavedSession
    let office: Office
    @State private var copied = false

    private var desk: Desk? { office.desks.all.first { $0.session.sessionId == session.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 14) {
                    PixelArt(
                        sprite: Sprite.frames(for: desk?.mood ?? .asleep)[0],
                        colour: BodyColour.forProject(session.folder), size: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.title).font(.title2.weight(.semibold))
                        Text(place).foregroundStyle(.secondary)
                        Text(facts).foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled)
                }
                resume
                if !session.pullRequests.isEmpty {
                    part("Pull requests") {
                        ForEach(session.pullRequests, id: \.self) { link in
                            if let url = URL(string: link.url) {
                                Link("\(link.repo) #\(link.number)", destination: url)
                            }
                        }
                    }
                }
                if let last = session.realPrompts.last {
                    part("Where you left off") { Text(last.text).textSelection(.enabled) }
                }
                part("Everything you asked") {
                    Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 8) {
                        ForEach(Array(session.prompts.enumerated()), id: \.offset) { _, prompt in
                            GridRow {
                                Text(prompt.at.formatted(.dateTime.day().month().hour().minute()))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                Text(prompt.text)
                                    .foregroundStyle(prompt.isCommand ? .secondary : .primary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var resume: some View {
        if let desk {
            Button("Go to Session") { office.visit(desk) }
        } else if session.hasTranscript {
            Button(copied ? "Copied" : "Copy Resume Command") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(session.resumeCommand, forType: .string)
                copied = true
            }
            .help(session.resumeCommand)
        } else {
            Text("Claude Code has deleted this session's transcript, so it can't be resumed.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var place: String {
        let folder = (session.folder as NSString).abbreviatingWithTildeInPath
        return session.branch.map { "\(folder), on \($0)" } ?? folder
    }

    private var facts: String {
        let asked = session.realPrompts.count
        let written = session.tokens.values.reduce(Tokens(), +).written
        return ["\(asked) \(asked == 1 ? "prompt" : "prompts")", written > 0 ? "\(StatsView.short(written)) tokens written" : nil]
            .compactMap(\.self).joined(separator: ", ")
    }

    private func part(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content()
        }
    }
}
