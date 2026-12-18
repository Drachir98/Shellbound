import Foundation

struct KnownHostEntry: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var host: String
    var port: Int
    var algorithm: String
    var openSSHPublicKey: String
    var sha256Fingerprint: String
    var firstSeenAt: Date
    var lastVerifiedAt: Date

    init(
        id: UUID = UUID(),
        host: String,
        port: Int,
        algorithm: String,
        openSSHPublicKey: String,
        sha256Fingerprint: String,
        firstSeenAt: Date = Date(),
        lastVerifiedAt: Date = Date()
    ) {
        self.id = id
        self.host = host.lowercased()
        self.port = port
        self.algorithm = algorithm
        self.openSSHPublicKey = openSSHPublicKey
        self.sha256Fingerprint = sha256Fingerprint
        self.firstSeenAt = firstSeenAt
        self.lastVerifiedAt = lastVerifiedAt
    }

    var hostDisplay: String {
        port == 22 ? host : "[\(host)]:\(port)"
    }
}
