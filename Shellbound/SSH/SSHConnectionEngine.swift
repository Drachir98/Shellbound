
import Foundation
import Network
import NIOCore
import NIOSSH
import NIOTransportServices

struct SSHConnectionCallbacks: Sendable {
    let onHostKeyDecision: @Sendable (HostKeyChallenge) async -> HostKeyDecision
    let onTerminalOutput: @Sendable ([UInt8]) -> Void
    let onPTYReady: @Sendable () -> Void
    let onPTYClosed: @Sendable (Int?) -> Void
    let onTransportDisconnected: @Sendable (Error?) -> Void
}

private final class SSHParentErrorHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = Any

    private let onError: @Sendable (Error) -> Void
    private let onInactive: @Sendable () -> Void

    init(
        onError: @escaping @Sendable (Error) -> Void,
        onInactive: @escaping @Sendable () -> Void
    ) {
        self.onError = onError
        self.onInactive = onInactive
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        onError(error)
        context.close(promise: nil)
    }

    func channelInactive(context: ChannelHandlerContext) {
        onInactive()
        context.fireChannelInactive()
    }
}

/// Real SSH2 client engine backed by Apple's `NIOSSH` and `NIOTransportServices` (`Network.framework`).
/// Supports LAN and Tailscale networking, strict host key verification, key & password auth,
/// interactive PTY streaming, SIGWINCH resizes, multiplexed exec queries, and non-destructive disconnects
/// (closing the transport NEVER sends kill-session or exit to remote tmux sessions).
final class SSHConnectionEngine: @unchecked Sendable {
    private let eventLoopGroup: NIOTSEventLoopGroup
    private let lock = NSLock()

    private var parentChannel: Channel?
    private var ptyChannel: Channel?
    private var recordedHostKeyError: Error?
    private var authExhausted = false
    private var parentError: Error?
    private var isIntentionalDisconnect = false
    private var isSwitchingPTY = false

    init(eventLoopGroup: NIOTSEventLoopGroup) {
        self.eventLoopGroup = eventLoopGroup
    }

    var isTransportActive: Bool {
        lock.withLock { parentChannel?.isActive ?? false }
    }

    func connect(
        profile: HostProfile,
        privateKey: NIOSSHPrivateKey?,
        password: String?,
        knownHostsStore: KnownHostsStore,
        keepaliveIntervalSeconds: Int,
        cols: Int,
        rows: Int,
        launchCommand: String?,
        callbacks: SSHConnectionCallbacks
    ) async throws {
        let host = profile.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else {
            throw SSHError.invalidEndpoint("Hostname or IP address is empty.")
        }

        guard (1...65535).contains(profile.port) else {
            throw SSHError.invalidEndpoint("Port \(profile.port) is out of range (1–65535).")
        }

        let username = profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty else {
            throw SSHError.invalidEndpoint("Username is empty.")
        }

        lock.withLock {
            recordedHostKeyError = nil
            authExhausted = false
            parentError = nil
            isIntentionalDisconnect = false
            isSwitchingPTY = false
        }

        let serverAuthDelegate = HostKeyVerificationDelegate(
            host: host,
            port: profile.port,
            knownHostsStore: knownHostsStore,
            requestUserDecision: callbacks.onHostKeyDecision,
            onFailureRecorded: { [weak self] error in
                self?.lock.withLock {
                    self?.recordedHostKeyError = error
                }
            }
        )

        let userAuthDelegate = UserAuthDelegate(
            username: username,
            authMode: profile.authMode,
            privateKey: privateKey,
            password: password,
            onAuthExhausted: { [weak self] in
                self?.lock.withLock {
                    self?.authExhausted = true
                }
            }
        )

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.connectionTimeout = max(5, profile.connectTimeoutSeconds)

        if keepaliveIntervalSeconds > 0 {
            tcpOptions.enableKeepalive = true
            tcpOptions.keepaliveIdle = keepaliveIntervalSeconds
            tcpOptions.keepaliveInterval = max(5, keepaliveIntervalSeconds / 2)
        }

        let bootstrap = NIOTSConnectionBootstrap(group: eventLoopGroup)
            .connectTimeout(.seconds(Int64(max(5, profile.connectTimeoutSeconds))))
            .tcpOptions(tcpOptions)
            .channelInitializer { [weak self] channel in
                channel.eventLoop.makeCompletedFuture {
                    let clientConfig = SSHClientConfiguration(
                        userAuthDelegate: userAuthDelegate,
                        serverAuthDelegate: serverAuthDelegate
                    )

                    let handler = NIOSSHHandler(
                        role: .client(clientConfig),
                        allocator: channel.allocator,
                        inboundChildChannelInitializer: nil
                    )

                    guard let engine = self else {
                        throw SSHError.connectionFailed("Connection engine was deallocated before handshake.")
                    }

                    let errorHandler = SSHParentErrorHandler(
                        onError: { [weak engine] error in
                            engine?.lock.withLock {
                                if engine?.parentError == nil {
                                    engine?.parentError = error
                                }
                            }
                        },
                        onInactive: { [weak engine] in
                            guard let engine else { return }

                            let intentional = engine.lock.withLock {
                                engine.isIntentionalDisconnect
                            }

                            let resolvedError = engine.resolveRecordedError()

                            engine.lock.withLock {
                                engine.parentChannel = nil
                                engine.ptyChannel = nil
                            }

                            if !intentional {
                                callbacks.onTransportDisconnected(resolvedError)
                            }
                        }
                    )

                    try channel.pipeline.syncOperations.addHandler(handler)
                    try channel.pipeline.syncOperations.addHandler(errorHandler)
                }
            }

        let channel: Channel
        do {
            channel = try await bootstrap.connect(host: host, port: profile.port).get()
        } catch {
            throw SSHError.connectionFailed(error.localizedDescription)
        }

        lock.withLock {
            self.parentChannel = channel
        }

        do {
            try await openPTYChannel(
                cols: cols,
                rows: rows,
                launchCommand: launchCommand,
                callbacks: callbacks
            )
        } catch {
            await disconnect()
            throw resolveRecordedError() ?? error
        }
    }

