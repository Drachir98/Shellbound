import Foundation
import SwiftUI
import UIKit
import NIOTransportServices

/// Manages multiple open SSH/tmux terminal tabs and honest iPadOS foreground/background lifecycle.
/// iPadOS does NOT permit indefinite background execution for SSH sockets; Shellbound requests only a
/// brief OS background grace period (~25-30s) when backgrounded and automatically reattaches to
/// live remote `tmux` sessions when returning to the foreground.
@MainActor
final class WorkspaceManager: ObservableObject {
    @Published private(set) var tabs: [TerminalTabSession] = []
    @Published var activeTabID: UUID?

    private let eventLoopGroup: NIOTSEventLoopGroup
    private let keychain: KeychainStore
    private let knownHostsStore: KnownHostsStore
    private let hostProfileStore: HostProfileStore
    private let settingsStore: SettingsStore

    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    init(
        eventLoopGroup: NIOTSEventLoopGroup,
        keychain: KeychainStore,
        knownHostsStore: KnownHostsStore,
        hostProfileStore: HostProfileStore,
        settingsStore: SettingsStore
    ) {
        self.eventLoopGroup = eventLoopGroup
        self.keychain = keychain
        self.knownHostsStore = knownHostsStore
        self.hostProfileStore = hostProfileStore
        self.settingsStore = settingsStore
    }

    var activeTab: TerminalTabSession? {
        guard let activeTabID else { return tabs.first }
        return tabs.first(where: { $0.id == activeTabID }) ?? tabs.first
    }

    @discardableResult
    func openTab(for profile: HostProfile, tmuxSessionOverride: String? = nil, autoConnect: Bool = true) -> TerminalTabSession {
        let session = TerminalTabSession(
            profile: profile,
            tmuxSessionOverride: tmuxSessionOverride,
            eventLoopGroup: eventLoopGroup,
            keychain: keychain,
            knownHostsStore: knownHostsStore,
            hostProfileStore: hostProfileStore,
            settingsStore: settingsStore
        )
        tabs.append(session)
        activeTabID = session.id
        if autoConnect {
            session.connect(isReconnect: false)
        }
        return session
    }

    func duplicateActiveTab(withTmuxSession customSession: String? = nil) {
        guard let current = activeTab else { return }
        let nextName = customSession ?? "\(current.activeTmuxSession)-\(tabs.count + 1)"
        openTab(for: current.profile, tmuxSessionOverride: nextName, autoConnect: true)
    }

    /// Closes a local tab cleanly. NEVER kills remote `tmux` sessions.
    func closeTab(id: UUID) {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs[index]
        tab.disconnectPreservingTmux(userInitiated: true)
        tabs.remove(at: index)

        if activeTabID == id {
            if tabs.isEmpty {
                activeTabID = nil
            } else {
                let nextIndex = min(index, tabs.count - 1)
                activeTabID = tabs[nextIndex].id
            }
        }
    }

    func closeActiveTab() {
        guard let id = activeTab?.id else { return }
        closeTab(id: id)
    }

    func selectTab(id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activeTabID = id
    }

    func selectTab(atOneBasedIndex index: Int) {
        let zeroBased = index - 1
        guard tabs.indices.contains(zeroBased) else { return }
        activeTabID = tabs[zeroBased].id
    }

    func selectNextTab() {
        guard tabs.count > 1, let current = activeTabID,
              let index = tabs.firstIndex(where: { $0.id == current }) else { return }
        activeTabID = tabs[(index + 1) % tabs.count].id
    }

    func selectPreviousTab() {
        guard tabs.count > 1, let current = activeTabID,
              let index = tabs.firstIndex(where: { $0.id == current }) else { return }
        activeTabID = tabs[(index - 1 + tabs.count) % tabs.count].id
    }

    func applySettingsToAllTabs(_ settings: TerminalSettings) {
        for tab in tabs {
            tab.applySettings(settings)
        }
    }

    // MARK: - Honest iPadOS Background/Foreground Lifecycle

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            beginBriefBackgroundGracePeriodIfNeeded()
        case .active:
            endBackgroundGracePeriod()
            if settingsStore.settings.autoReconnectOnForeground {
                for tab in tabs {
                    tab.reconnectIfTransportDropped()
                }
            }
            activeTab?.focusTerminal()
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    private func beginBriefBackgroundGracePeriodIfNeeded() {
        guard settingsStore.settings.requestBriefBackgroundGracePeriod else { return }
        guard tabs.contains(where: { $0.connectionState.isLive }) else { return }
        guard backgroundTaskID == .invalid else { return }

        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "ShellboundGracePeriod") { [weak self] in
            // iPadOS is about to suspend the app. Do NOT kill remote tmux sessions; simply end the background task.
            Task { @MainActor [weak self] in
                self?.endBackgroundGracePeriod()
            }
        }
    }

    private func endBackgroundGracePeriod() {
        guard backgroundTaskID != .invalid else { return }
        let idToEnd = backgroundTaskID
        backgroundTaskID = .invalid
        UIApplication.shared.endBackgroundTask(idToEnd)
    }
}
