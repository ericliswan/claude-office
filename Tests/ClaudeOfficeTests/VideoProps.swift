import SwiftUI
@testable import ClaudeOffice

// the bits around the app that arent the app, so these are drawn to look like macos

struct MenuBarStrip: View {
    let office: Office

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "apple.logo")
            Text("Terminal").fontWeight(.bold)
            Text("Shell")
            Text("Edit")
            Text("View")
            Spacer()
            HStack(spacing: 4) { MenuBarLabel(office: office) }.frame(width: 50)
            HStack(spacing: 14) {
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text("Fri 9:41 AM")
            }
            .frame(width: 176, alignment: .trailing)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 14)
        .frame(width: 960, height: 24)
    }
}

struct NotificationBanner: View {
    let title: String
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottom) {
                Color(cgColor: .hex(0xE9D8BC))
                Color(cgColor: .hex(0xA97F56)).frame(height: 11)
                PixelArt(sprite: Sprite.editing[0], colour: 0xD97757, size: 32).padding(.bottom, 2)
            }
            .frame(width: 38, height: 38)
            .clipShape(.rect(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(text)
            }
            .font(.system(size: 13))
            Spacer()
            Text("now").font(.system(size: 11)).foregroundStyle(.secondary).frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(12)
        .frame(width: 360, height: 64)
    }
}

struct WindowBar: View {
    let selected: Int

    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) {
                    Circle().fill(Color(cgColor: .hex($0))).frame(width: 12, height: 12)
                }
                Text("Claude Office").font(.system(size: 15, weight: .bold)).padding(.leading, 12)
                Spacer()
            }
            .padding(.leading, 18)
            HStack(spacing: 2) {
                tab("Journal", 0)
                tab("Stats", 1)
            }
            .padding(2)
            .background(Color(white: 0.89), in: .rect(cornerRadius: 7))
        }
        .frame(width: 800, height: 46)
        .background(Color(white: 0.965))
        .overlay(alignment: .bottom) { Color(white: 0.85).frame(height: 1) }
    }

    private func tab(_ name: String, _ number: Int) -> some View {
        Text(name)
            .font(.system(size: 13))
            .frame(width: 76, height: 24)
            .background(selected == number ? Color.white : .clear, in: .rect(cornerRadius: 5))
    }
}

struct TerminalWindow: View {
    enum Step { case elsewhere, asking, answered }

    let step: Step
    private var selected: Int { step == .elsewhere ? 0 : 5 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) {
                    Circle().fill(Color(cgColor: .hex($0))).frame(width: 12, height: 12)
                }
            }
            .padding(12)
            HStack(spacing: 1) {
                ForEach(Array(Cast.all.enumerated()), id: \.offset) { index, member in
                    Text(member.project)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(index == selected ? 0.95 : 0.5))
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(Color(cgColor: .hex(index == selected ? 0x1F1A17 : 0x37302B)))
                }
            }
            VStack(alignment: .leading, spacing: 10) { lines }
                .font(.system(size: 17, design: .monospaced))
                .foregroundStyle(Color(cgColor: .hex(0xE8DFD3)))
                .padding(22)
            Spacer(minLength: 0)
        }
        .frame(width: 700, height: 340)
        .background(Color(cgColor: .hex(0x1F1A17)))
    }

    @ViewBuilder private var lines: some View {
        let quiet = Color(cgColor: .hex(0x9A8D80)), teal = Color(cgColor: .hex(0x4FAE9F))
        if step == .elsewhere {
            Text("> load the opening book from a file").foregroundStyle(quiet)
            Text("Reading openings.txt")
            Text("Editing book.py")
        } else {
            Text("> show the next three buses for each stop").foregroundStyle(quiet)
            Text("There are two bus feeds. Which should I use?")
            Text(step == .asking ? "❯ 1. The live one" : "✓ 1. The live one").foregroundStyle(teal)
            Text("  2. The printed timetable").foregroundStyle(step == .asking ? Color(cgColor: .hex(0xE8DFD3)) : quiet)
            if step == .answered { Text("Editing stops.py") }
        }
    }
}