    func openPTYChannel(
        cols: Int,
        rows: Int,
        launchCommand: String?,
        callbacks: SSHConnectionCallbacks
    ) async throws {
        let parent = lock.withLock { parentChannel }

        guard let parent, parent.isActive else {
            throw SSHError.notConnected
        }

        let childChannel: Channel = try await withCheckedThrowingContinuation { continuation in
            parent.eventLoop.execute {
                let handler: NIOSSHHandler

                do {
                    handler = try parent.pipeline.syncOperations.handler(type: NIOSSHHandler.self)
                } catch {
                    continuation.resume(throwing: SSHError.channelCreationFailed("SSH handler unavailable: \(error.localizedDescription)"))
                    return
                }

                let promise = parent.eventLoop.makePromise(of: Channel.self)

                handler.createChannel(promise, channelType: .session) { child, channelType in
                    guard channelType == .session else {
                        return child.eventLoop.makeFailedFuture(
                            SSHError.channelCreationFailed("Unexpected channel type.")
                        )
                    }

                    let ptyHandler = SSHPTYChannelHandler(
                        cols: cols,
                        rows: rows,
                        launchCommand: launchCommand,
                        onReady: callbacks.onPTYReady,
                        onOutput: callbacks.onTerminalOutput,
                        onExit: { [weak self] exitCode in
                            guard let self else { return }

                            let switching = self.lock.withLock {
                                self.isSwitchingPTY
                            }

                            if !switching {
                                callbacks.onPTYClosed(exitCode)
                            }
                        },
                        onError: { [weak self] error in
                            self?.lock.withLock {
                                if self?.parentError == nil {
                                    self?.parentError = error
                                }
                            }
                        }
                    )

                    return child.pipeline.addHandler(ptyHandler)
                }

                promise.futureResult.whenComplete { result in
                    switch result {
                    case .success(let child):
                        continuation.resume(returning: child)
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    }
                }
            }
        }

        lock.withLock {
            self.ptyChannel = childChannel
        }
    }

