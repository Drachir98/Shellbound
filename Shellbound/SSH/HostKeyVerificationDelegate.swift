import Foundation
import NIOCore
import NIOSSH

enum HostKeyDecision: Sendable {
    case trustAndSave
    case replaceAndTrust
    case reject
}

struct HostKeyChallenge: Identifiable, Sendable {
    let id = UUID()
    let presented: PresentedHostKey
    let existingEntry: KnownHostEntry?

    var isMismatch: Bool {
        existingEntry != nil
    }
}

/// Real `NIOSSHClientServerAuthenticationDelegate` that enforces persisted host key verification (TOFU + mismatch blocking).
/// Never disables or skips host key verification.
final class HostKeyVerificationDelegate: NIOSSHClientServerAuthenticationDelegate, @unchecked Sendable {
    private let host: String
    private let port: Int
    private let knownHostsStore: KnownHostsStore
    private let requestUserDecision: @Sendable (HostKeyChallenge) async -> HostKeyDecision
    private let onFailureRecorded: @Sendable (Error) -> Void

    init(
        host: String,
        port: Int,
        knownHostsStore: KnownHostsStore,
        requestUserDecision: @escaping @Sendable (HostKeyChallenge) async -> HostKeyDecision,
        onFailureRecorded: @escaping @Sendable (Error) -> Void
    ) {
        self.host = host
        self.port = port
        self.knownHostsStore = knownHostsStore
        self.requestUserDecision = requestUserDecision
        self.onFailureRecorded = onFailureRecorded
    }

    func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>) {
        let presented = KnownHostsStore.extractPresentedHostKey(
            from: hostKey,
            host: host,
            port: port
        )

        Task { @MainActor [weak self] in
            guard let self else {
                validationCompletePromise.fail(SSHError.hostKeyRejected(host: presented.hostDisplay))
                return
            }

            let checkResult = self.knownHostsStore.evaluate(presented: presented)
            switch checkResult {
            case .trusted:
                validationCompletePromise.succeed(())

            case .unknown(let unknownKey):
                let challenge = HostKeyChallenge(presented: unknownKey, existingEntry: nil)
                let decision = await self.requestUserDecision(challenge)
                switch decision {
                case .trustAndSave, .replaceAndTrust:
                    self.knownHostsStore.trust(unknownKey, replaceExisting: false)
                    validationCompletePromise.succeed(())
                case .reject:
                    let error = SSHError.hostKeyRejected(host: unknownKey.hostDisplay)
                    self.onFailureRecorded(error)
                    validationCompletePromise.fail(error)
                }

            case .mismatch(let expected, let mismatchedKey):
                let challenge = HostKeyChallenge(presented: mismatchedKey, existingEntry: expected)
                let decision = await self.requestUserDecision(challenge)
                switch decision {
                case .replaceAndTrust:
                    self.knownHostsStore.trust(mismatchedKey, replaceExisting: true)
                    validationCompletePromise.succeed(())
                case .trustAndSave, .reject:
                    let error = SSHError.hostKeyMismatch(
                        host: mismatchedKey.hostDisplay,
                        expectedFingerprint: expected.sha256Fingerprint,
                        presentedFingerprint: mismatchedKey.sha256Fingerprint
                    )
                    self.onFailureRecorded(error)
                    validationCompletePromise.fail(error)
                }
            }
        }
    }
}
