import Foundation

enum SSHError: LocalizedError, Sendable {
    case invalidEndpoint(String)
    case missingCredentials(String)
    case hostKeyRejected(host: String)
    case hostKeyMismatch(host: String, expectedFingerprint: String, presentedFingerprint: String)
    case authenticationFailed
    case ptyAllocationFailed
    case channelCreationFailed(String)
    case notConnected
    case remoteCommandFailed(String)
    case connectionFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint(let details):
            return "Invalid host configuration: \(details)"
        case .missingCredentials(let details):
            return "Missing credentials: \(details)"
        case .hostKeyRejected(let host):
            return "Connection cancelled: host key for \(host) was not trusted."
        case .hostKeyMismatch(let host, let expected, let presented):
            return "HOST KEY MISMATCH for \(host). Expected \(expected), but server presented \(presented). Connection blocked to protect against MITM attacks."
        case .authenticationFailed:
            return "SSH authentication failed. Verify your username, SSH key (and authorized_keys on Kali), or password."
        case .ptyAllocationFailed:
            return "Remote server declined PTY allocation."
        case .channelCreationFailed(let reason):
            return "Failed to open SSH session channel: \(reason)"
        case .notConnected:
            return "SSH session is not connected."
        case .remoteCommandFailed(let reason):
            return "Remote command failed: \(reason)"
        case .connectionFailed(let reason):
            return "SSH connection failed: \(reason)"
        }
    }
}
