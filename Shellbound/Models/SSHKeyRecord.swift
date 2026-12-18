import Foundation

struct SSHKeyRecord: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var label: String
    var algorithm: String
    var publicKeyOpenSSH: String
    var fingerprintSHA256: String
    var hasPassphrase: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        label: String,
        algorithm: String,
        publicKeyOpenSSH: String,
        fingerprintSHA256: String,
        hasPassphrase: Bool,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.label = label
        self.algorithm = algorithm
        self.publicKeyOpenSSH = publicKeyOpenSSH
        self.fingerprintSHA256 = fingerprintSHA256
        self.hasPassphrase = hasPassphrase
        self.createdAt = createdAt
    }
}
