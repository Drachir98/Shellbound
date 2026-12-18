import SwiftUI

struct HostManagerSheet: View {
    @ObservedObject var hostProfileStore: HostProfileStore
    let keychain: KeychainStore
    let onConnect: (HostProfile) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var editingProfile: HostProfile?
    @State private var showCreateHost = false
    @State private var routeFilter: NetworkRouteKind? = nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Route Filter", selection: $routeFilter) {
                        Text("All").tag(NetworkRouteKind?.none)
                        ForEach(NetworkRouteKind.allCases) { kind in
                            Text(kind.displayName).tag(NetworkRouteKind?.some(kind))
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                if filteredProfiles.isEmpty {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "server.rack")
                                .font(.system(size: 32))
                                .foregroundColor(ChromePalette.mutedText)
                            Text(hostProfileStore.profiles.isEmpty
                                 ? "No saved SSH hosts yet."
                                 : "No hosts matching the selected network filter.")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                            Button {
                                showCreateHost = true
                            } label: {
                                Label("Add Kali Host", systemImage: "plus")
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(ChromePalette.accentEmerald)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                    .listRowBackground(ChromePalette.surface)
                } else {
                    Section("Saved Hosts") {
                        ForEach(filteredProfiles) { profile in
                            HStack(spacing: 12) {
                                Button {
                                    onConnect(profile)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: profile.routeKind.systemImage)
                                            .font(.system(size: 16))
                                            .foregroundColor(routeColor(profile.routeKind))
                                            .frame(width: 26)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(profile.name)
                                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                                    .foregroundColor(ChromePalette.primaryText)

                                                Text(profile.routeKind.displayName.uppercased())
                                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 2)
                                                    .background(routeColor(profile.routeKind).opacity(0.18))
                                                    .foregroundColor(routeColor(profile.routeKind))
                                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                            }

                                            Text(profile.endpointSummary)
                                                .font(.system(size: 12, design: .monospaced))
                                                .foregroundColor(ChromePalette.secondaryText)

                                            HStack(spacing: 10) {
                                                Label(
                                                    profile.useTmux ? "tmux: \(profile.effectiveTmuxSessionName)" : "plain shell",
                                                    systemImage: "rectangle.split.2x1"
                                                )
                                                Label(profile.authMode.displayName, systemImage: "key")
                                            }
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(ChromePalette.mutedText)
                                        }

                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    editingProfile = profile
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 14))
                                        .foregroundColor(ChromePalette.secondaryText)
                                        .padding(8)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    hostProfileStore.deleteProfile(id: profile.id, keychain: keychain)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listRowBackground(ChromePalette.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(ChromePalette.windowBackground)
            .navigationTitle("SSH Hosts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showCreateHost = true
                    } label: {
                        Label("Add Host", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showCreateHost) {
                HostEditorSheet(
                    existingProfile: nil,
                    hostProfileStore: hostProfileStore,
                    keychain: keychain,
                    onSavedAndConnect: { profile in
                        showCreateHost = false
                        onConnect(profile)
                    }
                )
            }
            .sheet(item: $editingProfile) { profile in
                HostEditorSheet(
                    existingProfile: profile,
                    hostProfileStore: hostProfileStore,
                    keychain: keychain,
                    onSavedAndConnect: { updated in
                        editingProfile = nil
                        onConnect(updated)
                    }
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    private var filteredProfiles: [HostProfile] {
        guard let routeFilter else { return hostProfileStore.profiles }
        return hostProfileStore.profiles.filter { $0.routeKind == routeFilter }
    }

    private func routeColor(_ kind: NetworkRouteKind) -> Color {
        switch kind {
        case .lan: return ChromePalette.accentEmerald
        case .tailscale: return ChromePalette.accentTailscale
        case .custom: return ChromePalette.secondaryText
        }
    }
}
