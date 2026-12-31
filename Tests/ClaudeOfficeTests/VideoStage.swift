import AppKit
@testable import ClaudeOffice

/// Somewhere to draw 1 frame of the video, with 0,0 at the top left
final class Stage {
    // everything is placed as if its 1920 x 1080, then drawn at twice that so small text stays sharp
    static let detail = 2, width = 1920 * detail, height = 1080 * detail
    let ctx: CGContext
    private var sprites: [String: CGImage] = [:]

    init() {
        ctx = CGContext(
            data: nil, width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: Self.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(Self.height))
        ctx.scaleBy(x: CGFloat(Self.detail), y: -CGFloat(Self.detail))
    }

    // only good until the next draw
    var pixels: Data { Data(bytesNoCopy: ctx.data!, count: ctx.bytesPerRow * Self.height, deallocator: .none) }

    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ colour: UInt32, _ alpha: Double = 1) {
        ctx.setFillColor(CGColor.hex(colour).copy(alpha: alpha)!)
        ctx.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    func image(_ image: CGImage, _ rect: CGRect, alpha: Double = 1, smooth: Bool = true) {
        ctx.saveGState()
        ctx.interpolationQuality = smooth ? .high : .none
        ctx.setAlpha(alpha)
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    func sprite(_ sprite: Sprite, _ key: String, colour: UInt32 = 0, x: Double, y: Double, size: Double) {
        let key = "\(key) \(colour)"
        let picture = sprites[key] ?? sprite.image(body: colour)
        sprites[key] = picture
        image(picture, CGRect(x: x, y: y, width: size, height: size), smooth: false)
    }

    func clipped(to rects: [CGRect], _ draw: () -> Void) {
        ctx.saveGState()
        ctx.clip(to: rects)
        draw()
        ctx.restoreGState()
    }

    func rounded(_ rect: CGRect, radius: Double, _ draw: () -> Void) {
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        draw()
        ctx.restoreGState()
    }

    static func textWidth(_ text: String, scale: Double) -> Double {
        text.reduce(-1) { $0 + Double(PixelFont.glyph($1)[0].count) + 1 } * scale
    }

    func text(_ text: String, x: Double, y: Double, scale: Double, _ colour: UInt32, centred: Bool = false, alpha: Double = 1) {
        var x = centred ? (x - Self.textWidth(text, scale: scale) / 2).rounded() : x
        var squares: [CGRect] = []
        for letter in text {
            let rows = PixelFont.glyph(letter)
            for (row, line) in rows.enumerated() {
                for (column, dot) in line.enumerated() where dot == "#" {
                    squares.append(CGRect(x: x + Double(column) * scale, y: y + Double(row) * scale, width: scale, height: scale))
                }
            }
            x += Double(rows[0].count + 1) * scale
        }
        ctx.setFillColor(CGColor.hex(colour).copy(alpha: alpha)!)
        ctx.fill(squares)
    }
}

extension CGImage {
    /// How much room it takes up on the stage
    var stageSize: CGSize { CGSize(width: width / Stage.detail, height: height / Stage.detail) }
}

/// Only has the letters the video uses. 7 rows, plus 2 more for the ones that hang down
enum PixelFont {
    static func glyph(_ letter: Character) -> [String] {
        guard let rows = letters[letter] else { fatalError("no \(letter) in the pixel font") }
        return rows
    }

    private static let letters: [Character: [String]] = drawings.mapValues {
        $0.split(separator: " ").map(String.init)
    }

    private static let drawings: [Character: String] = [
        " ": "...",
        "a": "..... ..... .###. ....# .#### #...# .####",
        "b": "#.... #.... ####. #...# #...# #...# ####.",
        "c": ".... .... .### #... #... #... .###",
        "d": "....# ....# .#### #...# #...# #...# .####",
        "e": "..... ..... .###. #...# ##### #.... .####",
        "f": ".## #.. ### #.. #.. #.. #..",
        "g": "..... ..... .#### #...# #...# #...# .#### ....# .###.",
        "h": "#.... #.... ####. #...# #...# #...# #...#",
        "i": "# . # # # # #",
        "j": "..# ... ..# ..# ..# ..# ..# ..# ##.",
        "k": "#... #... #..# #.#. ##.. #.#. #..#",
        "l": "# # # # # # #",
        "m": "..... ..... ####. #.#.# #.#.# #.#.# #.#.#",
        "n": "..... ..... ####. #...# #...# #...# #...#",
        "o": "..... ..... .###. #...# #...# #...# .###.",
        "p": "..... ..... ####. #...# #...# #...# ####. #.... #....",
        "q": "..... ..... .#### #...# #...# #...# .#### ....# ....#",
        "r": ".... .... #.## ##.. #... #... #...",
        "s": "..... ..... .#### #.... .###. ....# ####.",
        "t": ".#. .#. ### .#. .#. .#. ..#",
        "u": "..... ..... #...# #...# #...# #...# .####",
        "v": "..... ..... #...# #...# #...# .#.#. ..#..",
        "w": "..... ..... #.#.# #.#.# #.#.# #.#.# .#.#.",
        "x": "..... ..... #...# .#.#. ..#.. .#.#. #...#",
        "y": "..... ..... #...# #...# #...# #...# .#### ....# .###.",
        "z": "..... ..... ##### ...#. ..#.. .#... #####",
        "C": ".#### #.... #.... #.... #.... #.... .####",
        "E": "##### #.... #.... ####. #.... #.... #####",
        "I": "### .#. .#. .#. .#. .#. ###",
        "M": "#...# ##.## #.#.# #.#.# #...# #...# #...#",
        "N": "#...# ##..# ##..# #.#.# #..## #..## #...#",
        "O": ".###. #...# #...# #...# #...# #...# .###.",
        "P": "####. #...# #...# ####. #.... #.... #....",
        "R": "####. #...# #...# ####. #.#.. #..#. #...#",
        "S": ".#### #.... #.... .###. ....# ....# ####.",
        "T": "##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..",
        "W": "#...# #...# #...# #.#.# #.#.# ##.## #...#",
        "Y": "#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..",
        "1": ".#. ##. .#. .#. .#. .#. ###",
        "2": ".###. #...# ....# ...#. ..#.. .#... #####",
        ".": ". . . . . . #",
        ",": ".. .. .. .. .. .. .# #.",
        "'": "# # . . . . .",
        "?": ".###. #...# ....# ...#. ..#.. ..... ..#..",
        "-": "... ... ... ... ### ... ...",
        ">": "#... .#.. ..#. ...# ..#. .#.. #...",
    ]
}
