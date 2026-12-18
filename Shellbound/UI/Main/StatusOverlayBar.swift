import SwiftUI

struct StatusOverlayBar: View {
    @ObservedObject var session: TerminalTabSession
    let onOpenTmuxPicker: () -> Void

    var body: some View {
        switch session.connectionState {
        case .connected, .idle:
            EmptyView()

        case .connecting, .reconnecting:
            bannerContainer(accent: ChromePalette.warningAmber) {
                ProgressView()
                    .tint(ChromePalette.warningAmber)
                    .scaleEffect(0.8)
                Text(session.connectionState == .reconnecting
                     ? "Reconnecting to \(session.profile.endpointSummary) & reattaching '\(session.activeTmuxSession)'…"
                     : "Connecting to \(session.profile.endpointSummary)…")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(ChromePalette.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Cancel") {
                    session.disconnectPreservingTmux(userInitiated: true)
                }
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundColor(ChromePalette.secondaryText)
            }

        case .awaitingHostKey:
            bannerContainer(accent: ChromePalette.warningAmber) {
                Image(systemName: "lock.shield")
                    .foregroundColor(ChromePalette.warningAmber)
                Text("Waiting for SSH host key verification for \(session.profile.host)…")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(ChromePalette.primaryText)
                Spacer()
            }

        case .detached:
            bannerContainer(accent: ChromePalette.accentTailscale) {
                Image(systemName: "rectangle.split.2x1")
                    .foregroundColor(ChromePalette.accentTailscale)
                Text("Detached from tmux '\(session.activeTmuxSession)' — session remains live on \(session.profile.host)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(ChromePalette.primaryText)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button("Switch Session", action: onOpenTmuxPicker)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(ChromePalette.surfaceElevated)
                    .foregroundColor(ChromePalette.primaryText)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                Button("Reattach") {
                    session.reconnect()
                }
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(ChromePalette.accentEmerald)
                .foregroundColor(ChromePalette.windowBackground)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

        case .disconnected(let reason):
            bannerContainer(accent: ChromePalette.dangerRed) {
                Image(systemName: "bolt.horizontal.circle.fill")
                    .foregroundColor(ChromePalette.dangerRed)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reason ?? "Disconnected (remote tmux session preserved)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundColor(ChromePalette.primaryText)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("Reconnect") {
                    session.reconnect()
                }
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(ChromePalette.accentEmerald)
                .foregroundColor(ChromePalette.windowBackground)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private func bannerContainer<Content: View>(
        accent: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 10) {
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(ChromePalette.surface.opacity(0.96))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accent.opacity(0.65), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }
}
