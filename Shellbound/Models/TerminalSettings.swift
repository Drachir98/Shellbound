import Foundation
import UIKit

enum CursorAppearance: String, Codable, CaseIterable, Identifiable {
    case block
    case bar
    case underline

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .block: return "Block"
        case .bar: return "Bar"
        case .underline: return "Underline"
        }
    }

    /// Standard DECSCUSR escape sequence for xterm/VT520 cursor style.
    func decscusrSequence(blink: Bool) -> String {
        switch (self, blink) {
        case (.block, true): return "\u{1B}[1 q"
        case (.block, false): return "\u{1B}[2 q"
        case (.underline, true): return "\u{1B}[3 q"
        case (.underline, false): return "\u{1B}[4 q"
        case (.bar, true): return "\u{1B}[5 q"
        case (.bar, false): return "\u{1B}[6 q"
        }
    }
}

enum TriggerModifier: String, Codable, CaseIterable, Hashable, Identifiable {
    case control
    case option
    case command
    case shift

    var id: String { rawValue }

    var displaySymbol: String {
        switch self {
        case .control: return "Ctrl"
        case .option: return "Opt"
        case .command: return "Cmd"
        case .shift: return "Shift"
        }
    }
}

enum HardwareTriggerKey: String, Codable, CaseIterable, Identifiable {
    case escape
    case tab
    case capsLock
    case graveAccent
    case leftBracket
    case rightBracket
    case backslash
    case enter
    case backspace
    case space
    case keyA, keyB, keyC, keyD, keyE, keyF, keyG, keyH, keyI, keyJ, keyK, keyL, keyM
    case keyN, keyO, keyP, keyQ, keyR, keyS, keyT, keyU, keyV, keyW, keyX, keyY, keyZ

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .escape: return "Escape"
        case .tab: return "Tab"
        case .capsLock: return "Caps Lock"
        case .graveAccent: return "` (~)"
        case .leftBracket: return "["
        case .rightBracket: return "]"
        case .backslash: return "\\"
        case .enter: return "Return"
        case .backspace: return "Backspace"
        case .space: return "Space"
        default:
            return String(rawValue.dropFirst(3))
        }
    }

    var uiKeyboardHIDUsage: UIKeyboardHIDUsage {
        switch self {
        case .escape: return .keyboardEscape
        case .tab: return .keyboardTab
        case .capsLock: return .keyboardCapsLock
        case .graveAccent: return .keyboardGraveAccentAndTilde
        case .leftBracket: return .keyboardOpenBracket
        case .rightBracket: return .keyboardCloseBracket
        case .backslash: return .keyboardBackslash
        case .enter: return .keyboardReturnOrEnter
        case .backspace: return .keyboardDeleteOrBackspace
        case .space: return .keyboardSpacebar
        case .keyA: return .keyboardA
        case .keyB: return .keyboardB
        case .keyC: return .keyboardC
        case .keyD: return .keyboardD
        case .keyE: return .keyboardE
        case .keyF: return .keyboardF
        case .keyG: return .keyboardG
        case .keyH: return .keyboardH
        case .keyI: return .keyboardI
        case .keyJ: return .keyboardJ
        case .keyK: return .keyboardK
        case .keyL: return .keyboardL
        case .keyM: return .keyboardM
        case .keyN: return .keyboardN
        case .keyO: return .keyboardO
        case .keyP: return .keyboardP
        case .keyQ: return .keyboardQ
        case .keyR: return .keyboardR
        case .keyS: return .keyboardS
        case .keyT: return .keyboardT
        case .keyU: return .keyboardU
        case .keyV: return .keyboardV
        case .keyW: return .keyboardW
        case .keyX: return .keyboardX
        case .keyY: return .keyboardY
        case .keyZ: return .keyboardZ
        }
    }
}

