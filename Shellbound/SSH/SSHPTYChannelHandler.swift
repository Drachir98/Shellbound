import Foundation
import NIOCore
import NIOSSH

/// SwiftNIO channel handler for an interactive SSH PTY session channel.
/// Allocates a real xterm-256color PTY, starts either an auto-attaching tmux command or login shell,
/// streams raw terminal bytes bidirectionally, and forwards SIGWINCH window size updates.
final class SSHPTYChannelHandler: ChannelDuplexHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData
    typealias InboundOut = ByteBuffer
    typealias OutboundIn = ByteBuffer
    typealias OutboundOut = SSHChannelData

    private let initialCols: Int
    private let initialRows: Int
    private let launchCommand: String?
    private let onReady: @Sendable () -> Void
    private let onOutput: @Sendable ([UInt8]) -> Void
    private let onExit: @Sendable (Int?) -> Void
    private let onError: @Sendable (Error) -> Void

    private var hasNotifiedExit = false

    init(
        cols: Int,
        rows: Int,
        launchCommand: String?,
        onReady: @escaping @Sendable () -> Void,
        onOutput: @escaping @Sendable ([UInt8]) -> Void,
        onExit: @escaping @Sendable (Int?) -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) {
        self.initialCols = max(20, cols)
        self.initialRows = max(5, rows)
        self.launchCommand = launchCommand
        self.onReady = onReady
        self.onOutput = onOutput
        self.onExit = onExit
        self.onError = onError
    }

    func handlerAdded(context: ChannelHandlerContext) {
        context.channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true).whenFailure { _ in }
    }

    func channelActive(context: ChannelHandlerContext) {
        let channel = context.channel
        let ptyRequest = SSHChannelRequestEvent.PseudoTerminalRequest(
            wantReply: true,
            term: "xterm-256color",
            terminalCharacterWidth: initialCols,
            terminalRowHeight: initialRows,
            terminalPixelWidth: 0,
            terminalPixelHeight: 0,
            terminalModes: SSHTerminalModes([:])
        )

        let ptyPromise = channel.eventLoop.makePromise(of: Void.self)
        context.triggerUserOutboundEvent(ptyRequest, promise: ptyPromise)

        ptyPromise.futureResult.whenComplete { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure:
                self.onError(SSHError.ptyAllocationFailed)
                channel.close(promise: nil)

            case .success:
                let startPromise = channel.eventLoop.makePromise(of: Void.self)
                if let command = self.launchCommand, !command.isEmpty {
                    let execRequest = SSHChannelRequestEvent.ExecRequest(
                        command: command,
                        wantReply: true
                    )
                    channel.triggerUserOutboundEvent(execRequest, promise: startPromise)
                } else {
                    let shellRequest = SSHChannelRequestEvent.ShellRequest(wantReply: true)
                    channel.triggerUserOutboundEvent(shellRequest, promise: startPromise)
                }

                startPromise.futureResult.whenComplete { startResult in
                    switch startResult {
                    case .success:
                        self.onReady()
                    case .failure(let error):
                        self.onError(SSHError.channelCreationFailed(error.localizedDescription))
                        channel.close(promise: nil)
                    }
                }
            }
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let channelData = unwrapInboundIn(data)
        guard case .byteBuffer(var buffer) = channelData.data else {
            return
        }
        guard buffer.readableBytes > 0, let bytes = buffer.readBytes(length: buffer.readableBytes) else {
            return
        }
        onOutput(bytes)
    }

    func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        let buffer = unwrapOutboundIn(data)
        let sshData = SSHChannelData(type: .channel, data: .byteBuffer(buffer))
        context.write(wrapOutboundOut(sshData), promise: promise)
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if let exitStatus = event as? SSHChannelRequestEvent.ExitStatus {
            notifyExitOnce(code: exitStatus.exitStatus)
        } else if let channelEvent = event as? ChannelEvent, channelEvent == .inputClosed {
            notifyExitOnce(code: nil)
        } else {
            context.fireUserInboundEventTriggered(event)
        }
    }

    func channelInactive(context: ChannelHandlerContext) {
        notifyExitOnce(code: nil)
        context.fireChannelInactive()
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        onError(error)
        context.close(promise: nil)
    }

    private func notifyExitOnce(code: Int?) {
        guard !hasNotifiedExit else { return }
        hasNotifiedExit = true
        onExit(code)
    }
}
