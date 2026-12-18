import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: TerminalSettings {
        didSet {
            save()
        }
    }

    private let userDefaults: UserDefaults
    private let storageKey = "com.shellbound.ipad.terminalSettings.v1"

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let data = userDefaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(TerminalSettings.self, from: data) {
            self.settings = decoded
        } else {
            self.settings = TerminalSettings()
        }
    }

    func increaseFontSize() {
        settings.fontSize = min(28.0, settings.fontSize + 1.0)
    }

    func decreaseFontSize() {
        settings.fontSize = max(9.0, settings.fontSize - 1.0)
    }

    func resetFontSize() {
        settings.fontSize = 14.0
    }

    func resetKeybindingsToDefault() {
        settings.customKeybindings = TerminalSettings().customKeybindings
        settings.optionAsMetaKey = true
        settings.backspaceSendsDEL = true
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            userDefaults.set(data, forKey: storageKey)
        }
    }
}
