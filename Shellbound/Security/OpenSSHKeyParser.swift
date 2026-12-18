import Foundation
import CryptoKit
import CommonCrypto
import NIOSSH

struct ParsedSSHKey {
    let privateKey: NIOSSHPrivateKey
    let algorithm: String
    let openSSHPublicKey: String
    let sha256Fingerprint: String
    let comment: String
    let isEncrypted: Bool
}

struct GeneratedSSHKeypair {
    let privateKeyPEM: String
    let openSSHPublicKey: String
    let sha256Fingerprint: String
    let algorithm: String
}

enum OpenSSHKeyError: LocalizedError {
    case invalidPEMArmor
    case unsupportedLegacyPEMFormat
    case unsupportedRSAKey
    case invalidMagicHeader
    case truncatedData
    case passphraseRequired
    case incorrectPassphrase
    case unsupportedCipher(String)
    case unsupportedKDF(String)
    case unsupportedKeyAlgorithm(String)
    case decryptionFailed
    case invalidKeyMaterial

    var errorDescription: String? {
        switch self {
        case .invalidPEMArmor:
            return "Invalid OpenSSH key format. Expected a '-----BEGIN OPENSSH PRIVATE KEY-----' block."
        case .unsupportedLegacyPEMFormat:
            return "Legacy PEM private keys (RSA/EC PKCS#1) are not supported. Convert with 'ssh-keygen -p -o' or generate an Ed25519 key in Shellbound."
        case .unsupportedRSAKey:
            return "RSA keys are not supported by Apple SwiftNIO SSH (CryptoKit). Use an Ed25519 or ECDSA (P-256/P-384/P-521) key, or generate a fresh Ed25519 key in Shellbound."
        case .invalidMagicHeader:
            return "Corrupted OpenSSH private key header."
        case .truncatedData:
            return "OpenSSH private key data is truncated or malformed."
        case .passphraseRequired:
            return "This private key is encrypted. Enter its passphrase to unlock it."
        case .incorrectPassphrase:
            return "Incorrect passphrase for this SSH private key."
        case .unsupportedCipher(let cipher):
            return "Unsupported OpenSSH key cipher: \(cipher)."
        case .unsupportedKDF(let kdf):
            return "Unsupported OpenSSH key KDF: \(kdf)."
        case .unsupportedKeyAlgorithm(let alg):
            return "Unsupported SSH key algorithm: \(alg). Supported: ssh-ed25519, ecdsa-sha2-nistp256/384/521."
        case .decryptionFailed:
            return "Failed to decrypt OpenSSH private key."
        case .invalidKeyMaterial:
            return "Private key cryptographic material is invalid."
        }
    }
}

enum OpenSSHKeyParser {
    private static let opensshMagic = Data("openssh-key-v1\0".utf8)

    // MARK: - Generate Ed25519 Keypair

    static func generateEd25519Keypair(comment: String = "shellbound@ipad") -> GeneratedSSHKeypair {
        let privateKey = Curve25519.Signing.PrivateKey()
        let rawSeed = privateKey.rawRepresentation
        let rawPublic = privateKey.publicKey.rawRepresentation

        // Build public key wire blob: string("ssh-ed25519") + string(32-byte pubkey)
        var pubBlob = WireWriter()
        pubBlob.writeString("ssh-ed25519")
        pubBlob.writeData(rawPublic)

        let pubBase64 = pubBlob.data.base64EncodedString()
        let sanitizedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        let openSSHPublicKey = sanitizedComment.isEmpty
            ? "ssh-ed25519 \(pubBase64)"
            : "ssh-ed25519 \(pubBase64) \(sanitizedComment)"
        let fingerprint = KnownHostsStore.sha256Fingerprint(ofWireKeyData: pubBlob.data)

        // Build unencrypted openssh-key-v1 private section (stored encrypted inside iPadOS Keychain).
        let checkInt = UInt32.random(in: UInt32.min...UInt32.max)
        var privBlock = WireWriter()
        privBlock.writeUInt32(checkInt)
        privBlock.writeUInt32(checkInt)
        privBlock.writeString("ssh-ed25519")
        privBlock.writeData(rawPublic)
        var seedAndPub = Data(capacity: 64)
        seedAndPub.append(rawSeed)
        seedAndPub.append(rawPublic)
        privBlock.writeData(seedAndPub)
        privBlock.writeString(sanitizedComment)

        // Pad to 8-byte boundary with 1, 2, 3, ...
        let blockSize = 8
        var padByte: UInt8 = 1
        while privBlock.data.count % blockSize != 0 {
            privBlock.data.append(padByte)
            padByte &+= 1
        }

        // Assemble full openssh-key-v1 payload
        var envelope = WireWriter()
        envelope.data.append(opensshMagic)
        envelope.writeString("none")          // ciphername
        envelope.writeString("none")          // kdfname
        envelope.writeData(Data())            // kdfoptions
        envelope.writeUInt32(1)               // number of keys
        envelope.writeData(pubBlob.data)      // public key blob
        envelope.writeData(privBlock.data)    // private key block

        let wrapped = wrapBase64(envelope.data.base64EncodedString(), lineLength: 70)
        let pem = "-----BEGIN OPENSSH PRIVATE KEY-----\n\(wrapped)\n-----END OPENSSH PRIVATE KEY-----\n"

        return GeneratedSSHKeypair(
            privateKeyPEM: pem,
            openSSHPublicKey: openSSHPublicKey,
            sha256Fingerprint: fingerprint,
            algorithm: "ssh-ed25519"
        )
    }

