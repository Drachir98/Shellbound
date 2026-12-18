import Foundation
import UIKit
import SwiftTerm

struct RGBColor: Codable, Equatable, Hashable {
    let r: UInt8
    let g: UInt8
    let b: UInt8

    init(hex: UInt32) {
        self.r = UInt8((hex >> 16) & 0xFF)
        self.g = UInt8((hex >> 8) & 0xFF)
        self.b = UInt8(hex & 0xFF)
    }

    var uiColor: UIColor {
        UIColor(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
    }

    var swiftTermColor: SwiftTerm.Color {
        SwiftTerm.Color(
            red: UInt16(r) * 257,
            green: UInt16(g) * 257,
            blue: UInt16(b) * 257
        )
    }
}

struct TerminalTheme: Identifiable, Equatable, Hashable {
    let id: String
    let name: String
    let background: RGBColor
    let foreground: RGBColor
    let cursor: RGBColor
    let cursorText: RGBColor
    let selection: RGBColor
    /// Exactly 16 ANSI colors: 0...7 normal, 8...15 bright.
    let ansiPalette: [RGBColor]

    static let kaliDark = TerminalTheme(
        id: "kali-dark",
        name: "Kali Dark",
        background: RGBColor(hex: 0x0D1017),
        foreground: RGBColor(hex: 0xE6EDF3),
        cursor: RGBColor(hex: 0x38E399),
        cursorText: RGBColor(hex: 0x0D1017),
        selection: RGBColor(hex: 0x264F78),
        ansiPalette: [
            RGBColor(hex: 0x1B222D), // Black
            RGBColor(hex: 0xF85149), // Red
            RGBColor(hex: 0x38E399), // Green
            RGBColor(hex: 0xE3B341), // Yellow
            RGBColor(hex: 0x367BF0), // Blue (Kali blue)
            RGBColor(hex: 0xBC8CFF), // Magenta
            RGBColor(hex: 0x39C5CF), // Cyan
            RGBColor(hex: 0xC9D1D9), // White
            RGBColor(hex: 0x6E7681), // Bright Black
            RGBColor(hex: 0xFF7B72), // Bright Red
            RGBColor(hex: 0x56F2AF), // Bright Green
            RGBColor(hex: 0xF2CC60), // Bright Yellow
            RGBColor(hex: 0x58A6FF), // Bright Blue
            RGBColor(hex: 0xD2A8FF), // Bright Magenta
            RGBColor(hex: 0x56D4DD), // Bright Cyan
            RGBColor(hex: 0xFFFFFF)  // Bright White
        ]
    )

    static let tokyoNight = TerminalTheme(
        id: "tokyo-night",
        name: "Tokyo Night",
        background: RGBColor(hex: 0x1A1B26),
        foreground: RGBColor(hex: 0xC0CAF5),
        cursor: RGBColor(hex: 0x7AA2F7),
        cursorText: RGBColor(hex: 0x1A1B26),
        selection: RGBColor(hex: 0x33467C),
        ansiPalette: [
            RGBColor(hex: 0x15161E),
            RGBColor(hex: 0xF7768E),
            RGBColor(hex: 0x9ECE6A),
            RGBColor(hex: 0xE0AF68),
            RGBColor(hex: 0x7AA2F7),
            RGBColor(hex: 0xBB9AF7),
            RGBColor(hex: 0x7DCFFF),
            RGBColor(hex: 0xA9B1D6),
            RGBColor(hex: 0x414868),
            RGBColor(hex: 0xF7768E),
            RGBColor(hex: 0x9ECE6A),
            RGBColor(hex: 0xE0AF68),
            RGBColor(hex: 0x7AA2F7),
            RGBColor(hex: 0xBB9AF7),
            RGBColor(hex: 0x7DCFFF),
            RGBColor(hex: 0xC0CAF5)
        ]
    )

