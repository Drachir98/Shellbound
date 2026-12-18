import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SSHKeyManagerView: View {
    @ObservedObject var hostProfileStore: HostProfileStore
    let keychain: KeychainStore

    @State private var showGenerateSheet = false
    @State private var showImportSheet = false
    @State private var copiedKeyID: UUID?

    var body: some View {
        List {
            Section {
                Button {
                    showGenerateSheet = true
                } label: {
                    Label("Generate New Ed25519 Keypair", systemImage: "key.radiowaves.forward.fill")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundColor(ChromePalette.accentEmerald)
                }

                Button {
                    showImportSheet = true
                } label: {
                    Label("Import OpenSSH Private Key", systemImage: "square.and.arrow.down")
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundColor(ChromePalette.primaryText)
                }
            } header: {
                Text("Add SSH Key")
            } footer: {
                Text("Supports Ed25519 and ECDSA (P-256/P-384/P-521) OpenSSH keys, including bcrypt passphrase-encrypted keys. Private key material is stored exclusively in iPadOS Keychain.")
                    .font(.system(size: 11))
                    .foregroundColor(ChromePalette.mutedText)
            }
            .listRowBackground(ChromePalette.surface)

            Section("Stored Keys") {
                if hostProfileStore.sshKeys.isEmpty {
                    Text("No SSH keys yet. Generate an Ed25519 key above and copy its public key to ~/.ssh/authorized_keys on Kali.")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(ChromePalette.secondaryText)
                        .padding(.vertical, 8)
                } else {
                    ForEach(hostProfileStore.sshKeys) { record in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(record.label)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundColor(ChromePalette.primaryText)
                                Spacer()
                                Text(record.algorithm)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(ChromePalette.surfaceElevated)
                                    .foregroundColor(ChromePalette.accentEmerald)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }

                            Text(record.fingerprintSHA256)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                                .textSelection(.enabled)

                            HStack(spacing: 12) {
                                Button {
                                    UIPasteboard.general.string = record.publicKeyOpenSSH
                                    copiedKeyID = record.id
                                } label: {
                                    Label(
                                        copiedKeyID == record.id ? "Copied Public Key" : "Copy Public Key",
                                        systemImage: copiedKeyID == record.id ? "checkmark" : "doc.on.doc"
                                    )
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                }
                                .buttonStyle(.bordered)
                                .tint(ChromePalette.accentEmerald)

                                Button {
                                    let oneLiner = "mkdir -p ~/.ssh && chmod 700 ~/.ssh && printf '%s\\n' \(TmuxCommandBuilder.posixQuote(record.publicKeyOpenSSH)) >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
                                    UIPasteboard.general.string = oneLiner
                                    copiedKeyID = record.id
                                } label: {
                                    Label("Copy Kali Install Cmd", systemImage: "terminal")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                }
                                .buttonStyle(.bordered)
                                .tint(ChromePalette.accentTailscale)
                            }
                            .padding(.top, 2)
                        }
                        .padding(.vertical, 6)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                hostProfileStore.deleteSSHKey(id: record.id, keychain: keychain)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .listRowBackground(ChromePalette.surface)
        }
        .scrollContentBackground(.hidden)
        .background(ChromePalette.windowBackground)
        .navigationTitle("SSH Keys")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showGenerateSheet) {
            GenerateSSHKeySheet(hostProfileStore: hostProfileStore, keychain: keychain)
        }
        .sheet(isPresented: $showImportSheet) {
            ImportSSHKeySheet(hostProfileStore: hostProfileStore, keychain: keychain)
        }
    }
}

private struct GenerateSSHKeySheet: View {
    @ObservedObject var hostProfileStore: HostProfileStore
    let keychain: KeychainStore

