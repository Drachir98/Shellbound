import SwiftUI

struct HostEditorSheet: View {
    let existingProfile: HostProfile?
    @ObservedObject var hostProfileStore: HostProfileStore
    let keychain: KeychainStore
    let onSavedAndConnect: (HostProfile) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var host: String
    @State private var portText: String
    @State private var username: String
    @State private var routeKind: NetworkRouteKind
    @State private var routeManuallyChosen: Bool
    @State private var authMode: HostAuthMode
    @State private var selectedSSHKeyID: UUID?
    @State private var passwordInput: String = ""
    @State private var clearSavedPassword: Bool = false
    @State private var hasExistingPassword: Bool = false

    @State private var useTmux: Bool
    @State private var defaultTmuxSession: String
    @State private var tmuxBinaryPath: String
    @State private var fallbackToPlainShell: Bool
    @State private var connectTimeoutSeconds: Int

    @State private var showKeyManager = false
    @State private var validationError: String?

    init(
        existingProfile: HostProfile?,
        hostProfileStore: HostProfileStore,
        keychain: KeychainStore,
        onSavedAndConnect: @escaping (HostProfile) -> Void
    ) {
        self.existingProfile = existingProfile
        self.hostProfileStore = hostProfileStore
        self.keychain = keychain
        self.onSavedAndConnect = onSavedAndConnect

        if let p = existingProfile {
            _name = State(initialValue: p.name)
            _host = State(initialValue: p.host)
            _portText = State(initialValue: String(p.port))
            _username = State(initialValue: p.username)
            _routeKind = State(initialValue: p.routeKind)
            _routeManuallyChosen = State(initialValue: true)
            _authMode = State(initialValue: p.authMode)
            _selectedSSHKeyID = State(initialValue: p.sshKeyID)
            _hasExistingPassword = State(initialValue: keychain.hasPassword(forHostID: p.id))
            _useTmux = State(initialValue: p.useTmux)
            _defaultTmuxSession = State(initialValue: p.defaultTmuxSession)
            _tmuxBinaryPath = State(initialValue: p.tmuxBinaryPath)
            _fallbackToPlainShell = State(initialValue: p.fallbackToPlainShellIfTmuxMissing)
            _connectTimeoutSeconds = State(initialValue: p.connectTimeoutSeconds)
        } else {
            _name = State(initialValue: "")
            _host = State(initialValue: "")
            _portText = State(initialValue: "22")
            _username = State(initialValue: "")
            _routeKind = State(initialValue: .tailscale)
            _routeManuallyChosen = State(initialValue: false)
            _authMode = State(initialValue: .publicKey)
            _selectedSSHKeyID = State(initialValue: hostProfileStore.sshKeys.first?.id)
            _hasExistingPassword = State(initialValue: false)
            _useTmux = State(initialValue: true)
            _defaultTmuxSession = State(initialValue: "main")
            _tmuxBinaryPath = State(initialValue: "tmux")
            _fallbackToPlainShell = State(initialValue: true)
            _connectTimeoutSeconds = State(initialValue: 15)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let validationError {
                    Section {
                        Text(validationError)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(ChromePalette.dangerRed)
                    }
                    .listRowBackground(ChromePalette.dangerRed.opacity(0.12))
                }

                Section("Host & Network (LAN / Tailscale)") {
                    TextField("Display Name (e.g. Kali Rig)", text: $name)
                        .font(.system(size: 14, design: .monospaced))

                    TextField("Hostname or IP (e.g. 100.x.y.z, kali.ts.net, 192.168.1.50)", text: $host)
                        .font(.system(size: 14, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .onChange(of: host) { _, newValue in
                            if !routeManuallyChosen {
                                routeKind = NetworkRouteKind.infer(from: newValue)
                            }
                        }

                    HStack {
                        Text("Port")
                            .font(.system(size: 14, design: .monospaced))
                        Spacer()
                        TextField("22", text: $portText)
                            .font(.system(size: 14, design: .monospaced))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }

                    TextField("SSH Username (e.g. kali)", text: $username)
                        .font(.system(size: 14, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Picker("Network Tag", selection: $routeKind) {
                        ForEach(NetworkRouteKind.allCases) { kind in
                            Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                        }
                    }
                    .onChange(of: routeKind) { _, _ in
                        routeManuallyChosen = true
                    }

                    Stepper("Connect Timeout: \(connectTimeoutSeconds)s", value: $connectTimeoutSeconds, in: 5...60, step: 5)
                        .font(.system(size: 14, design: .monospaced))
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Picker("Authentication", selection: $authMode) {
                        ForEach(HostAuthMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    if authMode == .publicKey || authMode == .publicKeyOrPassword {
                        if hostProfileStore.sshKeys.isEmpty {
                            HStack {
                                Text("No SSH keys stored yet")
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundColor(ChromePalette.secondaryText)
                                Spacer()
                                Button("Generate / Import") {
                                    showKeyManager = true
                                }
                                .foregroundColor(ChromePalette.accentEmerald)
                            }
                        } else {
                            Picker("SSH Key", selection: $selectedSSHKeyID) {
                                Text("None").tag(UUID?.none)
                                ForEach(hostProfileStore.sshKeys) { key in
                                    Text("\(key.label) (\(key.algorithm))").tag(UUID?.some(key.id))
                                }
                            }
                            Button("Manage SSH Keys…") {
                                showKeyManager = true
                            }
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(ChromePalette.accentEmerald)
                        }
                    }

                    if authMode == .password || authMode == .publicKeyOrPassword {
                        SecureField(
                            hasExistingPassword ? "Saved in Keychain (enter new to replace)" : "SSH Password (stored in Keychain)",
                            text: $passwordInput
                        )
                        .font(.system(size: 14, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                        if hasExistingPassword {
                            Toggle("Remove saved password from Keychain", isOn: $clearSavedPassword)
                                .tint(ChromePalette.dangerRed)
                        }
                    }
                } header: {
                    Text("Credentials (iPadOS Keychain)")
                } footer: {
                    Text("Passwords and private keys are stored exclusively in iPadOS Keychain and never written to plain text config files.")
                        .font(.system(size: 11))
                        .foregroundColor(ChromePalette.mutedText)
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Toggle("Auto-attach / create persistent tmux session", isOn: $useTmux)
                        .tint(ChromePalette.accentEmerald)

                    if useTmux {
                        HStack {
                            Text("Session Name")
                                .font(.system(size: 14, design: .monospaced))
                            Spacer()
                            TextField("main", text: $defaultTmuxSession)
                                .font(.system(size: 14, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 180)
                        }

                        HStack {
                            Text("tmux Binary")
                                .font(.system(size: 14, design: .monospaced))
                            Spacer()
                            TextField("tmux", text: $tmuxBinaryPath)
                                .font(.system(size: 14, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 180)
                        }

                        Toggle("Fallback to plain shell if tmux is missing", isOn: $fallbackToPlainShell)
                            .tint(ChromePalette.accentEmerald)
                    }
                } header: {
                    Text("tmux Persistence")
                } footer: {
                    Text("Runs 'tmux new-session -A -s <name>' on connect. Closing a tab or backgrounding Shellbound only drops the SSH transport and never kills your remote tmux session.")
                        .font(.system(size: 11))
                        .foregroundColor(ChromePalette.mutedText)
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    Button {
                        save(andConnect: true)
                    } label: {
                        Text(existingProfile == nil ? "Save & Connect" : "Save Changes & Connect")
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
            .navigationTitle(existingProfile == nil ? "New SSH Host" : "Edit Host")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(andConnect: false)
                    }
                }
            }
            .sheet(isPresented: $showKeyManager) {
                NavigationStack {
                    SSHKeyManagerView(
                        hostProfileStore: hostProfileStore,
                        keychain: keychain
                    )
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                if selectedSSHKeyID == nil {
                                    selectedSSHKeyID = hostProfileStore.sshKeys.first?.id
                                }
                                showKeyManager = false
                            }
                        }
                    }
                }
                .preferredColorScheme(.dark)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save(andConnect: Bool) {
        validationError = nil

        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedHost.isEmpty else {
            validationError = "Please enter a hostname or IP address."
            return
        }
        guard !trimmedUser.isEmpty else {
            validationError = "Please enter an SSH username."
            return
        }
        guard let parsedPort = Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...65535).contains(parsedPort) else {
            validationError = "Port must be a number between 1 and 65535."
            return
        }

        if authMode == .publicKey && selectedSSHKeyID == nil {
            validationError = "Select or generate an SSH key, or switch auth mode to Password."
            return
        }

        let profileID = existingProfile?.id ?? UUID()
        let effectiveName = trimmedName.isEmpty ? trimmedHost : trimmedName
        let sanitizedSession = TmuxCommandBuilder.sanitizeSessionName(defaultTmuxSession)
        let effectiveBinary = tmuxBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "tmux"
            : tmuxBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            if clearSavedPassword {
                try keychain.deletePassword(forHostID: profileID)
            } else if !passwordInput.isEmpty {
                try keychain.savePassword(passwordInput, forHostID: profileID)
            }
        } catch {
            validationError = error.localizedDescription
            return
        }

        let profile = HostProfile(
            id: profileID,
            name: effectiveName,
            host: trimmedHost,
            port: parsedPort,
            username: trimmedUser,
            routeKind: routeKind,
            authMode: authMode,
            sshKeyID: selectedSSHKeyID,
            useTmux: useTmux,
            defaultTmuxSession: sanitizedSession,
            tmuxBinaryPath: effectiveBinary,
            fallbackToPlainShellIfTmuxMissing: fallbackToPlainShell,
            connectTimeoutSeconds: connectTimeoutSeconds,
            lastConnectedAt: existingProfile?.lastConnectedAt
        )

        hostProfileStore.upsertProfile(profile)

        if andConnect {
            onSavedAndConnect(profile)
        } else {
            dismiss()
        }
    }
}