    static let gruvboxDark = TerminalTheme(
        id: "gruvbox-dark",
        name: "Gruvbox Dark",
        background: RGBColor(hex: 0x1D2021),
        foreground: RGBColor(hex: 0xEBDBB2),
        cursor: RGBColor(hex: 0xFE8019),
        cursorText: RGBColor(hex: 0x1D2021),
        selection: RGBColor(hex: 0x504945),
        ansiPalette: [
            RGBColor(hex: 0x282828),
            RGBColor(hex: 0xCC241D),
            RGBColor(hex: 0x98971A),
            RGBColor(hex: 0xD79921),
            RGBColor(hex: 0x458588),
            RGBColor(hex: 0xB16286),
            RGBColor(hex: 0x689D6A),
            RGBColor(hex: 0xA89984),
            RGBColor(hex: 0x928374),
            RGBColor(hex: 0xFB4934),
            RGBColor(hex: 0xB8BB26),
            RGBColor(hex: 0xFABD2F),
            RGBColor(hex: 0x83A598),
            RGBColor(hex: 0xD3869B),
            RGBColor(hex: 0x8EC07C),
            RGBColor(hex: 0xEBDBB2)
        ]
    )

    static let dracula = TerminalTheme(
        id: "dracula",
        name: "Dracula",
        background: RGBColor(hex: 0x14151E),
        foreground: RGBColor(hex: 0xF8F8F2),
        cursor: RGBColor(hex: 0x50FA7B),
        cursorText: RGBColor(hex: 0x14151E),
        selection: RGBColor(hex: 0x44475A),
        ansiPalette: [
            RGBColor(hex: 0x21222C),
            RGBColor(hex: 0xFF5555),
            RGBColor(hex: 0x50FA7B),
            RGBColor(hex: 0xF1FA8C),
            RGBColor(hex: 0xBD93F9),
            RGBColor(hex: 0xFF79C6),
            RGBColor(hex: 0x8BE9FD),
            RGBColor(hex: 0xF8F8F2),
            RGBColor(hex: 0x6272A4),
            RGBColor(hex: 0xFF6E6E),
            RGBColor(hex: 0x69FF94),
            RGBColor(hex: 0xFFFFA5),
            RGBColor(hex: 0xD6ACFF),
            RGBColor(hex: 0xFF92DF),
            RGBColor(hex: 0xA4FFFF),
            RGBColor(hex: 0xFFFFFF)
        ]
    )

    static let pureBlack = TerminalTheme(
        id: "pure-black",
        name: "OLED Black",
        background: RGBColor(hex: 0x000000),
        foreground: RGBColor(hex: 0xE5E7EB),
        cursor: RGBColor(hex: 0x00FF87),
        cursorText: RGBColor(hex: 0x000000),
        selection: RGBColor(hex: 0x1F3A5F),
        ansiPalette: [
            RGBColor(hex: 0x18181B),
            RGBColor(hex: 0xEF4444),
            RGBColor(hex: 0x22C55E),
            RGBColor(hex: 0xEAB308),
            RGBColor(hex: 0x3B82F6),
            RGBColor(hex: 0xA855F7),
            RGBColor(hex: 0x06B6D4),
            RGBColor(hex: 0xD4D4D8),
            RGBColor(hex: 0x52525B),
            RGBColor(hex: 0xF87171),
            RGBColor(hex: 0x4ADE80),
            RGBColor(hex: 0xFACC15),
            RGBColor(hex: 0x60A5FA),
            RGBColor(hex: 0xC084FC),
            RGBColor(hex: 0x22D3EE),
            RGBColor(hex: 0xFFFFFF)
        ]
    )

    static let allThemes: [TerminalTheme] = [
        .kaliDark,
        .tokyoNight,
        .gruvboxDark,
        .dracula,
        .pureBlack
    ]

    static func theme(forID id: String) -> TerminalTheme {
        allThemes.first(where: { $0.id == id }) ?? .kaliDark
    }
}