    @Environment(\.dismiss) private var dismiss
    @State private var label = "iPad Kali Key"
    @State private var comment = "shellbound@ipad"
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(ChromePalette.dangerRed)
                    }
                    .listRowBackground(ChromePalette.dangerRed.opacity(0.12))
                }

                Section("Ed25519 Key Details") {
                    TextField("Key Label", text: $label)
                        .font(.system(size: 14, design: .monospaced))
                    TextField("Public Key Comment", text: $comment)
                        .font(.system(size: 14, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Button {
                        generateAndSave()
                    } label: {
                        Text("Generate Ed25519 Keypair")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .foregroundColor(ChromePalette.accentEmerald)
                }
                .listRowBackground(ChromePalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(ChromePalette.windowBackground)
            .navigationTitle("Generate Ed25519 Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func generateAndSave() {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLabel.isEmpty else {
            errorMessage = "Please provide a label for this key."
            return
        }

        let pair = OpenSSHKeyParser.generateEd25519Keypair(comment: comment)
        let id = UUID()
        do {
            try keychain.savePrivateKeyPEM(pair.privateKeyPEM, forKeyID: id)
            let record = SSHKeyRecord(
                id: id,
                label: trimmedLabel,
                algorithm: pair.algorithm,
                publicKeyOpenSSH: pair.openSSHPublicKey,
                fingerprintSHA256: pair.sha256Fingerprint,
                hasPassphrase: false
            )
            hostProfileStore.addSSHKey(record)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ImportSSHKeySheet: View {
    @ObservedObject var hostProfileStore: HostProfileStore
    let keychain: KeychainStore

    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var pemText = ""
    @State private var passphrase = ""
    @State private var showFileImporter = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(ChromePalette.dangerRed)
                    }
                    .listRowBackground(ChromePalette.dangerRed.opacity(0.12))
                }

                Section("Key Metadata") {
                    TextField("Label (e.g. Kali Ed25519)", text: $label)
                        .font(.system(size: 14, design: .monospaced))

                    SecureField("Passphrase (leave empty if unencrypted)", text: $passphrase)
                        .font(.system(size: 14, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Load Private Key File from Files…", systemImage: "folder")
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundColor(ChromePalette.accentTailscale)
                    }

                    TextEditor(text: $pemText)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(minHeight: 180)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("OpenSSH Private Key (-----BEGIN OPENSSH PRIVATE KEY-----)")
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Button {
                        validateAndImport()
                    } label: {
                        Text("Validate & Save to Keychain")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .foregroundColor(ChromePalette.accentEmerald)
                }
                .listRowBackground(ChromePalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(ChromePalette.windowBackground)
            .navigationTitle("Import SSH Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.data, .plainText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let content = try? String(contentsOf: url, encoding: .utf8) {
                        pemText = content
                        if label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            label = url.lastPathComponent
                        }
                    } else {
                        errorMessage = "Could not read UTF-8 text from selected file."
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func validateAndImport() {
        errorMessage = nil
        let trimmedPEM = pemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPEM.isEmpty else {
            errorMessage = "Paste or select an OpenSSH private key first."
            return
        }

        do {
            let parsed = try OpenSSHKeyParser.parsePrivateKey(
                pem: trimmedPEM,
                passphrase: passphrase.isEmpty ? nil : passphrase
            )
            let id = UUID()
            try keychain.savePrivateKeyPEM(trimmedPEM, forKeyID: id)
            if !passphrase.isEmpty {
                try keychain.saveKeyPassphrase(passphrase, forKeyID: id)
            }

            let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
            let effectiveLabel = trimmedLabel.isEmpty
                ? (parsed.comment.isEmpty ? parsed.algorithm : parsed.comment)
                : trimmedLabel

            let record = SSHKeyRecord(
                id: id,
                label: effectiveLabel,
                algorithm: parsed.algorithm,
                publicKeyOpenSSH: parsed.openSSHPublicKey,
                fingerprintSHA256: parsed.sha256Fingerprint,
                hasPassphrase: parsed.isEncrypted
            )
            hostProfileStore.addSSHKey(record)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
