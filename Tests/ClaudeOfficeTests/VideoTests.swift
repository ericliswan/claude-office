import AppKit
import SwiftUI
import Testing
@testable import ClaudeOffice

private let settings = ProcessInfo.processInfo.environment

// OFFICE_VIDEO=/tmp/showcase.mp4 swift test --filter video makes the showcase video, needs ffmpeg
// OFFICE_STILLS=/tmp/stills OFFICE_TIMES=1,5.5 saves single frames instead
@MainActor @Test(.enabled(if: settings["OFFICE_VIDEO"] != nil || settings["OFFICE_STILLS"] != nil))
func video() async throws {
    let showcase = try await Showcase()
    if let folder = settings["OFFICE_STILLS"] {
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for time in (settings["OFFICE_TIMES"] ?? "").split(separator: ",").compactMap({ Double($0) }) {
            showcase.draw(at: time)
            try save(try #require(showcase.stage.ctx.makeImage()), to: folder + String(format: "/%05.2f.png", time))
        }
        return
    }
    let output = URL(filePath: settings["OFFICE_VIDEO"]!)
    let sound = FileManager.default.temporaryDirectory.appending(path: "showcase-\(UUID()).wav")
    defer { try? FileManager.default.removeItem(at: sound) }
    try Showcase.sound().write(to: sound)

    let ffmpeg = Process(), pipe = Pipe()
    ffmpeg.executableURL = URL(filePath: "/usr/bin/env")
    ffmpeg.arguments = """
        ffmpeg -v error -y -f rawvideo -pix_fmt bgra -s \(Stage.width)x\(Stage.height) -r 60 -i - -i \(sound.path) \
        -vf scale=out_color_matrix=bt709:out_range=tv,format=yuv420p \
        -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
        -c:v libx264 -crf 18 -preset medium -c:a aac -b:a 160k -movflags +faststart -shortest
        """.split(separator: " ").map(String.init) + [output.path]
    ffmpeg.standardInput = pipe
    try ffmpeg.run()
    for frame in 0..<Int(Showcase.length * 60) {
        try autoreleasepool {
            showcase.draw(at: Double(frame) / 60)
            try pipe.fileHandleForWriting.write(contentsOf: showcase.stage.pixels)
        }
    }
    try pipe.fileHandleForWriting.close()
    ffmpeg.waitUntilExit()
    #expect(ffmpeg.terminationStatus == 0)
}

@MainActor final class Showcase {
    static let length = 46.0
    // everything under here is the caption bar
    static let ground = 900.0

    // the views are shown at double size already
    private static let sharp = 2 * CGFloat(Stage.detail)

    let stage = Stage()
    private let panels, journals, terminals, bars, windowBars, banners: [CGImage]
    private let stats: CGImage
    private let quietDays: [Bool]

    static let captions: [(from: Double, to: Double, text: String)] = [
        (0.5, 1.95, "Six Claude sessions."),
        (2.05, 3.9, "Which one needs you?"),
        (4.2, 6.4, "Put them in an office."),
        (7, 13.6, "See what each one is doing"),
        (14.6, 16.9, "It waves when it needs you"),
        (17.1, 19.9, "It tells you when it's done"),
        (20.7, 23.5, "It lives in your menu bar"),
        (23.7, 27.7, "Click one to jump to its tab"),
        (28.5, 33.9, "Search everything you've asked"),
        (34.5, 39.9, "See when you're busiest"),
        (42.4, 47, "Your journal stays on your Mac"),
    ]

    // where avatar i pops out of its terminal
    private static func arrives(_ i: Int) -> Double { 4.4 + Double(i) * 0.125 }
    private static func sleeps(_ i: Int) -> Double { 41.75 + Double(i) * 0.125 }
    private static let waves = 14.5, flag = 17.0
    private static let opens = 21.75, visits = 25.0, answers = 26.5
    private static let journal = 28.0, typing = 30.0, toStats = 34.25, leaves = 40.0

    init() async throws {
        panels = try await [0, 1].asyncMap { frame in
            try await Screen(OfficeView(office: Office(desks: Cast.desks(), frame: frame)), size: nil, scale: Self.sharp).picture()
        }
        bars = try await [false, true].asyncMap {
            try await Screen(MenuBarStrip(office: Office(desks: Cast.desks(answered: $0))), size: nil, scale: Self.sharp).picture()
        }
        terminals = try await [TerminalWindow.Step.elsewhere, .asking, .answered].asyncMap {
            try await Screen(TerminalWindow(step: $0), size: nil, scale: Self.sharp).picture()
        }
        windowBars = try await [0, 1].asyncMap { try await Screen(WindowBar(selected: $0), size: nil, scale: Self.sharp).picture() }
        banners = try await [
            NotificationBanner(title: "Show the next three buses needs you", text: "Waiting for you"),
            NotificationBanner(title: "Sort sightings by season", text: "Done after 4m in bird-log"),
        ].asyncMap { try await Screen($0, size: nil, scale: Self.sharp).picture() }

        let library = Library(sessions: Cast.journal())
        let screen = try await Screen(JournalView(library: library, office: Office()), size: CGSize(width: 800, height: 350), scale: Self.sharp)
        var pictures = [try screen.picture()]
        for letter in "duck" {
            try await screen.type(String(letter))
            pictures.append(try screen.picture())
        }
        journals = pictures
        stats = try await Screen(StatsView(sessions: library.sessions), size: CGSize(width: 800, height: 798), scale: Self.sharp).picture()
        let bitmap = NSBitmapImageRep(cgImage: stats)
        quietDays = (0..<182).map { day in
            let colour = bitmap.colorAt(x: (62 + day / 7 * 32) * Stage.detail, y: (142 + day % 7 * 32) * Stage.detail)
            return (colour?.saturationComponent ?? 0) < 0.05
        }
    }

    private func ease(_ t: Double, _ from: Double, _ to: Double) -> Double {
        let x = min(1, max(0, (t - from) / (to - from)))
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    private func settle(_ t: Double, _ from: Double, _ to: Double) -> Double {
        1 - pow(1 - min(1, max(0, (t - from) / (to - from))), 4)
    }

    // goes a bit past 1 then comes back
    private func pop(_ t: Double, _ from: Double, _ length: Double = 0.4) -> Double {
        let x = min(1, max(0, (t - from) / length)) - 1
        return x == -1 ? 0 : 1 + 2.7 * x * x * x + 1.7 * x * x
    }

    private func hop(_ t: Double, _ from: Double, _ height: Double) -> Double {
        let x = (t - from) / 0.36
        return (0...1).contains(x) ? 4 * x * (1 - x) * height : 0
    }

    private struct Camera { var x, scale, floor: Double }

    private func camera(at t: Double) -> Camera {
        var camera = Camera(x: 64, scale: 15, floor: 740)
        let moves: [(Double, Double, Camera)] = [
            (6, 7.2, Camera(x: 22, scale: 30, floor: 720)),
            (8.8, 9.8, Camera(x: 53.5, scale: 30, floor: 720)),
            (11.2, 12.2, Camera(x: 85, scale: 30, floor: 720)),
            (13.4, 14.3, Camera(x: 106, scale: 30, floor: 720)),
            (19.8, 21.2, Camera(x: 190, scale: 30, floor: 720)),
            (39.9, 41.5, Camera(x: 64, scale: 15, floor: 740)),
        ]
        for (from, to, next) in moves {
            let part = ease(t, from, to)
            camera.x += (next.x - camera.x) * part
            camera.scale *= pow(next.scale / camera.scale, part)
            camera.floor += (next.floor - camera.floor) * part
        }
        return camera
    }

    private static func centre(_ i: Int) -> Double { 11.5 + Double(i) * 21 }

    private func room(at t: Double) {
        let camera = camera(at: t), unit = camera.scale, floor = camera.floor.rounded()
        func across(_ x: Double) -> Double { (960 + (x - camera.x) * unit).rounded() }
        let night = ease(t, 41, 42.6)

        stage.rect(0, 0, 1920, floor, 0xE9D8BC)
        stage.rect(0, floor, 1920, Self.ground - floor, 0xA97F56)
        stage.rect(0, floor - unit, 1920, unit, 0xC9A57B)
        for spot in -2...6 {
            let x = across(22 + Double(spot) * 42 - 8)
            guard x > -16 * unit, x < 1920 else { continue }
            stage.sprite(.window, "window", x: x, y: floor - 33 * unit, size: 16 * unit)
        }
        for spot in [-20.0, 22, 85, 148, 211] {
            stage.sprite(.plant, "plant", x: across(spot - 4), y: floor - 8 * unit, size: 8 * unit)
        }
        for i in 0..<6 { avatar(i, at: t, camera, x: across(Self.centre(i))) }
        guard night > 0 else { return }
        // multiply keeps the colours, a see through blue just turns everything grey
        stage.ctx.setBlendMode(.multiply)
        stage.rect(0, 0, 1920, Self.ground, 0x5560A6, night)
        stage.ctx.setBlendMode(.normal)
        for spot in -1...3 {
            let left = across(22 + Double(spot) * 42 - 8), top = floor - 33 * unit
            for (x, y, w, h) in [(4.0, 4.0, 2.0, 3.0), (5, 3, 2, 1), (5, 7, 2, 1)] where spot == 1 {
                stage.rect(left + x * unit, top + y * unit, w * unit, h * unit, 0xFFF1B8, night)
            }
            for (x, y) in [(10.0, 4.0), (12, 6), (4, 10), (11, 11)] {
                stage.rect(left + x * unit, top + y * unit, unit / 2, unit / 2, 0xFFFFFF, night * 0.9)
            }
        }
    }

    private func mood(_ i: Int, at t: Double) -> Mood {
        if t >= Self.sleeps(i) { return .asleep }
        if i == 5, t >= Self.waves, t < Self.answers { return .needsYou }
        if i == 4, t >= Self.flag { return .done }
        return .working
    }

    private func avatar(_ i: Int, at t: Double, _ camera: Camera, x: Double) {
        let member = Cast.all[i], unit = camera.scale, start = Self.arrives(i)
        guard t > start, x > -16 * unit, x < 1920 + 16 * unit else { return }
        let mood = mood(i, at: t)
        let step = Int(t / 0.4) + i
        let frame = (mood == .asleep ? step / 3 : step) % 2
        let jump = hop(t, start + 0.3, 3) + hop(t, Self.sleeps(i), 1) + (i == 5 ? hop(t, Self.waves, 4) : 0) + (i == 4 ? hop(t, Self.flag, 4) : 0)
        let size = 16 * unit * pop(t, start)
        let feet = camera.floor.rounded() + 5.5 * unit - (jump * unit).rounded()
        stage.sprite(
            Sprite.frames(for: mood, member.activity)[frame], "\(mood) \(member.activity) \(frame)",
            colour: member.colour, x: x - (size / 2).rounded(), y: feet - size, size: size)

        // bits of terminal flying off
        let burst = (t - start) / 0.5
        if burst < 1 {
            for bit in 0..<10 {
                let angle = Double(bit) / 10 * 2 * .pi, far = (4 + 9 * (1 - pow(1 - burst, 3))) * unit
                stage.rect(
                    (x + cos(angle) * far).rounded(), (feet - 7 * unit + sin(angle) * far).rounded(),
                    unit, unit, bit.isMultiple(of: 2) ? member.colour : 0x3A322C, 1 - burst)
            }
        }
        if member.project == "recipe-box", mood == .working {
            for side in 0..<2 {
                let small = 8 * unit * pop(t, 10.25 + Double(side) * 0.25)
                guard small > 0 else { continue }
                let middle = x + (side == 0 ? -10 : 10) * unit, frame = (step + side) % 2
                stage.sprite(
                    Sprite.editing[frame], "helper \(frame)", colour: member.colour,
                    x: middle - (small / 2).rounded(), y: camera.floor.rounded() + 6.5 * unit - small, size: small)
            }
        }
        let shown = min(1, max(0, (unit - 24) / 6))
        guard shown > 0 else { return }
        let (label, colour): (String, UInt32) = switch mood {
        case .needsYou: ("needs you", 0xC62F35)
        case .done: ("done", 0x2F7A50)
        default: (member.project == "recipe-box" && t > 10.25 ? "2 helpers" : "\(member.activity)", 0x5E4630)
        }
        stage.text(label, x: x, y: camera.floor.rounded() - 13 * unit, scale: 6, colour, centred: true, alpha: shown)
    }

    private func terminals(at t: Double) {
        let camera = camera(at: t)
        for i in 0..<6 {
            let start = Self.arrives(i)
            guard t < start + 0.12 else { continue }
            let move = ease(t, 3.75, start)
            let size = pop(t, 0.2 + Double(i) * 0.125) * (1 - 0.62 * move) * (1 - max(0, (t - start) / 0.12))
            let x = 390 + Double(i % 3) * 570, y = 240 + Double(i / 3) * 390
            let endX = 960 + (Self.centre(i) - camera.x) * camera.scale, endY = camera.floor - 2.5 * camera.scale
            let w = 520 * size, h = 330 * size
            let left = x + (endX - x) * move - w / 2, top = y + (endY - y) * move - h / 2, u = size * 5
            stage.rounded(CGRect(x: left, y: top, width: w, height: h), radius: 14 * size) {
                stage.rect(left, top, w, h, 0x2C2521)
                stage.rect(left, top, w, 9 * u, 0x453B34)
                for (dot, colour) in [0xFF5F57, 0xFEBC2E, 0x28C840].enumerated() {
                    stage.rect(left + (4 + Double(dot) * 5) * u, top + 3 * u, 3 * u, 3 * u, UInt32(colour))
                }
                stage.text("claude", x: left + w / 2, y: top + 2 * u, scale: u * 0.8, 0xB9AB9C, centred: true)
                for (line, long) in [62.0, 44, 70].enumerated() {
                    stage.rect(left + 6 * u, top + (16 + Double(line) * 8) * u, long * u, 3 * u, 0x5A4E45)
                }
                stage.text(">", x: left + 6 * u, y: top + 49 * u, scale: u, 0xE8DFD3)
                if Int(t / 0.5).isMultiple(of: 2) { stage.rect(left + 13 * u, top + 49 * u, 4 * u, 7 * u, 0xE8DFD3) }
            }
        }
    }

    private func card(_ rect: CGRect, radius: Double, _ draw: () -> Void) {
        stage.ctx.saveGState()
        // shadows ignore the scale of the drawing
        let detail = Double(Stage.detail)
        stage.ctx.setShadow(offset: CGSize(width: 0, height: -12 * detail), blur: 36 * detail, color: CGColor(gray: 0, alpha: 0.35))
        stage.ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        stage.ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        stage.ctx.fillPath()
        stage.ctx.restoreGState()
        stage.rounded(rect, radius: radius, draw)
    }

    private func place(_ image: CGImage, _ x: Double, _ y: Double) {
        stage.image(image, CGRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: image.stageSize))
    }

    private func banner(_ number: Int, from: Double, to: Double, at t: Double) {
        guard t > from, t < to + 0.4 else { return }
        let image = banners[number], w = image.stageSize.width, h = image.stageSize.height
        let x = 1920 - (w + 36) * (settle(t, from, from + 0.5) - ease(t, to, to + 0.4)), y = 36.0
        card(CGRect(x: x.rounded(), y: y, width: w, height: h), radius: 28) { place(image, x, y) }
    }

    private static let panelAt = CGPoint(x: 1060, y: 58)

    private func desktop(at t: Double) {
        guard t > 20.4, t < 41 else { return }
        let slide = settle(t, 20.4, 21) - ease(t, 40, 40.6)

        if t > 21, t < 28.6 {
            let y = 130 + 900 * (1 - settle(t, 20.9, 21.6) + ease(t, 27.9, 28.5))
            let step = t < Self.visits + 0.15 ? 0 : t < Self.answers ? 1 : 2
            let lift = step > 0 ? hop(t, Self.visits + 0.15, 18) : 0
            let image = terminals[step]
            card(CGRect(x: 260, y: (y - lift).rounded(), width: image.stageSize.width, height: image.stageSize.height), radius: 22) {
                place(image, 260, y - lift)
            }
        }
        if t > Self.journal { library(at: t) }

        let top = -48 * (1 - slide)
        stage.rect(0, top, 1920, 48, 0xF6EFE4)
        place(bars[t < Self.answers ? 0 : 1], 0, top)

        if t > Self.opens, t < Self.visits + 0.4 {
            let gone = ease(t, Self.visits + 0.1, Self.visits + 0.35), image = panels[Int(t / 0.4) % 2]
            let part = settle(t, Self.opens, Self.opens + 0.25)
            stage.ctx.saveGState()
            stage.ctx.setAlpha(part * (1 - gone))
            stage.ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            let y = Self.panelAt.y - 20 * (1 - part)
            card(CGRect(x: Self.panelAt.x, y: y.rounded(), width: image.stageSize.width, height: image.stageSize.height), radius: 20) {
                place(image, Self.panelAt.x, y)
            }
            stage.ctx.endTransparencyLayer()
            stage.ctx.restoreGState()
        }
    }

    private func library(at t: Double) {
        let y = 74 + 900 * (1 - settle(t, Self.journal, Self.journal + 0.7) + ease(t, Self.leaves, Self.leaves + 0.6))
        guard y < Self.ground else { return }
        let x = 160.0, onStats = t > Self.toStats
        card(CGRect(x: x, y: y.rounded(), width: 1600, height: 792), radius: 22) {
            let top = y.rounded() + 92
            stage.clipped(to: [CGRect(x: x, y: top, width: 1600, height: 700)]) {
                stage.rect(x, top, 1600, 700, 0xFFFFFF)
                if onStats {
                    statistics(at: t, x: x, y: top)
                } else {
                    place(journals[min(4, max(0, Int((t - Self.typing) / 0.25) + 1))], x, top)
                }
            }
            place(windowBars[onStats ? 1 : 0], x, y)
        }
    }

    private func statistics(at t: Double, x: Double, y: Double) {
        let y = y - (660 * ease(t, 36.5, 37.7)).rounded()
        place(stats, x, y)
        // cover it with empty squares and take them away a week at a time
        let weeks = (t - Self.toStats - 0.25) / 0.055
        for day in 0..<182 where !quietDays[day] && Double(day / 7) > weeks - Double(day % 7) * 0.5 {
            stage.ctx.setFillColor(CGColor.hex(0xF0F0F0))
            stage.ctx.addPath(CGPath(
                roundedRect: CGRect(x: x + 48 + Double(day / 7) * 32, y: y + 128 + Double(day % 7) * 32, width: 28, height: 28),
                cornerWidth: 6, cornerHeight: 6, transform: nil))
            stage.ctx.fillPath()
        }
        let line = 998 - 260 * settle(t, 37.1, 38.2)
        stage.rect(x + 90, y + 738, 1384, min(line, 867) - 738, 0xFFFFFF)
        if line > 869 { stage.rect(x + 90, y + 869, 1384, line - 869, 0xFFFFFF) }
        let along = 890 * settle(t, 37.4, 38.6)
        stage.rect(x + 494 + along, y + 1140, max(0, 890 - along), 410, 0xFFFFFF)
    }

    private static let clicks = [opens, visits, answers, typing - 0.4, toStats]

    private func cursor(at t: Double) {
        guard t > 20.8, t < 40.6 else { return }
        var x = 1500.0, y = 960.0
        let stops: [(Double, Double, Double, Double)] = [
            (20.9, 21.65, 1512, 26), (23.6, 24.7, 1722, 520), (25.6, 26.3, 420, 560),
            (28.7, 29.5, 420, 190), (33.3, 34.1, 1040, 122), (34.9, 35.8, 1540, 640), (40, 40.6, 1540, 1000),
        ]
        for (from, to, nextX, nextY) in stops {
            let part = ease(t, from, to)
            x += (nextX - x) * part
            y += (nextY - y) * part
        }
        let press = Self.clicks.contains { abs(t - $0) < 0.08 } ? 0.85 : 1.0
        for click in Self.clicks where t > click && t < click + 0.35 {
            let part = (t - click) / 0.35, r = 10 + 34 * part
            stage.ctx.setStrokeColor(CGColor.hex(0xD97757).copy(alpha: 1 - part)!)
            stage.ctx.setLineWidth(5)
            stage.ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
        let shape: [(Double, Double)] = [(0, 0), (0, 17), (4, 13.2), (6.8, 19.6), (9.6, 18.4), (6.9, 12.2), (12.2, 12.2)]
        let path = CGMutablePath()
        path.addLines(between: shape.map { CGPoint(x: x + $0.0 * 2.6 * press, y: y + $0.1 * 2.6 * press) })
        path.closeSubpath()
        stage.ctx.addPath(path)
        stage.ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        stage.ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
        stage.ctx.setLineWidth(3)
        stage.ctx.setLineJoin(.round)
        stage.ctx.drawPath(using: .fillStroke)
    }

    func draw(at t: Double) {
        stage.rect(0, 0, 1920, 1080, 0x1B1512)
        if t > 3.9 {
            // the room comes up in chunky columns, middle first
            let columns = (0..<32).map { column in
                let from = 4 + abs(Double(column) - 15.5) * 0.02 + Double(column * 7 % 5) * 0.03
                let height = Self.ground * settle(t, from, from + 0.5)
                return CGRect(x: Double(column) * 60, y: Self.ground - height, width: 60, height: height)
            }
            stage.clipped(to: t > 6 ? [CGRect(x: 0, y: 0, width: 1920, height: Self.ground)] : columns) { room(at: t) }
        }
        if t < 6 { terminals(at: t) }
        banner(0, from: Self.waves + 0.3, to: 16.75, at: t)
        banner(1, from: Self.flag + 0.3, to: 19.6, at: t)
        desktop(at: t)
        if t > 42.2 {
            stage.text("Claude Office", x: 960, y: 66 - 30 * (1 - settle(t, 42.2, 42.8)), scale: 17, 0xFFF6E4, centred: true, alpha: settle(t, 42.2, 42.8))
        }
        stage.rect(0, Self.ground, 1920, 1080 - Self.ground, 0x1B1512)
        cursor(at: t)
        for caption in Self.captions where t >= caption.from && t < caption.to {
            let left = (960 - Stage.textWidth(caption.text, scale: 9) / 2).rounded()
            let letters = Int((t - caption.from) / 0.03)
            stage.text(String(caption.text.prefix(letters)), x: left, y: 954, scale: 9, 0xFFF6E4)
        }
    }

    static func sound() -> Sound {
        var sound = Sound(seconds: length)
        sound.music(from: 0, full: 4, calm: 40, end: 45)
        for caption in captions {
            for letter in stride(from: 0, to: caption.text.count, by: 2) {
                sound.play(.noise, 6000, at: caption.from + Double(letter) * 0.03, for: 0.02, volume: 0.06)
            }
        }
        for i in 0..<6 {
            sound.play(.triangle, 220, at: 0.2 + Double(i) * 0.125, for: 0.08, volume: 0.2)
            sound.play(.square, 260 + Double(i) * 50, at: arrives(i), for: 0.14, volume: 0.13, slideTo: 620 + Double(i) * 90)
            sound.play(.triangle, 520 - Double(i) * 40, at: sleeps(i), for: 0.3, volume: 0.12, slideTo: 260 - Double(i) * 20)
        }
        for side in 0..<2 { sound.play(.square, 500, at: 10.25 + Double(side) * 0.25, for: 0.1, volume: 0.1, slideTo: 1000) }
        for (note, at) in [(81, waves), (81, waves + 0.125), (86, waves + 0.25)] {
            sound.play(.square, Sound.pitch(note), at: at, for: 0.2, volume: 0.14)
        }
        for (step, note) in [72, 76, 79, 84].enumerated() {
            sound.play(.square, Sound.pitch(note), at: flag + Double(step) * 0.09, for: 0.35, volume: 0.13)
        }
        for click in clicks {
            sound.play(.noise, 12000, at: click, for: 0.03, volume: 0.22)
            sound.play(.triangle, 900, at: click, for: 0.05, volume: 0.15, slideTo: 300)
        }
        for key in 0..<4 { sound.play(.noise, 7000, at: typing + Double(key) * 0.25, for: 0.04, volume: 0.2) }
        for step in 0..<13 {
            sound.play(.triangle, 330 + Double(step) * 45, at: toStats + 0.25 + Double(step) * 0.11, for: 0.08, volume: 0.09)
        }
        return sound
    }
}

private extension Array {
    @MainActor func asyncMap<T>(_ change: @MainActor (Element) async throws -> T) async rethrows -> [T] {
        var out: [T] = []
        for item in self { out.append(try await change(item)) }
        return out
    }
}
