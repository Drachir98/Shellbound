import SwiftUI

@main
struct ShellboundApp: App {
    @StateObject private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showHostManager = false
    @State private var showTmuxPicker = false
    @State private var showSettings = false

    var body: some Scene {
        WindowGroup {
            WorkspaceView(
                container: container,
                workspace: container.workspace,
                hostProfileStore: container.hostProfileStore,
                settingsStore: container.settingsStore,
                showHostManager: $showHostManager,
                showTmuxPicker: $showTmuxPicker,
                showSettings: $showSettings
            )
            .preferredColorScheme(.dark)
            .onChange(of: scenePhase) { _, newPhase in
                container.workspace.handleScenePhaseChange(newPhase)
            }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New SSH Tab…") {
                    showHostManager = true
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("Close Tab (Keep Remote tmux)") {
                    container.workspace.closeActiveTab()
                }
                .keyboardShortcut("w", modifiers: .command)
                .disabled(container.workspace.activeTab == nil)
            }

            CommandMenu("Session") {
                Button("Switch / Create tmux Session…") {
                    if container.workspace.activeTab != nil {
                        showTmuxPicker = true
                    }
                }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(container.workspace.activeTab == nil)

                Button("Reconnect & Reattach") {
                    container.workspace.activeTab?.reconnect()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(container.workspace.activeTab == nil)

                Divider()

                Button("Previous Tab") {
                    container.workspace.selectPreviousTab()
                }
                .keyboardShortcut("[", modifiers: [.command, .shift])
                .disabled(container.workspace.tabs.count < 2)

                Button("Next Tab") {
                    container.workspace.selectNextTab()
                }
                .keyboardShortcut("]", modifiers: [.command, .shift])
                .disabled(container.workspace.tabs.count < 2)

                Divider()

                ForEach(1...9, id: \.self) { index in
                    Button("Tab \(index)") {
                        container.workspace.selectTab(atOneBasedIndex: index)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index)")), modifiers: .command)
                }
            }

            CommandGroup(after: .textFormatting) {
                Button("Increase Font Size") {
                    container.settingsStore.increaseFontSize()
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Decrease Font Size") {
                    container.settingsStore.decreaseFontSize()
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Reset Font Size") {
                    container.settingsStore.resetFontSize()
                }
                .keyboardShortcut("0", modifiers: .command)
            }

            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    showSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
