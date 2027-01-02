import SwiftUI

struct PixelArt: View {
    let sprite: Sprite
    var colour: UInt32 = 0
    let size: CGFloat

    var body: some View {
        Image(decorative: sprite.image(body: colour), scale: 1)
            .interpolation(.none)
            .resizable()
            .frame(width: size, height: size)
    }
}

struct OfficeView: View {
    let office: Office
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @State private var opensAtLogin = LoginItem.isOn

    private static let columns = 3
    static let tileWidth: CGFloat = 132

    private var rows: [[Desk]] {
        let all = office.desks.all
        return stride(from: 0, to: all.count, by: Self.columns).map { Array(all[$0..<min($0 + Self.columns, all.count)]) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if rows.isEmpty {
                emptyOffice
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, desks in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<Self.columns, id: \.self) { column in
                        if column < desks.count {
                            DeskView(
                                desk: desks[column], office: office,
                                frame: reduceMotion ? 0 : office.frame,
                                hasWindow: (index + column).isMultiple(of: 2))
                        } else {
                            RoomTile(hasWindow: (index + column).isMultiple(of: 2))
                        }
                    }
                }
            }
            Divider()
            if let usage = office.usage {
                UsageView(usage: usage)
            }
            if office.notificationsOff {
                HStack {
                    Text("Notifications are off")
                    Spacer()
                    Button("Turn On…") { Notifier.openSettings() }
                }
                .font(.callout)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            HStack(spacing: 12) {
                Text(summary).foregroundStyle(.secondary)
                Spacer()
                Button("Journal") {
                    openWindow(id: LibraryWindow.id)
                    NSApp.activate()
                }
                .buttonStyle(.plain)
                Menu {
                    Toggle("Open at Login", isOn: $opensAtLogin)
                    Divider()
                    Button("Quit Claude Office") { NSApp.terminate(nil) }
                } label: {
                    Image(systemName: "gearshape").accessibilityLabel("Settings")
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: Self.tileWidth * CGFloat(Self.columns))
        .task { await office.checkNotifications() }
        .onChange(of: opensAtLogin) { _, on in
            LoginItem.set(on)
            // macos can say no, so show what really happened
            opensAtLogin = LoginItem.isOn
        }
    }

    private var emptyOffice: some View {
        VStack(spacing: 6) {
            PixelArt(sprite: .plant, size: 64)
            Text("Nobody's in").font(.headline)
            Text("Start claude in a terminal and it'll show up here.").foregroundStyle(.secondary)
        }
        .padding(24)
    }

    private var summary: String {
        let parts = [
            (office.desks.count(.needsYou), "waiting on you"), (office.desks.count(.done), "done"),
            (office.desks.count(.working), "working"), (office.desks.count(.asleep), "asleep"),
        ]
        let text = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
        return text.isEmpty ? "No sessions" : text
    }
}

struct DeskView: View {
    let desk: Desk
    let office: Office
    let frame: Int
    let hasWindow: Bool
    @State private var hovering = false

    var body: some View {
        Button { office.visit(desk) } label: {
            VStack(spacing: 0) {
                RoomTile(hasWindow: hasWindow, hasPlant: helpers < 2)
                    .overlay(alignment: .bottomLeading) { helper(1) }
                    .overlay(alignment: .bottomTrailing) { helper(2) }
                    .overlay(alignment: .bottom) {
                        PixelArt(sprite: sprite, colour: BodyColour.forProject(desk.session.cwd), size: 64)
                            .padding(.bottom, 2)
                    }
                VStack(spacing: 2) {
                    Text(desk.session.title)
                        .font(.callout.weight(.medium))
                        .lineLimit(2, reservesSpace: true)
                        .multilineTextAlignment(.center)
                    Text(desk.session.project)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(status(at: context.date))
                            .foregroundStyle(desk.mood == .needsYou ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                            .monospacedDigit()
                    }
                }
                .font(.caption)
                .padding(8)
                .frame(maxWidth: .infinity)
                .background(hovering ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear))
            }
            .frame(width: OfficeView.tileWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Go to this session")
        .contextMenu {
            Button("Copy resume command") { office.copyResumeCommand(desk) }
        }
    }

    private var helpers: Int { desk.mood == .working ? desk.doing.helpers : 0 }

    // theres only room for 2, the text says how many there really are
    @ViewBuilder private func helper(_ number: Int) -> some View {
        if helpers >= number {
            let frames = Sprite.editing
            PixelArt(
                sprite: frames[(frame + number) % frames.count],
                colour: BodyColour.forProject(desk.session.cwd), size: 32)
        }
    }

    private var sprite: Sprite {
        let frames = Sprite.frames(for: desk.mood, desk.doing.activity)
        // sleeping at full speed looks like panting
        let step = desk.mood == .asleep ? frame / 3 : frame
        return frames[step % frames.count]
    }

    private func status(at now: Date) -> String {
        let time = Office.length(now.timeIntervalSince(desk.since))
        return switch desk.mood {
        case .working where helpers > 0: "\(helpers) \(helpers == 1 ? "helper" : "helpers"), \(time)"
        case .working: "\(desk.doing.activity), \(time)"
        case .needsYou: "needs you, \(time)"
        case .done: "done \(time) ago"
        case .asleep: "asleep for \(time)"
        }
    }
}

struct RoomTile: View {
    let hasWindow: Bool
    var hasPlant = true

    var body: some View {
        VStack(spacing: 0) {
            Color(cgColor: .hex(0xE9D8BC))
                .overlay(alignment: hasWindow ? .topLeading : .bottomTrailing) {
                    if hasWindow {
                        PixelArt(sprite: .window, size: 48).padding(8)
                    } else if hasPlant {
                        PixelArt(sprite: .plant, size: 32)
                    }
                }
            Color(cgColor: .hex(0xC9A57B)).frame(height: 4)
            Color(cgColor: .hex(0xA97F56)).frame(height: 24)
        }
        .frame(width: OfficeView.tileWidth, height: 104)
        .clipped()
    }
}
