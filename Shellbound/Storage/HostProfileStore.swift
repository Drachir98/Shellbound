import Foundation

/// Persists non-sensitive host profiles and SSH key metadata as JSON inside Application Support.
/// Passwords, private keys, and passphrases are NEVER written here; they live exclusively in KeychainStore.
@MainActor
final class HostProfileStore: ObservableObject {
    @Published private(set) var profiles: [HostProfile] = []
    @Published private(set) var sshKeys: [SSHKeyRecord] = []

    private let profilesURL: URL
    private let keysURL: URL

    init(fileManager: FileManager = .default) {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let directory = appSupport.appendingPathComponent("Shellbound", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        self.profilesURL = directory.appendingPathComponent("host_profiles.json")
        self.keysURL = directory.appendingPathComponent("ssh_keys.json")
        load()
    }

    // MARK: - Host Profiles

    func upsertProfile(_ profile: HostProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        sortProfiles()
        saveProfiles()
    }

    func deleteProfile(id: UUID, keychain: KeychainStore) {
        profiles.removeAll { $0.id == id }
        try? keychain.deletePassword(forHostID: id)
        saveProfiles()
    }

    func markConnected(profileID: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[index].lastConnectedAt = Date()
        saveProfiles()
    }

    func profile(for id: UUID) -> HostProfile? {
        profiles.first { $0.id == id }
    }

    // MARK: - SSH Key Metadata

    func addSSHKey(_ record: SSHKeyRecord) {
        sshKeys.append(record)
        sshKeys.sort { $0.createdAt > $1.createdAt }
        saveKeys()
    }

    func deleteSSHKey(id: UUID, keychain: KeychainStore) {
        sshKeys.removeAll { $0.id == id }
        try? keychain.deletePrivateKeyMaterial(forKeyID: id)
        // Clear references from host profiles pointing to the deleted key
        var profilesChanged = false
        for i in profiles.indices where profiles[i].sshKeyID == id {
            profiles[i].sshKeyID = nil
            profilesChanged = true
        }
        saveKeys()
        if profilesChanged {
            saveProfiles()
        }
    }

    func sshKey(for id: UUID?) -> SSHKeyRecord? {
        guard let id else { return nil }
        return sshKeys.first { $0.id == id }
    }

    // MARK: - Persistence

    private func sortProfiles() {
        profiles.sort { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: profilesURL),
           let decoded = try? decoder.decode([HostProfile].self, from: data) {
            self.profiles = decoded
            sortProfiles()
        }

        if let data = try? Data(contentsOf: keysURL),
           let decoded = try? decoder.decode([SSHKeyRecord].self, from: data) {
            self.sshKeys = decoded.sorted { $0.createdAt > $1.createdAt }
        }
    }

    private func saveProfiles() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateDecodingStrategy = .iso8601
        if let data = try? encoder.encode(profiles) {
            try? data.write(to: profilesURL, options: .atomic)
        }
    }

    private func saveKeys() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateDecodingStrategy = .iso8601
        if let data = try? encoder.encode(sshKeys) {
            try? data.write(to: keysURL, options: .atomic)
        }
    }
}
