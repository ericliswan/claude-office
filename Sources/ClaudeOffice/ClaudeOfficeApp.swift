import SwiftUI

@main
struct ClaudeOfficeApp: App {
    @State private var office: Office
    @State private var library: Library

    init() {
        let office = Office()
        office.open()
        _office = State(initialValue: office)
        let library = Library()
        library.open()
        _library = State(initialValue: library)
    }

    var body: some Scene {
        MenuBarExtra {
            OfficeView(office: office)
        } label: {
            MenuBarLabel(office: office)
        }
        .menuBarExtraStyle(.window)

        Window("Claude Office", id: LibraryWindow.id) {
            LibraryWindow(library: library, office: office)
        }
        .defaultSize(width: 960, height: 680)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

struct MenuBarLabel: View {
    let office: Office

    var body: some View {
        let waiting = office.desks.count(.needsYou) + office.desks.count(.done)
        Image(nsImage: avatar)
            .accessibilityLabel("Claude Office")
        if waiting > 0 {
            Text("\(waiting)")
        }
    }

    private var avatar: NSImage {
        let desk = office.desks.mostUrgent
        let mood = desk?.mood ?? .asleep
        let frames = Sprite.frames(for: mood, desk?.doing.activity ?? .editing)
        let still = mood == .asleep || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let sprite = frames[still ? 0 : office.menuBarFrame % frames.count]
        let colour = desk.map { BodyColour.forProject($0.session.cwd) } ?? BodyColour.all[0]
        return NSImage(cgImage: sprite.image(body: colour), size: NSSize(width: 18, height: 18))
    }
}
