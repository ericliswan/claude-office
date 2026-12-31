import SwiftUI

/// 16x16 pixel art, one character per pixel. `Sprite.palette` says what each one means
struct Sprite: Hashable {
    static let size = 16
    let rows: [String]

    // B and S are the avatars own colour, so theyre not in here
    static let palette: [Character: UInt32] = [
        "E": 0x2B2320, // eyes
        "L": 0x8F98A8, "l": 0x5F6878, "w": 0xDFF3FF, // laptop
        "P": 0x7A5A3C, "F": 0x4FB477, "f": 0x3A9160, // flag
        "!": 0xE5484D, "z": 0x8FA3C7,
        "K": 0x23282F, "k": 0x3C444F, "T": 0x6BE38B, // terminal
        "R": 0xA8433B, "p": 0xFBF6E9, "t": 0xB9AF9B, // book
        "U": 0x4C8FD6, "u": 0x3A74B5, "N": 0x5DB36A, // globe
        "D": 0x8A7F78, // thought dots
        "W": 0xF7F1E3, "C": 0x9FD3E8, "c": 0xFFFFFF, // window
        "G": 0x5B9E5A, "g": 0x437C46, "O": 0xB5673F, "o": 0x94512F, // plant
    ]

    static func frames(for mood: Mood, _ activity: Activity = .editing) -> [Sprite] {
        switch mood {
        case .working: frames(for: activity)
        case .needsYou: needsYou
        case .done: done
        case .asleep: asleep
        }
    }

    static func frames(for activity: Activity) -> [Sprite] {
        switch activity {
        case .thinking: thinking
        case .editing: editing
        case .running: running
        case .reading: reading
        case .browsing: browsing
        }
    }

    func image(body: UInt32 = 0, scale: Int = 4) -> CGImage {
        let side = Self.size * scale
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (y, row) in rows.enumerated() {
            for (x, pixel) in row.enumerated() {
                let colour: UInt32? = switch pixel {
                case "B": body
                case "S": Self.darker(body)
                default: Self.palette[pixel]
                }
                guard let colour else { continue }
                context.setFillColor(CGColor.hex(colour))
                // core graphics counts up from the bottom
                context.fill(CGRect(x: x * scale, y: (Self.size - 1 - y) * scale, width: scale, height: scale))
            }
        }
        return context.makeImage()!
    }

    private static func darker(_ colour: UInt32) -> UInt32 {
        [16, 8, 0].reduce(0) { $0 | ((colour >> $1 & 0xFF) * 4 / 5) << $1 }
    }
}

enum BodyColour {
    static let all: [UInt32] = [
        0xD97757, 0x6C9BD2, 0x8FB35C, 0xB583C9, 0xE0A93B, 0x4FAE9F, 0xDB7F9C, 0x8C8FD9,
    ]

    /// swift's own hash changes every launch, so add the bytes up ourselves (fnv-1a)
    static func forProject(_ path: String) -> UInt32 {
        let hash = path.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        return all[Int(hash % UInt64(all.count))]
    }
}