    /// Switches the active PTY channel to a different tmux session without killing the previous tmux session
    /// and without dropping the parent SSH connection.
    func switchPTY(
        cols: Int,
        rows: Int,
        launchCommand: String?,
        callbacks: SSHConnectionCallbacks
    ) async throws {
        let previousPTY = lock.withLock { () -> Channel? in
            isSwitchingPTY = true
            let old = ptyChannel
            ptyChannel = nil
            return old
        }

        if let previousPTY {
            try? await previousPTY.close().get()
        }

        lock.withLock {
            isSwitchingPTY = false
        }

        try await openPTYChannel(
            cols: cols,
            rows: rows,
            launchCommand: launchCommand,
            callbacks: callbacks
        )
    }

    /// Sends raw terminal input bytes to the remote PTY stdin.
    func sendInput(_ bytes: [UInt8]) {
        guard !bytes.isEmpty else { return }

        let channel = lock.withLock { ptyChannel }
        guard let channel, channel.isActive else { return }

        channel.eventLoop.execute {
            var buffer = channel.allocator.buffer(capacity: bytes.count)
            buffer.writeBytes(bytes)
            channel.writeAndFlush(buffer, promise: nil)
        }
    }

    /// Sends an SSH `window-change` (SIGWINCH) request so remote tmux/vim/htop reflows immediately.
    func resize(cols: Int, rows: Int) {
        let channel = lock.withLock { ptyChannel }
        guard let channel, channel.isActive else { return }

        let safeCols = max(20, cols)
        let safeRows = max(5, rows)

        let event = SSHChannelRequestEvent.WindowChangeRequest(
            terminalCharacterWidth: safeCols,
            terminalRowHeight: safeRows,
            terminalPixelWidth: 0,
            terminalPixelHeight: 0
        )

        channel.eventLoop.execute {
            channel.triggerUserOutboundEvent(event, promise: nil)
        }
    }

    /// Executes a short non-interactive command over a separate multiplexed SSH `.session` channel
    /// (e.g., `tmux list-sessions`) without disturbing the interactive PTY.
    func executeCommand(_ command: String) async throws -> SSHExecResult {
        let parent = lock.withLock { parentChannel }

        guard let parent, parent.isActive else {
            throw SSHError.notConnected
        }

        return try await withCheckedThrowingContinuation { continuation in
            parent.eventLoop.execute {
                let handler: NIOSSHHandler

                do {
                    handler = try parent.pipeline.syncOperations.handler(type: NIOSSHHandler.self)
                } catch {
                    continuation.resume(throwing: SSHError.remoteCommandFailed("SSH handler unavailable: \(error.localizedDescription)"))
                    return
                }

                let resultPromise = parent.eventLoop.makePromise(of: SSHExecResult.self)
                let channelPromise = parent.eventLoop.makePromise(of: Channel.self)

                handler.createChannel(channelPromise, channelType: .session) { child, channelType in
                    guard channelType == .session else {
                        return child.eventLoop.makeFailedFuture(
                            SSHError.channelCreationFailed("Unexpected exec channel type.")
                        )
                    }

                    let execHandler = SSHExecChannelHandler(
                        command: command,
                        completionPromise: resultPromise
                    )

                    return child.pipeline.addHandler(execHandler)
                }

                channelPromise.futureResult.whenFailure { error in
                    resultPromise.fail(error)
                }

                resultPromise.futureResult.whenComplete { result in
                    switch result {
                    case .success(let output):
                        continuation.resume(returning: output)
                    case .failure(let error):
                        continuation.resume(throwing: SSHError.remoteCommandFailed(error.localizedDescription))
                    }
                }
            }
        }
    }

    /// Closes ONLY the local SSH channels and TCP transport.
    /// Remote `tmux` sessions remain alive and detached on the Kali Linux host.
    func disconnect() async {
        let (pty, parent) = lock.withLock { () -> (Channel?, Channel?) in
            isIntentionalDisconnect = true

            let oldPTY = ptyChannel
            let oldParent = parentChannel

            ptyChannel = nil
            parentChannel = nil

            return (oldPTY, oldParent)
        }

        if let pty, pty.isActive {
            try? await pty.close().get()
        }

        if let parent, parent.isActive {
            try? await parent.close().get()
        }
    }

    private func resolveRecordedError() -> Error? {
        lock.withLock {
            if let hostKeyError = recordedHostKeyError {
                return hostKeyError
            }

            if authExhausted {
                return SSHError.authenticationFailed
            }

            return parentError
        }
    }
}

