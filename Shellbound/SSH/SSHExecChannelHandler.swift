import Foundation
import NIOCore
import NIOSSH

struct SSHExecResult: Sendable {
    let stdout: String
    let stderr: String
    let exitCode: Int?
}

/// One-shot multiplexed SSH Exec channel handler used for non-interactive remote queries
/// such as `tmux list-sessions` over an already-authenticated SSH connection.
final class SSHExecChannelHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData

    private let command: String
    private let completionPromise: EventLoopPromise<SSHExecResult>

    private var stdoutBytes: [UInt8] = []
    private var stderrBytes: [UInt8] = []
    private var exitCode: Int?
    private var completed = false

    init(command: String, completionPromise: EventLoopPromise<SSHExecResult>) {
        self.command = command
        self.completionPromise = completionPromise
    }

    func handlerAdded(context: ChannelHandlerContext) {
        context.channel.setOption(ChannelOptions.allowRemoteHalfClosure, value: true).whenFailure { _ in }
    }

    func channelActive(context: ChannelHandlerContext) {
        let channel = context.channel
        let execRequest = SSHChannelRequestEvent.ExecRequest(command: command, wantReply: true)
        let requestPromise = channel.eventLoop.makePromise(of: Void.self)
        context.triggerUserOutboundEvent(execRequest, promise: requestPromise)
        requestPromise.futureResult.whenFailure { [weak self] error in
            self?.failOnce(error)
            channel.close(promise: nil)
        }
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let channelData = unwrapInboundIn(data)
        guard case .byteBuffer(var buffer) = channelData.data,
              buffer.readableBytes > 0,
              let bytes = buffer.readBytes(length: buffer.readableBytes) else {
            return
        }
        switch channelData.type {
        case .channel:
            stdoutBytes.append(contentsOf: bytes)
        case .stdErr:
            stderrBytes.append(contentsOf: bytes)
        default:
            break
        }
    }

    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if let status = event as? SSHChannelRequestEvent.ExitStatus {
            exitCode = status.exitStatus
        } else if let channelEvent = event as? ChannelEvent, channelEvent == .inputClosed {
            succeedOnce()
            context.close(promise: nil)
        } else {
            context.fireUserInboundEventTriggered(event)
        }
    }

    func channelInactive(context: ChannelHandlerContext) {
        succeedOnce()
        context.fireChannelInactive()
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        failOnce(error)
        context.close(promise: nil)
    }

    private func succeedOnce() {
        guard !completed else { return }
        completed = true
        let result = SSHExecResult(
            stdout: String(decoding: stdoutBytes, as: UTF8.self),
            stderr: String(decoding: stderrBytes, as: UTF8.self),
            exitCode: exitCode
        )
        completionPromise.succeed(result)
    }

    private func failOnce(_ error: Error) {
        guard !completed else { return }
        completed = true
        completionPromise.fail(error)
    }
}