    // MARK: - Parse OpenSSH Private Key

    static func parsePrivateKey(pem: String, passphrase: String? = nil) throws -> ParsedSSHKey {
        let trimmed = pem.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("BEGIN RSA PRIVATE KEY") || trimmed.contains("BEGIN EC PRIVATE KEY") || trimmed.contains("BEGIN PRIVATE KEY") {
            throw OpenSSHKeyError.unsupportedLegacyPEMFormat
        }

        guard let bodyData = extractOpenSSHPEMBody(from: trimmed) else {
            throw OpenSSHKeyError.invalidPEMArmor
        }

        var reader = WireReader(data: bodyData)
        let magic = try reader.readRawBytes(count: opensshMagic.count)
        guard magic == opensshMagic else {
            throw OpenSSHKeyError.invalidMagicHeader
        }

        let cipherName = try reader.readString()
        let kdfName = try reader.readString()
        let kdfOptions = try reader.readLengthPrefixedData()
        let keyCount = try reader.readUInt32()
        guard keyCount >= 1 else {
            throw OpenSSHKeyError.invalidKeyMaterial
        }

        let publicKeyBlob = try reader.readLengthPrefixedData()
        for _ in 1..<keyCount {
            _ = try reader.readLengthPrefixedData()
        }
        let encryptedPrivateBlock = try reader.readLengthPrefixedData()

        let isEncrypted = cipherName != "none"
        let decryptedPrivateBlock: Data

        if !isEncrypted {
            decryptedPrivateBlock = encryptedPrivateBlock
        } else {
            guard let passphrase = passphrase, !passphrase.isEmpty else {
                throw OpenSSHKeyError.passphraseRequired
            }
            decryptedPrivateBlock = try decryptPrivateBlock(
                encryptedPrivateBlock,
                cipherName: cipherName,
                kdfName: kdfName,
                kdfOptions: kdfOptions,
                passphrase: passphrase
            )
        }

        var privReader = WireReader(data: decryptedPrivateBlock)
        let check1 = try privReader.readUInt32()
        let check2 = try privReader.readUInt32()
        guard check1 == check2 else {
            throw isEncrypted ? OpenSSHKeyError.incorrectPassphrase : OpenSSHKeyError.invalidKeyMaterial
        }

        let keyType = try privReader.readString()
        let nioPrivateKey: NIOSSHPrivateKey

        switch keyType {
        case "ssh-ed25519":
            _ = try privReader.readLengthPrefixedData() // public key (32 bytes)
            let privAndPub = try privReader.readLengthPrefixedData() // 64 bytes (32 seed + 32 pub)
            guard privAndPub.count >= 32 else {
                throw OpenSSHKeyError.invalidKeyMaterial
            }
            let seed = privAndPub.prefix(32)
            let key = try Curve25519.Signing.PrivateKey(rawRepresentation: seed)
            nioPrivateKey = NIOSSHPrivateKey(ed25519Key: key)

        case "ecdsa-sha2-nistp256":
            _ = try privReader.readString()             // curve name ("nistp256")
            _ = try privReader.readLengthPrefixedData() // public point Q
            let scalarMPInt = try privReader.readLengthPrefixedData()
            let scalar = try normalizeScalar(scalarMPInt, expectedByteCount: 32)
            let key = try P256.Signing.PrivateKey(rawRepresentation: scalar)
            nioPrivateKey = NIOSSHPrivateKey(p256Key: key)

        case "ecdsa-sha2-nistp384":
            _ = try privReader.readString()             // curve name ("nistp384")
            _ = try privReader.readLengthPrefixedData() // public point Q
            let scalarMPInt = try privReader.readLengthPrefixedData()
            let scalar = try normalizeScalar(scalarMPInt, expectedByteCount: 48)
            let key = try P384.Signing.PrivateKey(rawRepresentation: scalar)
            nioPrivateKey = NIOSSHPrivateKey(p384Key: key)

        case "ecdsa-sha2-nistp521":
            _ = try privReader.readString()             // curve name ("nistp521")
            _ = try privReader.readLengthPrefixedData() // public point Q
            let scalarMPInt = try privReader.readLengthPrefixedData()
            let scalar = try normalizeScalar(scalarMPInt, expectedByteCount: 66)
            let key = try P521.Signing.PrivateKey(rawRepresentation: scalar)
            nioPrivateKey = NIOSSHPrivateKey(p521Key: key)

        case "ssh-rsa", "rsa-sha2-256", "rsa-sha2-512":
            throw OpenSSHKeyError.unsupportedRSAKey

        default:
            throw OpenSSHKeyError.unsupportedKeyAlgorithm(keyType)
        }

        let comment = (try? privReader.readString()) ?? ""
        let openSSHPublicKey = comment.isEmpty
            ? "\(keyType) \(publicKeyBlob.base64EncodedString())"
            : "\(keyType) \(publicKeyBlob.base64EncodedString()) \(comment)"
        let fingerprint = KnownHostsStore.sha256Fingerprint(ofWireKeyData: publicKeyBlob)

        return ParsedSSHKey(
            privateKey: nioPrivateKey,
            algorithm: keyType,
            openSSHPublicKey: openSSHPublicKey,
            sha256Fingerprint: fingerprint,
            comment: comment,
            isEncrypted: isEncrypted
        )
    }

