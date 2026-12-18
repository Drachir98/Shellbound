import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var settingsStore: SettingsStore
    @ObservedObject var hostProfileStore: HostProfileStore
    @ObservedObject var knownHostsStore: KnownHostsStore
    let keychain: KeychainStore

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // Appearance
                Section("Terminal Appearance") {
                    Picker("Color Theme", selection: $settingsStore.settings.themeID) {
                        ForEach(TerminalTheme.allThemes) { theme in
                            HStack {
                                Text(theme.name)
                                    .font(.system(size: 14, design: .monospaced))
                            }
                            .tag(theme.id)
                        }
                    }

                    // Theme swatch preview
                    themePreviewRow(settingsStore.settings.resolvedTheme)

                    Stepper(
                        "Font Size: \(Int(settingsStore.settings.fontSize)) pt",
                        value: $settingsStore.settings.fontSize,
                        in: 9...28,
                        step: 1
                    )
                    .font(.system(size: 14, design: .monospaced))

                    Picker("Cursor Style", selection: $settingsStore.settings.cursorAppearance) {
                        ForEach(CursorAppearance.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }

                    Toggle("Cursor Blink", isOn: $settingsStore.settings.cursorBlink)
                        .tint(ChromePalette.accentEmerald)
                }
                .listRowBackground(ChromePalette.surface)

                // Hardware Keyboard
                Section("Hardware Keyboard") {
                    NavigationLink {
                        KeybindingEditorView(settingsStore: settingsStore)
                    } label: {
                        HStack {
                            Label("Keybindings & Remapping", systemImage: "keyboard")
                                .font(.system(size: 14, design: .monospaced))
                            Spacer()
                            Text("\(settingsStore.settings.customKeybindings.filter(\.isEnabled).count) active")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                        }
                    }
                }
                .listRowBackground(ChromePalette.surface)

                // Security
                Section("Security & Credentials") {
                    NavigationLink {
                        SSHKeyManagerView(hostProfileStore: hostProfileStore, keychain: keychain)
                    } label: {
                        HStack {
                            Label("SSH Private Keys", systemImage: "key.fill")
                                .font(.system(size: 14, design: .monospaced))
                            Spacer()
                            Text("\(hostProfileStore.sshKeys.count)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                        }
                    }

                    NavigationLink {
                        KnownHostsManagerView(knownHostsStore: knownHostsStore)
                    } label: {
                        HStack {
                            Label("Known Hosts (Host Key Pins)", systemImage: "lock.shield")
                                .font(.system(size: 14, design: .monospaced))
                            Spacer()
                            Text("\(knownHostsStore.entries.count)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                        }
                    }
                }
                .listRowBackground(ChromePalette.surface)

                // Connection & honest iPadOS lifecycle
                Section {
                    Stepper(
                        "TCP Keepalive Idle: \(settingsStore.settings.keepaliveIntervalSeconds)s",
                        value: $settingsStore.settings.keepaliveIntervalSeconds,
                        in: 0...120,
                        step: 5
                    )
                    .font(.system(size: 14, design: .monospaced))

                    Toggle("Auto-reconnect & reattach tmux on foreground", isOn: $settingsStore.settings.autoReconnectOnForeground)
                        .tint(ChromePalette.accentEmerald)

                    Toggle("Request brief OS background grace period (~25s)", isOn: $settingsStore.settings.requestBriefBackgroundGracePeriod)
                        .tint(ChromePalette.accentEmerald)

                    VStack(alignment: .leading, spacing: 6) {
                        Label("How Persistence Works on iPadOS", systemImage: "info.circle")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(ChromePalette.accentTailscale)
                        Text("iPadOS does not permit indefinite background execution for SSH sockets. After ~25–30 seconds in the background, iPadOS suspends the network connection. Shellbound never kills your remote tmux sessions — when you return to the app, it automatically reconnects over LAN or Tailscale and reattaches to your live tmux session on Kali Linux.")
                            .font(.system(size: 12))
                            .foregroundColor(ChromePalette.secondaryText)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Connection & Background Lifecycle")
                }
                .listRowBackground(ChromePalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(ChromePalette.windowBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func themePreviewRow(_ theme: TerminalTheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text("kali@rig")
                    .foregroundColor(Color(theme.ansiPalette[2].uiColor))
                Text(":")
                    .foregroundColor(Color(theme.foreground.uiColor))
                Text("~/work")
                    .foregroundColor(Color(theme.ansiPalette[4].uiColor))
                Text("$ tmux attach -t main")
                    .foregroundColor(Color(theme.foreground.uiColor))
                Spacer()
                Rectangle()
                    .fill(Color(theme.cursor.uiColor))
                    .frame(width: 8, height: 14)
            }
            .font(.system(size: 12, design: .monospaced))

            HStack(spacing: 4) {
                ForEach(0..<8, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(theme.ansiPalette[idx].uiColor))
                        .frame(height: 8)
                }
            }
        }
        .padding(10)
        .background(Color(theme.background.uiColor))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(ChromePalette.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
