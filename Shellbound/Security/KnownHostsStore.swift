import Foundation
import CryptoKit
import NIOSSH

struct PresentedHostKey: Identifiable, Equatable, Sendable {
    let id = UUID()
    let host: String
    let port: Int
    let algorithm: String
    let openSSHPublicKey: String
    let sha256Fingerprint: String

    var hostDisplay: String {
        port == 22 ? host : "[\(host)]:\(port)"
    }
}

enum HostKeyCheckResult: Equatable, Sendable {
    case trusted(KnownHostEntry)
    case unknown(PresentedHostKey)
    case mismatch(expected: KnownHostEntry, presented: PresentedHostKey)
}

@MainActor
final class KnownHostsStore: ObservableObject {
    @Published private(set) var entries: [KnownHostEntry] = []

    private let fileURL: URL

    init(fileManager: FileManager = .default) {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let directory = appSupport.appendingPathComponent("Shellbound", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        self.fileURL = directory.appendingPathComponent("known_hosts.json")
        load()
    }

    /// Computes exact OpenSSH SHA-256 fingerprint (matching `ssh-keygen -lf`) from a `NIOSSHPublicKey`.
    nonisolated static func extractPresentedHostKey(
        from hostKey: NIOSSHPublicKey,
        host: String,
        port: Int
    ) -> PresentedHostKey {
        let openSSHLine = String(openSSHPublicKey: hostKey)
        let components = openSSHLine.split(whereSeparator: { $0 == " " || $0 == "\t" })
        let algorithm = components.first.map(String.init) ?? "unknown"
        let base64Blob = components.count >= 2 ? String(components[1]) : ""
        let canonicalKey = components.count >= 2 ? "\(algorithm) \(base64Blob)" : openSSHLine

        let fingerprint: String
        if let wireData = Data(base64Encoded: base64Blob), !wireData.isEmpty {
            fingerprint = sha256Fingerprint(ofWireKeyData: wireData)
        } else {
            fingerprint = sha256Fingerprint(ofWireKeyData: Data(canonicalKey.utf8))
        }

        return PresentedHostKey(
            host: host.lowercased(),
            port: port,
            algorithm: algorithm,
            openSSHPublicKey: canonicalKey,
            sha256Fingerprint: fingerprint
        )
    }

    nonisolated static func sha256Fingerprint(ofWireKeyData wireData: Data) -> String {
        let digest = SHA256.hash(data: wireData)
        let base64 = Data(digest).base64EncodedString().replacingOccurrences(of: "=", with: "")
        return "SHA256:\(base64)"
    }

    func evaluate(presented: PresentedHostKey) -> HostKeyCheckResult {
        let normalizedHost = presented.host.lowercased()
        let matchesForEndpoint = entries.filter {
            $0.host.lowercased() == normalizedHost && $0.port == presented.port
        }

        if let exact = matchesForEndpoint.first(where: { $0.openSSHPublicKey == presented.openSSHPublicKey }) {
            touchLastVerified(id: exact.id)
            return .trusted(exact)
        }

        // If any host key is already pinned for this endpoint (especially same algorithm, or any prior key),
        // treat a different key as a host key mismatch rather than silently trusting it.
        if let existingSameAlg = matchesForEndpoint.first(where: { $0.algorithm == presented.algorithm }) {
            return .mismatch(expected: existingSameAlg, presented: presented)
        }

        if let existingAny = matchesForEndpoint.first {
            return .mismatch(expected: existingAny, presented: presented)
        }

        return .unknown(presented)
    }

    func trust(_ presented: PresentedHostKey, replaceExisting: Bool = false) {
        let normalizedHost = presented.host.lowercased()
        if replaceExisting {
            entries.removeAll {
                $0.host.lowercased() == normalizedHost && $0.port == presented.port
            }
        }
        let now = Date()
        let entry = KnownHostEntry(
            host: normalizedHost,
            port: presented.port,
            algorithm: presented.algorithm,
            openSSHPublicKey: presented.openSSHPublicKey,
            sha256Fingerprint: presented.sha256Fingerprint,
            firstSeenAt: now,
            lastVerifiedAt: now
        )
        entries.append(entry)
        entries.sort { ($0.host, $0.port) < ($1.host, $1.port) }
        save()
    }

    func remove(id: UUID) {
        entries.removeAll { $0.id == id }
        save()
    }

    func removeAll(forHost host: String, port: Int) {
        let normalized = host.lowercased()
        entries.removeAll { $0.host.lowercased() == normalized && $0.port == port }
        save()
    }

    private func touchLastVerified(id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].lastVerifiedAt = Date()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([KnownHostEntry].self, from: data) {
            self.entries = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
