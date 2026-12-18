import Foundation
import NIOCore
import NIOSSH

/// Real `NIOSSHClientUserAuthenticationDelegate` supporting Ed25519/ECDSA private keys and password authentication.
/// Credentials are supplied dynamically from Keychain per connection and never hardcoded.
final class UserAuthDelegate: NIOSSHClientUserAuthenticationDelegate, @unchecked Sendable {
    private let username: String
    private let authMode: HostAuthMode
    private let privateKey: NIOSSHPrivateKey?
    private let password: String?
    private let onAuthExhausted: @Sendable () -> Void

    private var attemptedPublicKey = false
    private var attemptedPassword = false

    init(
        username: String,
        authMode: HostAuthMode,
        privateKey: NIOSSHPrivateKey?,
        password: String?,
        onAuthExhausted: @escaping @Sendable () -> Void
    ) {
        self.username = username
        self.authMode = authMode
        self.privateKey = privateKey
        self.password = password
        self.onAuthExhausted = onAuthExhausted
    }

    func nextAuthenticationType(
        availableMethods: NIOSSHAvailableUserAuthenticationMethods,
        nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
    ) {
        let shouldTryKey = (authMode == .publicKey || authMode == .publicKeyOrPassword)
        if shouldTryKey, !attemptedPublicKey, let privateKey, availableMethods.contains(.publicKey) {
            attemptedPublicKey = true
            nextChallengePromise.succeed(
                NIOSSHUserAuthenticationOffer(
                    username: username,
                    serviceName: "ssh-connection",
                    offer: .privateKey(.init(privateKey: privateKey))
                )
            )
            return
        }

        let shouldTryPassword = (authMode == .password || authMode == .publicKeyOrPassword)
        if shouldTryPassword, !attemptedPassword, let password, availableMethods.contains(.password) {
            attemptedPassword = true
            nextChallengePromise.succeed(
                NIOSSHUserAuthenticationOffer(
                    username: username,
                    serviceName: "ssh-connection",
                    offer: .password(.init(password: password))
                )
            )
            return
        }

        onAuthExhausted()
        nextChallengePromise.succeed(nil)
    }
}
