import Foundation
import UIKit
import NIOSSH
import NIOTransportServices
import SwiftTerm

enum TabConnectionState: Equatable {
    case idle
    case connecting
    case awaitingHostKey
    case connected
    case detached(exitCode: Int?)
    case reconnecting
    case disconnected(reason: String?)

    var isLive: Bool {
        if case .connected = self { return true }
        return false
    }

    var shortStatus: String {
        switch self {
        case .idle: return "Idle"
        case .connecting: return "Connecting…"
        case .awaitingHostKey: return "Verify Host Key"
        case .connected: return "Connected"
        case .detached: return "Detached"
        case .reconnecting: return "Reconnecting…"
        case .disconnected: return "Disconnected"
        }
    }
}

@MainActor
final class TerminalTabSession: ObservableObject, Identifiable {
    let id: UUID
    @Published var profile: HostProfile
    @Published var activeTmuxSession: String
    @Published private(set) var connectionState: TabConnectionState = .idle
    @Published private(set) var terminalTitle: String = ""
    @Published private(set) var currentDirectory: String?
    @Published private(set) var pendingHostKeyChallenge: HostKeyChallenge?
    @Published private(set) var lastConnectedAt: Date?

    let terminalView: HardwareKeyboardTerminalView

    private let engine: SSHConnectionEngine
    private let keychain: KeychainStore
    private let knownHostsStore: KnownHostsStore
    private let hostProfileStore: HostProfileStore
    private let settingsStore: SettingsStore

    private var delegateProxy: TerminalViewDelegateProxy?
    private var hostKeyContinuation: CheckedContinuation<HostKeyDecision, Never>?
    private var connectTask: Task<Void, Never>?
    private var currentCols: Int = 100
    private var currentRows: Int = 32
    private var hasBeenExplicitlyDisconnected = false

    init(
        id: UUID = UUID(),
        profile: HostProfile,
        tmuxSessionOverride: String? = nil,
        eventLoopGroup: NIOTSEventLoopGroup,
        keychain: KeychainStore,
        knownHostsStore: KnownHostsStore,
        hostProfileStore: HostProfileStore,
        settingsStore: SettingsStore
    ) {
        self.id = id
        self.profile = profile
        self.activeTmuxSession = TmuxCommandBuilder.sanitizeSessionName(
            tmuxSessionOverride ?? profile.effectiveTmuxSessionName
        )
        self.engine = SSHConnectionEngine(eventLoopGroup: eventLoopGroup)
        self.keychain = keychain
        self.knownHostsStore = knownHostsStore
        self.hostProfileStore = hostProfileStore
        self.settingsStore = settingsStore
        self.terminalView = HardwareKeyboardTerminalView(frame: .zero)

        let proxy = TerminalViewDelegateProxy(session: self)
        self.delegateProxy = proxy
        self.terminalView.terminalDelegate = proxy
        self.terminalView.onInterceptedBytes = { [weak self] bytes in
            self?.sendUserBytes(bytes)
        }
        self.terminalView.apply(settings: settingsStore.settings)
    }

    var tabDisplayTitle: String {
        if profile.useTmux {
            return "\(profile.name) · \(activeTmuxSession)"
        }
        return profile.name
    }

    var isTransportAlive: Bool {
        engine.isTransportActive
    }

    func applySettings(_ settings: TerminalSettings) {
        terminalView.apply(settings: settings)
    }

    func focusTerminal() {
        if terminalView.window != nil, !terminalView.isFirstResponder {
            _ = terminalView.becomeFirstResponder()
        }
    }

    // MARK: - Connection Lifecycle

    func connect(isReconnect: Bool = false) {
        connectTask?.cancel()
        hasBeenExplicitlyDisconnected = false
        connectionState = isReconnect ? .reconnecting : .connecting

        connectTask = Task { [weak self] in
            guard let self else { return }
            await self.performConnect(isReconnect: isReconnect)
        }
    }

    func reconnect() {
        connect(isReconnect: true)
    }

    /// Reconnects automatically if iPadOS suspended the TCP socket while the app was in the background.
    func reconnectIfTransportDropped() {
        guard !hasBeenExplicitlyDisconnected else { return }
        switch connectionState {
        case .connected:
            if !engine.isTransportActive {
                appendLocalNotice("iPadOS suspended the network socket in background. Reattaching to tmux session '\(activeTmuxSession)'…")
                connect(isReconnect: true)
            }
        case .disconnected:
            appendLocalNotice("Returning to foreground. Reattaching to tmux session '\(activeTmuxSession)'…")
            connect(isReconnect: true)
        default:
            break
        }
    }