extension CGColor {
    static func hex(_ value: UInt32) -> CGColor {
        CGColor(
            srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

extension Sprite {
    static let editing = [
        Sprite(rows: [
            "................",
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BBBBBBBBBBBBBB.",
            ".BBLLLLLLLLLLBB.",
            "...LLLLLLLLLL...",
            "...LLLLwwLLLL...",
            "...LLLLwwLLLL...",
            "...LLLLLLLLLL...",
            "..llllllllllll..",
            "................",
        ]),
        Sprite(rows: [
            "................",
            "................",
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BBLLLLLLLLLLBB.",
            ".BBLLLLLLLLLLBB.",
            "...LLLLwwLLLL...",
            "...LLLLwwLLLL...",
            "...LLLLLLLLLL...",
            "..llllllllllll..",
            "................",
        ]),
    ]

    static let running = [
        Sprite(rows: [
            "................",
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BBBBBBBBBBBBBB.",
            ".BKKKKKKKKKKKKB.",
            ".BKTKKKKKKKKKKB.",
            "..KKTKTTTTKKKK..",
            "..KTKKKKKKKKKK..",
            "..KKKKKKKKKKKK..",
            "..kkkkkkkkkkkk..",
            "................",
        ]),
        Sprite(rows: [
            "................",
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BBBBBBBBBBBBBB.",
            ".BKKKKKKKKKKKKB.",
            ".BKTKTTTTKKKKKB.",
            "..KKKKKKKKKKKK..",
            "..KTKTTKTTTKKK..",
            "..KKKKKKKKKKKK..",
            "..kkkkkkkkkkkk..",
            "................",
        ]),
    ]

    static let reading = [
        Sprite(rows: [
            "................",
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BRppppRRppppRB.",
            ".BRpttppppttpRB.",
            "..RppppttppppR..",
            "..RpttppppttpR..",
            "..RppppttppppR..",
            "..RRRRRRRRRRRR..",
            "................",
        ]),
        Sprite(rows: [
            "................",
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BRppppRpppppRB.",
            ".BRpttppptttpRB.",
            "..RpppptpppppR..",
            "..RpttppptttpR..",
            "..RpppptpppppR..",
            "..RRRRRRRRRRRR..",
            "................",
        ]),
    ]

    static let browsing = [
        Sprite(rows: [
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            "...BBBBBBBBBB...",
            ".BBBBBUUUUBBBBB.",
            ".BBBUUNNUUUUBBB.",
            "...BUNNNUUNUB...",
            "....UUNNUNNN....",
            "....UUUNUUNU....",
            ".....uuuuuu.....",
            "......uuuu......",
            "................",
        ]),
        Sprite(rows: [
            "................",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            "...BBBBBBBBBB...",
            ".BBBBBUUUUBBBBB.",
            ".BBBUUUUNNUUBBB.",
            "...BNUUNNNUUB...",
            "....NNUUNNUN....",
            "....NUUUUNUU....",
            ".....uuuuuu.....",
            "......uuuu......",
            "................",
        ]),
    ]

    static let thinking = [
        Sprite(rows: [
            "........cccccc..",
            ".......cccccccc.",
            ".......cDcDcccc.",
            "........cccccc..",
            "..........cc....",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            "...BBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBB....",
            "...SSSSSSSSSS...",
            "...S.S....S.S...",
            "...S.S....S.S...",
            "................",
        ]),
        Sprite(rows: [
            "........cccccc..",
            ".......cccccccc.",
            ".......cDcDcDcc.",
            "........cccccc..",
            "..........cc....",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBEBBBBEB...",
            "...BBBEBBBBEB...",
            "...BBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBB....",
            "...SSSSSSSSSS...",
            "...S.S....S.S...",
            "...S.S....S.S...",
            "................",
        ]),
    ]

    static let needsYou = [
        Sprite(rows: [
            "!!..............",
            "!!..............",
            "!!...........BB.",
            ".............BB.",
            "!!...........BB.",
            "...BBBBBBBBBBBB.",
            "...BBBBBBBBBBBB.",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BBBBBBBBBBBB...",
            ".BBBBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...SSSSSSSSSS...",
            "...S.S....S.S...",
            "...S.S....S.S...",
            "................",
        ]),
        Sprite(rows: [
            "!!..............",
            "!!..............",
            "!!..............",
            "..............BB",
            "!!...........BBB",
            "...BBBBBBBBBBBB.",
            "...BBBBBBBBBBB..",
            "...BBEBBBBEBB...",
            "...BBEBBBBEBB...",
            ".BBBBBBBBBBBB...",
            ".BBBBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...SSSSSSSSSS...",
            "...S.S....S.S...",
            "...S.S....S.S...",
            "................",
        ]),
    ]

    static let done = [
        Sprite(rows: [
            ".........FFFFFP.",
            ".........FFFFFP.",
            ".........ffFFFP.",
            "..............P.",
            "...BBBBBBBBBB.P.",
            "...BBBBBBBBBB.P.",
            "...BBEBBBBEBB.P.",
            "...BEBEBBEBEBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBB.P.",
            "...BBBBBBBBBB...",
            "...SSSSSSSSSS...",
            "...S.S....S.S...",
            "...S.S....S.S...",
            "................",
            "................",
        ]),
        Sprite(rows: [
            "..........FFFFP.",
            ".........FFFFFP.",
            ".........FFFffP.",
            "...BBBBBBBBBB.P.",
            "...BBBBBBBBBB.P.",
            "...BBEBBBBEBB.P.",
            "...BEBEBBEBEBBB.",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBB.P.",
            "...BBBBBBBBBB...",
            "...SSSSSSSSSS...",
            "...S.S....S.S...",
            "................",
            "................",
            "................",
            "................",
        ]),
    ]

    static let asleep = [
        Sprite(rows: [
            "................",
            "...........zzzz.",
            ".............z..",
            "............z...",
            "...........zzzz.",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BEEBBBBEEB...",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            "...BBBBBBBBBB...",
            "...SSSSSSSSSS...",
            "................",
            "................",
        ]),
        Sprite(rows: [
            "............zzzz",
            "..............z.",
            ".............z..",
            "............zzzz",
            ".........zz.....",
            ".........zz.....",
            "................",
            "...BBBBBBBBBB...",
            "...BBBBBBBBBB...",
            "...BEEBBBBEEB...",
            ".BBBBBBBBBBBBBB.",
            ".BBBBBBBBBBBBBB.",
            "...BBBBBBBBBB...",
            "...SSSSSSSSSS...",
            "................",
            "................",
        ]),
    ]

    static let window = Sprite(rows: [
        "................",
        ".WWWWWWWWWWWWWW.",
        ".WCCCCCWCCCCCCW.",
        ".WCCCCCWCCccCCW.",
        ".WCccCCWCccccCW.",
        ".WccccCWCCCCCCW.",
        ".WCCCCCWCCCCCCW.",
        ".WWWWWWWWWWWWWW.",
        ".WCCCCCWCCCCCCW.",
        ".WCCCCCWCCCCCCW.",
        ".WCCCCCWCCCCCCW.",
        ".WWWWWWWWWWWWWW.",
        "WWWWWWWWWWWWWWWW",
        "................",
        "................",
        "................",
    ])

    static let plant = Sprite(rows: [
        "................",
        "................",
        ".......G........",
        "...G..GG..G.....",
        "...GG.Gg.GG.....",
        "....GGGgGG......",
        "..GG.GggG.GG....",
        "...GGGgGGGG.....",
        ".....GgGg.......",
        "......gg........",
        "....OOOOOO......",
        "....OOOOOO......",
        ".....OOOO.......",
        ".....OOOO.......",
        ".....oooo.......",
        "................",
    ])
}
