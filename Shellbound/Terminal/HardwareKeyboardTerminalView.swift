import UIKit
import SwiftTerm

/// `SwiftTerm.TerminalView` subclass tailored for attached iPad hardware keyboards.
/// Intercepts user-configured key rebindings (e.g., Caps Lock -> Esc, Cmd+[ -> Esc,
/// custom tmux prefix bindings, Backspace DEL/BS) while preserving full native hardware typing.
final class HardwareKeyboardTerminalView: TerminalView {
    var activeSettings: TerminalSettings = TerminalSettings()
    var onInterceptedBytes: (([UInt8]) -> Void)?

    private var appliedThemeID: String?
    private var appliedFontSize: Double?
    private var appliedCursorKey: String?
    private var hideAccessoryBar: Bool = true
    private var defaultAccessoryView: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureDefaults()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureDefaults()
    }

    private func configureDefaults() {
        defaultAccessoryView = inputAccessoryView
        inputAccessoryView = nil
        isOpaque = true
        autocorrectionType = .no
        autocapitalizationType = .none
        spellCheckingType = .no
        smartQuotesType = .no
        smartDashesType = .no
        smartInsertDeleteType = .no
        keyboardAppearance = .dark
        optionAsMetaKey = true
    }

    func apply(settings: TerminalSettings) {
        activeSettings = settings
        optionAsMetaKey = settings.optionAsMetaKey

        if hideAccessoryBar != settings.hideTouchAccessoryBar {
            hideAccessoryBar = settings.hideTouchAccessoryBar
            inputAccessoryView = hideAccessoryBar ? nil : defaultAccessoryView
            if isFirstResponder {
                reloadInputViews()
            }
        }

        if appliedFontSize != settings.fontSize {
            appliedFontSize = settings.fontSize
            font = UIFont.monospacedSystemFont(ofSize: CGFloat(settings.fontSize), weight: .regular)
        }

        if appliedThemeID != settings.themeID {
            appliedThemeID = settings.themeID
            applyTheme(settings.resolvedTheme)
        }

        let cursorKey = "\(settings.cursorAppearance.rawValue)-\(settings.cursorBlink)"
        if appliedCursorKey != cursorKey {
            appliedCursorKey = cursorKey
            let sequence = settings.cursorAppearance.decscusrSequence(blink: settings.cursorBlink)
            let bytes = Array(sequence.utf8)
            feed(byteArray: bytes[...])
        }
    }

    private func applyTheme(_ theme: TerminalTheme) {
        nativeBackgroundColor = theme.background.uiColor
        nativeForegroundColor = theme.foreground.uiColor
        backgroundColor = theme.background.uiColor
        caretColor = theme.cursor.uiColor
        caretTextColor = theme.cursorText.uiColor
        selectedTextBackgroundColor = theme.selection.uiColor.withAlphaComponent(0.55)

        if theme.ansiPalette.count == 16 {
            installColors(theme.ansiPalette.map(\.swiftTermColor))
        }
    }

    // MARK: - Hardware Keyboard Interception

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var remaining = Set<UIPress>()

        for press in presses {
            guard let key = press.key else {
                remaining.insert(press)
                continue
            }

            if let matchedBinding = activeSettings.customKeybindings.first(where: { $0.matches(key: key) }) {
                let bytes = matchedBinding.action.resolveBytes(customPayload: matchedBinding.customPayload)
                if !bytes.isEmpty {
                    onInterceptedBytes?(bytes)
                }
                continue
            }

            // Optional BS (0x08) override when the user disables DEL (0x7F) for Backspace
            if !activeSettings.backspaceSendsDEL,
               key.keyCode == .keyboardDeleteOrBackspace,
               key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty {
                onInterceptedBytes?([0x08])
                continue
            }

            remaining.insert(press)
        }

        if !remaining.isEmpty {
            super.pressesBegan(remaining, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var remaining = Set<UIPress>()
        for press in presses {
            if let key = press.key,
               activeSettings.customKeybindings.contains(where: { $0.matches(key: key) }) {
                continue
            }
            if !activeSettings.backspaceSendsDEL,
               let key = press.key,
               key.keyCode == .keyboardDeleteOrBackspace,
               key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty {
                continue
            }
            remaining.insert(press)
        }
        if !remaining.isEmpty {
            super.pressesEnded(remaining, with: event)
        }
    }
}
