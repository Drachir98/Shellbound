import SwiftUI

struct WorkspaceView: View {
    @ObservedObject var container: AppContainer
    @ObservedObject var workspace: WorkspaceManager
    @ObservedObject var hostProfileStore: HostProfileStore
    @ObservedObject var settingsStore: SettingsStore

    @Binding var showHostManager: Bool
    @Binding var showTmuxPicker: Bool
    @Binding var showSettings: Bool

    @State private var showNewHostEditor = false

    var body: some View {
        VStack(spacing: 0) {
            TabBarView(
                workspace: workspace,
                onOpenHosts: { showHostManager = true },
                onOpenTmuxPicker: {
                    if workspace.activeTab != nil {
                        showTmuxPicker = true
                    }
                },
                onReconnectActive: {
                    workspace.activeTab?.reconnect()
                },
                onOpenSettings: { showSettings = true }
            )

            ZStack(alignment: .bottom) {
                if let activeTab = workspace.activeTab {
                    ActiveTabTerminalHostView(
                        session: activeTab,
                        settings: settingsStore.settings,
                        isAnyParentModalOpen: isAnyModalOpen,
                        onOpenTmuxPicker: { showTmuxPicker = true }
                    )
                } else {
                    emptyLauncherView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(settingsStore.settings.resolvedTheme.background.uiColor))
        }
        .background(ChromePalette.windowBackground)
        .onChange(of: settingsStore.settings) { _, newSettings in
            workspace.applySettingsToAllTabs(newSettings)
        }
        .sheet(isPresented: $showHostManager) {
            HostManagerSheet(
                hostProfileStore: hostProfileStore,
                keychain: container.keychain,
                onConnect: { profile in
                    showHostManager = false
                    workspace.openTab(for: profile)
                }
            )
        }
        .sheet(isPresented: $showNewHostEditor) {
            HostEditorSheet(
                existingProfile: nil,
                hostProfileStore: hostProfileStore,
                keychain: container.keychain,
                onSavedAndConnect: { profile in
                    showNewHostEditor = false
                    workspace.openTab(for: profile)
                }
            )
        }
        .sheet(isPresented: $showTmuxPicker) {
            if let activeTab = workspace.activeTab {
                TmuxSessionPickerSheet(
                    session: activeTab,
                    onOpenInNewTab: { sessionName in
                        showTmuxPicker = false
                        workspace.openTab(for: activeTab.profile, tmuxSessionOverride: sessionName)
                    }
                )
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(
                settingsStore: settingsStore,
                hostProfileStore: hostProfileStore,
                knownHostsStore: container.knownHostsStore,
                keychain: container.keychain
            )
        }
    }

    private var isAnyModalOpen: Bool {
        showHostManager || showNewHostEditor || showTmuxPicker || showSettings
    }

    private var emptyLauncherView: some View {
        ScrollView {
            VStack(spacing: 26) {
                VStack(spacing: 10) {
                    Image(systemName: "terminal.fill")
                        .font(.system(size: 46))
                        .foregroundColor(ChromePalette.accentEmerald)

                    Text("Shellbound")
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundColor(ChromePalette.primaryText)

                    Text("Native iPadOS SSH + persistent tmux client for Kali Linux over LAN & Tailscale")
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundColor(ChromePalette.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 44)

                if hostProfileStore.profiles.isEmpty {
                    VStack(spacing: 14) {
                        Text("No hosts configured yet.")
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundColor(ChromePalette.secondaryText)

                        Button {
                            showNewHostEditor = true
                        } label: {
                            Label("Add Kali Linux Host", systemImage: "plus.circle.fill")
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(ChromePalette.accentEmerald)
                                .foregroundColor(ChromePalette.windowBackground)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(24)
                    .frame(maxWidth: 520)
                    .background(ChromePalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(ChromePalette.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("QUICK CONNECT")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .tracking(1.1)
                                .foregroundColor(ChromePalette.secondaryText)
                            Spacer()
                            Button {
                                showNewHostEditor = true
                            } label: {
                                Label("New Host", systemImage: "plus")
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(ChromePalette.accentEmerald)
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(hostProfileStore.profiles) { profile in
                            Button {
                                workspace.openTab(for: profile)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: profile.routeKind.systemImage)
                                        .font(.system(size: 16))
                                        .foregroundColor(profile.routeKind == .tailscale ? ChromePalette.accentTailscale : ChromePalette.accentEmerald)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 8) {
                                            Text(profile.name)
                                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                                .foregroundColor(ChromePalette.primaryText)
                                            Text(profile.routeKind.displayName.uppercased())
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(ChromePalette.surfaceElevated)
                                                .foregroundColor(ChromePalette.secondaryText)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                        Text("\(profile.endpointSummary)  ·  tmux:\(profile.effectiveTmuxSessionName)")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundColor(ChromePalette.secondaryText)
                                    }

                                    Spacer()

                                    Image(systemName: "arrow.right.circle.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(ChromePalette.accentEmerald)
                                }
                                .padding(14)
                                .background(ChromePalette.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(ChromePalette.border, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: 620)
                }

                // Hardware keyboard cheat sheet
                VStack(alignment: .leading, spacing: 8) {
                    Text("HARDWARE KEYBOARD SHORTCUTS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(1.1)
                        .foregroundColor(ChromePalette.secondaryText)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                        shortcutRow("Cmd + T", "New tab / Hosts")
                        shortcutRow("Cmd + W", "Close tab (keeps tmux)")
                        shortcutRow("Cmd + K", "Switch tmux session")
                        shortcutRow("Cmd + R", "Reconnect / Reattach")
                        shortcutRow("Cmd + 1–9", "Jump to tab")
                        shortcutRow("Cmd + ,", "Settings & Keybinds")
                    }
                }
                .padding(16)
                .frame(maxWidth: 620)
                .background(ChromePalette.surface.opacity(0.75))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(ChromePalette.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ChromePalette.windowBackground)
    }

    private func shortcutRow(_ keys: String, _ label: String) -> some View {
        HStack(spacing: 8) {
            Text(keys)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(ChromePalette.accentEmerald)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(ChromePalette.windowBackground)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(label)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(ChromePalette.secondaryText)
        }
    }
}

/// Observes the active `TerminalTabSession` directly so published changes like `pendingHostKeyChallenge`
/// and `connectionState` immediately trigger UI updates and the SSH host key verification sheet.
private struct ActiveTabTerminalHostView: View {
    @ObservedObject var session: TerminalTabSession
    let settings: TerminalSettings
    let isAnyParentModalOpen: Bool
    let onOpenTmuxPicker: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            SwiftTermContainerView(
                session: session,
                settings: settings,
                shouldFocus: !isAnyParentModalOpen && session.pendingHostKeyChallenge == nil
            )
            .ignoresSafeArea(.keyboard, edges: .bottom)

            StatusOverlayBar(
                session: session,
                onOpenTmuxPicker: onOpenTmuxPicker
            )
        }
        .sheet(item: hostKeyChallengeBinding) { challenge in
            HostKeyVerificationSheet(challenge: challenge) { decision in
                session.resolveHostKeyChallenge(decision)
            }
        }
    }

    private var hostKeyChallengeBinding: Binding<HostKeyChallenge?> {
        Binding(
            get: { session.pendingHostKeyChallenge },
            set: { newValue in
                if newValue == nil {
                    session.resolveHostKeyChallenge(.reject)
                }
            }
        )
    }
}