    // MARK: - Decryption Helpers

    private static func decryptPrivateBlock(
        _ ciphertext: Data,
        cipherName: String,
        kdfName: String,
        kdfOptions: Data,
        passphrase: String
    ) throws -> Data {
        guard kdfName == "bcrypt" else {
            throw OpenSSHKeyError.unsupportedKDF(kdfName)
        }

        var kdfReader = WireReader(data: kdfOptions)
        let salt = try kdfReader.readLengthPrefixedData()
        let rounds = Int(try kdfReader.readUInt32())

        let keyLen: Int
        let ivLen: Int
        switch cipherName {
        case "aes256-ctr", "aes256-cbc":
            keyLen = 32
            ivLen = 16
        case "aes128-ctr", "aes128-cbc":
            keyLen = 16
            ivLen = 16
        case "aes256-gcm@openssh.com":
            keyLen = 32
            ivLen = 12
        default:
            throw OpenSSHKeyError.unsupportedCipher(cipherName)
        }

        let derived = try BcryptPBKDF.deriveKey(
            password: Data(passphrase.utf8),
            salt: salt,
            rounds: rounds,
            keyLength: keyLen + ivLen
        )
        let key = derived.prefix(keyLen)
        let iv = derived.dropFirst(keyLen).prefix(ivLen)

        switch cipherName {
        case "aes256-ctr", "aes128-ctr":
            return try aesCTRDecrypt(ciphertext: ciphertext, key: key, iv: iv)
        case "aes256-cbc", "aes128-cbc":
            return try aesCBCDecrypt(ciphertext: ciphertext, key: key, iv: iv)
        case "aes256-gcm@openssh.com":
            // OpenSSH stores ciphertext + 16-byte tag at the end of encryptedPrivateBlock for GCM.
            guard ciphertext.count > 16 else { throw OpenSSHKeyError.decryptionFailed }
            let ct = ciphertext.dropLast(16)
            let tag = ciphertext.suffix(16)
            let nonce = try AES.GCM.Nonce(data: iv)
            let sealedBox = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ct, tag: tag)
            return try AES.GCM.open(sealedBox, using: SymmetricKey(data: key))
        default:
            throw OpenSSHKeyError.unsupportedCipher(cipherName)
        }
    }

    private static func aesCTRDecrypt(ciphertext: Data, key: Data, iv: Data) throws -> Data {
        var cryptorRef: CCCryptorRef?
        let createStatus = key.withUnsafeBytes { keyBytes in
            iv.withUnsafeBytes { ivBytes in
                CCCryptorCreateWithMode(
                    CCOperation(kCCDecrypt),
                    CCMode(kCCModeCTR),
                    CCAlgorithm(kCCAlgorithmAES),
                    CCPadding(ccNoPadding),
                    ivBytes.baseAddress,
                    keyBytes.baseAddress,
                    key.count,
                    nil,
                    0,
                    0,
                    CCModeOptions(kCCModeOptionCTR_BE),
                    &cryptorRef
                )
            }
        }
        guard createStatus == kCCSuccess, let cryptor = cryptorRef else {
            throw OpenSSHKeyError.decryptionFailed
        }
        defer { CCCryptorRelease(cryptor) }

        var output = Data(count: ciphertext.count)
        var moved = 0
        let updateStatus = ciphertext.withUnsafeBytes { inBytes in
            output.withUnsafeMutableBytes { outBytes in
                CCCryptorUpdate(
                    cryptor,
                    inBytes.baseAddress,
                    ciphertext.count,
                    outBytes.baseAddress,
                    ciphertext.count,
                    &moved
                )
            }
        }
        guard updateStatus == kCCSuccess else {
            throw OpenSSHKeyError.decryptionFailed
        }
        return output.prefix(moved)
    }

    private static func aesCBCDecrypt(ciphertext: Data, key: Data, iv: Data) throws -> Data {
        var output = Data(count: ciphertext.count + kCCBlockSizeAES128)
        var moved = 0
        let status = ciphertext.withUnsafeBytes { inBytes in
            key.withUnsafeBytes { keyBytes in
                iv.withUnsafeBytes { ivBytes in
                    output.withUnsafeMutableBytes { outBytes in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(0), // OpenSSH uses custom 1,2,3... padding, not PKCS7
                            keyBytes.baseAddress,
                            key.count,
                            ivBytes.baseAddress,
                            inBytes.baseAddress,
                            ciphertext.count,
                            outBytes.baseAddress,
                            ciphertext.count + kCCBlockSizeAES128,
                            &moved
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else {
            throw OpenSSHKeyError.decryptionFailed
        }
        return output.prefix(moved)
    }

    // MARK: - Formatting & Wire Primitives

    private static func extractOpenSSHPEMBody(from pem: String) -> Data? {
        let beginMarker = "-----BEGIN OPENSSH PRIVATE KEY-----"
        let endMarker = "-----END OPENSSH PRIVATE KEY-----"
        guard let startRange = pem.range(of: beginMarker),
              let endRange = pem.range(of: endMarker),
              startRange.upperBound < endRange.lowerBound else {
            return nil
        }
        let body = pem[startRange.upperBound..<endRange.lowerBound]
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
        return Data(base64Encoded: body)
    }

    private static func normalizeScalar(_ mpint: Data, expectedByteCount: Int) throws -> Data {
        var bytes = [UInt8](mpint)
        while bytes.count > expectedByteCount && bytes.first == 0x00 {
            bytes.removeFirst()
        }
        if bytes.count > expectedByteCount {
            throw OpenSSHKeyError.invalidKeyMaterial
        }
        if bytes.count < expectedByteCount {
            bytes = [UInt8](repeating: 0x00, count: expectedByteCount - bytes.count) + bytes
        }
        return Data(bytes)
    }

    private static func wrapBase64(_ base64: String, lineLength: Int) -> String {
        var lines: [Substring] = []
        var idx = base64.startIndex
        while idx < base64.endIndex {
            let end = base64.index(idx, offsetBy: lineLength, limitedBy: base64.endIndex) ?? base64.endIndex
            lines.append(base64[idx..<end])
            idx = end
        }
        return lines.joined(separator: "\n")
    }
}

private struct WireReader {
    let data: Data
    var offset: Int = 0

    mutating func readRawBytes(count: Int) throws -> Data {
        guard count >= 0, offset + count <= data.count else {
            throw OpenSSHKeyError.truncatedData
        }
        let slice = data.subdata(in: offset..<(offset + count))
        offset += count
        return slice
    }

    mutating func readUInt32() throws -> UInt32 {
        let bytes = try readRawBytes(count: 4)
        return bytes.withUnsafeBytes { ptr in
            let b0 = UInt32(ptr[0]) << 24
            let b1 = UInt32(ptr[1]) << 16
            let b2 = UInt32(ptr[2]) << 8
            let b3 = UInt32(ptr[3])
            return b0 | b1 | b2 | b3
        }
    }

    mutating func readLengthPrefixedData() throws -> Data {
        let length = Int(try readUInt32())
        return try readRawBytes(count: length)
    }

    mutating func readString() throws -> String {
        let raw = try readLengthPrefixedData()
        guard let str = String(data: raw, encoding: .utf8) else {
            throw OpenSSHKeyError.invalidKeyMaterial
        }
        return str
    }
}

private struct WireWriter {
    var data = Data()

    mutating func writeUInt32(_ value: UInt32) {
        data.append(UInt8((value >> 24) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8(value & 0xFF))
    }

    mutating func writeData(_ payload: Data) {
        writeUInt32(UInt32(payload.count))
        data.append(payload)
    }

    mutating func writeString(_ string: String) {
        writeData(Data(string.utf8))
    }
}