    /// Disconnects the local SSH client WITHOUT killing any remote tmux session.
    func disconnectPreservingTmux(userInitiated: Bool = true) {
        connectTask?.cancel()
        connectTask = nil
        if userInitiated {
            hasBeenExplicitlyDisconnected = true
        }
        resolveHostKeyChallenge(.reject)

        Task { [engine] in
            await engine.disconnect()
        }

        if userInitiated {
            if profile.useTmux {
                appendLocalNotice("Disconnected SSH transport. Remote tmux session '\(activeTmuxSession)' remains running on \(profile.host).")
            } else {
                appendLocalNotice("Disconnected from \(profile.host).")
            }
            connectionState = .disconnected(reason: nil)
        }
    }

    func resolveHostKeyChallenge(_ decision: HostKeyDecision) {
        let continuation = hostKeyContinuation
        hostKeyContinuation = nil
        pendingHostKeyChallenge = nil
        continuation?.resume(returning: decision)
    }

    // MARK: - Remote tmux Management

    func fetchRemoteTmuxSessions() async throws -> [TmuxSessionInfo] {
        try await TmuxSessionService.fetchSessions(
            using: engine,
            tmuxBinaryPath: profile.tmuxBinaryPath
        )
    }

    func switchTmuxSession(to sessionName: String) {
        let sanitized = TmuxCommandBuilder.sanitizeSessionName(sessionName)
        activeTmuxSession = sanitized

        guard engine.isTransportActive else {
            connect(isReconnect: true)
            return
        }

        let launchCommand = TmuxCommandBuilder.attachOrCreateCommand(
            sessionName: sanitized,
            tmuxBinaryPath: profile.tmuxBinaryPath,
            fallbackToPlainShell: profile.fallbackToPlainShellIfTmuxMissing
        )
        let callbacks = makeEngineCallbacks()

        connectionState = .connecting
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.engine.switchPTY(
                    cols: self.currentCols,
                    rows: self.currentRows,
                    launchCommand: launchCommand,
                    callbacks: callbacks
                )
            } catch {
                self.connectionState = .disconnected(reason: error.localizedDescription)
                self.appendLocalNotice("Failed to switch tmux session: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Terminal Bridge Callbacks

    fileprivate func sendUserBytes(_ bytes: [UInt8]) {
        guard connectionState.isLive else { return }
        engine.sendInput(bytes)
    }

    fileprivate func handleTerminalResize(cols: Int, rows: Int) {
        guard cols > 0, rows > 0 else { return }
        currentCols = cols
        currentRows = rows
        if engine.isTransportActive {
            engine.resize(cols: cols, rows: rows)
        }
    }

    fileprivate func handleTerminalTitleChange(_ title: String) {
        terminalTitle = title
    }

    fileprivate func handleHostDirectoryChange(_ directory: String?) {
        currentDirectory = directory
    }

    fileprivate func handleClipboardCopy(_ content: Data) {
        if let text = String(data: content, encoding: .utf8) {
            UIPasteboard.general.string = text
        }
    }

    // MARK: - Internal Connection Flow

    private func performConnect(isReconnect: Bool) async {
        // Refresh profile from store in case user edited it
        if let latest = hostProfileStore.profile(for: profile.id) {
            self.profile = latest
        }

        await engine.disconnect()

        let resolvedCreds: (privateKey: NIOSSHPrivateKey?, password: String?)
        do {
            resolvedCreds = try loadCredentialsForProfile(profile)
        } catch {
            connectionState = .disconnected(reason: error.localizedDescription)
            appendLocalNotice("Credential error: \(error.localizedDescription)")
            return
        }

        let launchCommand: String?
        if profile.useTmux {
            launchCommand = TmuxCommandBuilder.attachOrCreateCommand(
                sessionName: activeTmuxSession,
                tmuxBinaryPath: profile.tmuxBinaryPath,
                fallbackToPlainShell: profile.fallbackToPlainShellIfTmuxMissing
            )
        } else {
            launchCommand = nil
        }

        let terminal = terminalView.getTerminal()
        if terminal.cols > 0, terminal.rows > 0 {
            currentCols = terminal.cols
            currentRows = terminal.rows
        }

        if !isReconnect {
            appendLocalNotice("Connecting to \(profile.endpointSummary) (\(profile.routeKind.displayName))…")
        }

        let callbacks = makeEngineCallbacks()

        do {
            try await engine.connect(
                profile: profile,
                privateKey: resolvedCreds.privateKey,
                password: resolvedCreds.password,
                knownHostsStore: knownHostsStore,
                keepaliveIntervalSeconds: settingsStore.settings.keepaliveIntervalSeconds,
                cols: currentCols,
                rows: currentRows,
                launchCommand: launchCommand,
                callbacks: callbacks
            )
        } catch is CancellationError {
            return
        } catch {
            if !hasBeenExplicitlyDisconnected {
                connectionState = .disconnected(reason: error.localizedDescription)
                appendLocalNotice("Error: \(error.localizedDescription)")
            }
        }
    }

    private func makeEngineCallbacks() -> SSHConnectionCallbacks {
        SSHConnectionCallbacks(
            onHostKeyDecision: { [weak self] challenge in
                guard let self else { return .reject }
                return await self.awaitUserHostKeyDecision(challenge: challenge)
            },
            onTerminalOutput: { [weak self] bytes in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.terminalView.feed(byteArray: bytes[...])
                }
            },
            onPTYReady: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.connectionState = .connected
                    self.lastConnectedAt = Date()
                    self.hostProfileStore.markConnected(profileID: self.profile.id)
                    // Send immediate window size sync so tmux reflows cleanly to current iPad layout
                    self.engine.resize(cols: self.currentCols, rows: self.currentRows)
                    self.focusTerminal()
                }
            },
            onPTYClosed: { [weak self] exitCode in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if self.hasBeenExplicitlyDisconnected { return }
                    if self.profile.useTmux {
                        self.connectionState = .detached(exitCode: exitCode)
                        self.appendLocalNotice("Detached from tmux session '\(self.activeTmuxSession)'. The remote session remains alive if you detached with Ctrl+B d.")
                    } else {
                        self.connectionState = .disconnected(reason: "Remote shell exited (status \(exitCode ?? 0)).")
                    }
                }
            },
            onTransportDisconnected: { [weak self] error in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if self.hasBeenExplicitlyDisconnected { return }
                    if case .detached = self.connectionState { return }
                    let reason = error?.localizedDescription ?? "Connection closed by remote host or network change."
                    self.connectionState = .disconnected(reason: reason)
                    self.appendLocalNotice("Connection dropped: \(reason)")
                }
            }
        )
    }

    private func awaitUserHostKeyDecision(challenge: HostKeyChallenge) async -> HostKeyDecision {
        connectionState = .awaitingHostKey
        pendingHostKeyChallenge = challenge
        return await withCheckedContinuation { continuation in
            self.hostKeyContinuation = continuation
        }
    }

    private func loadCredentialsForProfile(_ profile: HostProfile) throws -> (NIOSSHPrivateKey?, String?) {
        var parsedKey: NIOSSHPrivateKey?
        var loadedPassword: String?

        if profile.authMode == .publicKey || profile.authMode == .publicKeyOrPassword {
            if let keyID = profile.sshKeyID {
                guard let pem = try keychain.loadPrivateKeyPEM(forKeyID: keyID), !pem.isEmpty else {
                    throw SSHError.missingCredentials("Selected SSH key was not found in Keychain.")
                }
                let passphrase = try keychain.loadKeyPassphrase(forKeyID: keyID)
                let parsed = try OpenSSHKeyParser.parsePrivateKey(pem: pem, passphrase: passphrase)
                parsedKey = parsed.privateKey
            } else if profile.authMode == .publicKey {
                throw SSHError.missingCredentials("No SSH key is assigned to '\(profile.name)'. Edit the host profile to select or generate a key.")
            }
        }

        if profile.authMode == .password || profile.authMode == .publicKeyOrPassword {
            loadedPassword = try keychain.loadPassword(forHostID: profile.id)
            if profile.authMode == .password, (loadedPassword == nil || loadedPassword?.isEmpty == true) {
                throw SSHError.missingCredentials("No password is saved in Keychain for '\(profile.name)'. Edit the host profile to enter your password.")
            }
        }

        if parsedKey == nil && (loadedPassword == nil || loadedPassword?.isEmpty == true) {
            throw SSHError.missingCredentials("Configure either an SSH key or password for '\(profile.name)'.")
        }

        return (parsedKey, loadedPassword)
    }

    private func appendLocalNotice(_ message: String) {
        let formatted = "\r\n\u{1B}[38;5;244m[Shellbound] \(message)\u{1B}[0m\r\n"
        let bytes = Array(formatted.utf8)
        terminalView.feed(byteArray: bytes[...])
    }
}

private final class TerminalViewDelegateProxy: TerminalViewDelegate {
    private weak var session: TerminalTabSession?

    init(session: TerminalTabSession) {
        self.session = session
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        Task { @MainActor [weak self] in
            self?.session?.handleTerminalResize(cols: newCols, rows: newRows)
        }
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        Task { @MainActor [weak self] in
            self?.session?.handleTerminalTitleChange(title)
        }
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        Task { @MainActor [weak self] in
            self?.session?.handleHostDirectoryChange(directory)
        }
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        let bytes = Array(data)
        Task { @MainActor [weak self] in
            self?.session?.sendUserBytes(bytes)
        }
    }

    func scrolled(source: TerminalView, position: Double) {}

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        guard let url = URL(string: link),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return
        }
        Task { @MainActor in
            UIApplication.shared.open(url)
        }
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        Task { @MainActor [weak self] in
            self?.session?.handleClipboardCopy(content)
        }
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}
