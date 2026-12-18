import Foundation
import NIOTransportServices

@MainActor
final class AppContainer: ObservableObject {
    let eventLoopGroup: NIOTSEventLoopGroup
    let keychain: KeychainStore
    let knownHostsStore: KnownHostsStore
    let hostProfileStore: HostProfileStore
    let settingsStore: SettingsStore
    let workspace: WorkspaceManager

    init() {
        let group = NIOTSEventLoopGroup()
        let keychain = KeychainStore()
        let knownHosts = KnownHostsStore()
        let hostProfiles = HostProfileStore()
        let settings = SettingsStore()

        self.eventLoopGroup = group
        self.keychain = keychain
        self.knownHostsStore = knownHosts
        self.hostProfileStore = hostProfiles
        self.settingsStore = settings
        self.workspace = WorkspaceManager(
            eventLoopGroup: group,
            keychain: keychain,
            knownHostsStore: knownHosts,
            hostProfileStore: hostProfiles,
            settingsStore: settings
        )
    }

    deinit {
        eventLoopGroup.shutdownGracefully { _ in }
    }
}
