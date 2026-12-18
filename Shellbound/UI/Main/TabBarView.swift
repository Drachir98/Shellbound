import SwiftUI

struct TabBarView: View {
    @ObservedObject var workspace: WorkspaceManager
    let onOpenHosts: () -> Void
    let onOpenTmuxPicker: () -> Void
    let onReconnectActive: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            // Brand emblem
            HStack(spacing: 6) {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ChromePalette.accentEmerald)
                Text("SHELLBOUND")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundColor(ChromePalette.secondaryText)
            }
            .padding(.horizontal, 12)

            Rectangle()
                .fill(ChromePalette.border)
                .frame(width: 1, height: 22)

            // Scrollable tab strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(workspace.tabs) { tab in
                        TabItemPill(
                            session: tab,
                            isActive: workspace.activeTab?.id == tab.id,
                            onSelect: { workspace.selectTab(id: tab.id) },
                            onClose: { workspace.closeTab(id: tab.id) }
                        )
                    }

                    Button(action: onOpenHosts) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(ChromePalette.secondaryText)
                            .frame(width: 28, height: 28)
                            .background(ChromePalette.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("New SSH Tab (Cmd+T)")
                    .padding(.leading, 4)
                }
                .padding(.horizontal, 8)
            }

            Rectangle()
                .fill(ChromePalette.border)
                .frame(width: 1, height: 22)

            // Compact right-hand actions
            HStack(spacing: 6) {
                if let activeTab = workspace.activeTab {
                    Button(action: onOpenTmuxPicker) {
                        HStack(spacing: 5) {
                            Image(systemName: "rectangle.split.2x1")
                                .font(.system(size: 12, weight: .semibold))
                            Text(activeTab.profile.useTmux ? activeTab.activeTmuxSession : "tmux")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundColor(ChromePalette.primaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(ChromePalette.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(ChromePalette.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Switch or Create Remote tmux Session (Cmd+K)")

                    Button(action: onReconnectActive) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(ChromePalette.secondaryText)
                            .frame(width: 28, height: 28)
                            .background(ChromePalette.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("Reconnect & Reattach (Cmd+R)")
                }

                Button(action: onOpenHosts) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(ChromePalette.secondaryText)
                        .frame(width: 28, height: 28)
                        .background(ChromePalette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Hosts (Cmd+T)")

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(ChromePalette.secondaryText)
                        .frame(width: 28, height: 28)
                        .background(ChromePalette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Settings (Cmd+,)")
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 42)
        .background(ChromePalette.barBackground)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(ChromePalette.border)
                .frame(height: 1)
        }
    }
}

private struct TabItemPill: View {
    @ObservedObject var session: TerminalTabSession
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)

            Image(systemName: session.profile.routeKind.systemImage)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(routeColor)

            Text(session.tabDisplayTitle)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular, design: .monospaced))
                .foregroundColor(isActive ? ChromePalette.primaryText : ChromePalette.secondaryText)
                .lineLimit(1)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(ChromePalette.mutedText)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close tab locally (keeps remote tmux running)")
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 30)
        .background(isActive ? ChromePalette.surfaceElevated : ChromePalette.surface.opacity(0.65))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isActive ? ChromePalette.accentEmerald.opacity(0.55) : ChromePalette.border.opacity(0.7), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }

    private var statusColor: Color {
        switch session.connectionState {
        case .connected: return ChromePalette.accentEmerald
        case .connecting, .reconnecting, .awaitingHostKey: return ChromePalette.warningAmber
        case .detached: return ChromePalette.accentTailscale
        case .disconnected, .idle: return ChromePalette.dangerRed
        }
    }

    private var routeColor: Color {
        switch session.profile.routeKind {
        case .lan: return ChromePalette.accentEmerald.opacity(0.85)
        case .tailscale: return ChromePalette.accentTailscale
        case .custom: return ChromePalette.secondaryText
        }
    }
}