enum TerminalKeyAction: String, Codable, CaseIterable, Identifiable {
    case sendEscape
    case sendTmuxPrefixCtrlB
    case sendTmuxPrefixCtrlA
    case sendCtrlC
    case sendCtrlD
    case sendCtrlZ
    case sendCtrlL
    case sendTab
    case sendBackspaceDEL
    case sendBackspaceBS
    case sendCustomHexOrText

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sendEscape: return "Escape (0x1B)"
        case .sendTmuxPrefixCtrlB: return "tmux Prefix (Ctrl+B / 0x02)"
        case .sendTmuxPrefixCtrlA: return "Alternate Prefix (Ctrl+A / 0x01)"
        case .sendCtrlC: return "Interrupt (Ctrl+C / 0x03)"
        case .sendCtrlD: return "EOF (Ctrl+D / 0x04)"
        case .sendCtrlZ: return "Suspend (Ctrl+Z / 0x1A)"
        case .sendCtrlL: return "Clear Screen (Ctrl+L / 0x0C)"
        case .sendTab: return "Tab (0x09)"
        case .sendBackspaceDEL: return "DEL (0x7F)"
        case .sendBackspaceBS: return "BS (0x08)"
        case .sendCustomHexOrText: return "Custom Sequence"
        }
    }

    func resolveBytes(customPayload: String) -> [UInt8] {
        switch self {
        case .sendEscape: return [0x1B]
        case .sendTmuxPrefixCtrlB: return [0x02]
        case .sendTmuxPrefixCtrlA: return [0x01]
        case .sendCtrlC: return [0x03]
        case .sendCtrlD: return [0x04]
        case .sendCtrlZ: return [0x1A]
        case .sendCtrlL: return [0x0C]
        case .sendTab: return [0x09]
        case .sendBackspaceDEL: return [0x7F]
        case .sendBackspaceBS: return [0x08]
        case .sendCustomHexOrText:
            return Self.parseEscapedSequence(customPayload)
        }
    }

    /// Supports literal text plus escape tokens like `\e` (ESC), `\r`, `\n`, `\t`, and `\xNN`.
    static func parseEscapedSequence(_ input: String) -> [UInt8] {
        var result: [UInt8] = []
        let chars = Array(input)
        var i = 0
        while i < chars.count {
            if chars[i] == "\\", i + 1 < chars.count {
                let next = chars[i + 1]
                switch next {
                case "e":
                    result.append(0x1B)
                    i += 2
                case "r":
                    result.append(0x0D)
                    i += 2
                case "n":
                    result.append(0x0A)
                    i += 2
                case "t":
                    result.append(0x09)
                    i += 2
                case "\\":
                    result.append(0x5C)
                    i += 2
                case "x" where i + 3 < chars.count:
                    let hexStr = String(chars[(i + 2)...(i + 3)])
                    if let byte = UInt8(hexStr, radix: 16) {
                        result.append(byte)
                        i += 4
                    } else {
                        result.append(contentsOf: String(chars[i]).utf8)
                        i += 1
                    }
                default:
                    result.append(contentsOf: String(chars[i]).utf8)
                    i += 1
                }
            } else {
                result.append(contentsOf: String(chars[i]).utf8)
                i += 1
            }
        }
        return result
    }
}

struct CustomKeybinding: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var label: String
    var modifiers: [TriggerModifier]
    var triggerKey: HardwareTriggerKey
    var action: TerminalKeyAction
    var customPayload: String
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        label: String,
        modifiers: [TriggerModifier],
        triggerKey: HardwareTriggerKey,
        action: TerminalKeyAction,
        customPayload: String = "",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.label = label
        self.modifiers = modifiers
        self.triggerKey = triggerKey
        self.action = action
        self.customPayload = customPayload
        self.isEnabled = isEnabled
    }

    var shortcutDisplay: String {
        let modPart = modifiers.map(\.displaySymbol).joined(separator: "+")
        if modPart.isEmpty {
            return triggerKey.displayName
        }
        return "\(modPart)+\(triggerKey.displayName)"
    }

    func matches(key: UIKey) -> Bool {
        guard isEnabled else { return false }
        guard key.keyCode == triggerKey.uiKeyboardHIDUsage else { return false }

        let relevantFlags: UIKeyModifierFlags = [.control, .alternate, .command, .shift]
        let actual = key.modifierFlags.intersection(relevantFlags)

        var expected: UIKeyModifierFlags = []
        for mod in modifiers {
            switch mod {
            case .control: expected.insert(.control)
            case .option: expected.insert(.alternate)
            case .command: expected.insert(.command)
            case .shift: expected.insert(.shift)
            }
        }
        return actual == expected
    }
}

struct TerminalSettings: Codable, Equatable {
    var themeID: String = TerminalTheme.kaliDark.id
    var fontSize: Double = 14.0
    var cursorAppearance: CursorAppearance = .block
    var cursorBlink: Bool = true

    // Hardware keyboard configuration (attached keyboard assumed)
    var optionAsMetaKey: Bool = true
    var hideTouchAccessoryBar: Bool = true
    var backspaceSendsDEL: Bool = true
    var customKeybindings: [CustomKeybinding] = [
        CustomKeybinding(
            label: "Caps Lock as Escape (vim/tmux)",
            modifiers: [],
            triggerKey: .capsLock,
            action: .sendEscape,
            isEnabled: false
        ),
        CustomKeybinding(
            label: "Cmd+[ as Escape",
            modifiers: [.command],
            triggerKey: .leftBracket,
            action: .sendEscape,
            isEnabled: true
        ),
        CustomKeybinding(
            label: "Ctrl+Space as tmux Prefix",
            modifiers: [.control],
            triggerKey: .space,
            action: .sendTmuxPrefixCtrlB,
            isEnabled: false
        )
    ]

    // Connection & honest iPadOS lifecycle preferences
    var keepaliveIntervalSeconds: Int = 20
    var autoReconnectOnForeground: Bool = true
    var requestBriefBackgroundGracePeriod: Bool = true

    var resolvedTheme: TerminalTheme {
        TerminalTheme.theme(forID: themeID)
    }
}
