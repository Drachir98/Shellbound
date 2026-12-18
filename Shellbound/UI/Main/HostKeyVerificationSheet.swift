import SwiftUI

struct HostKeyVerificationSheet: View {
    let challenge: HostKeyChallenge
    let onDecision: (HostKeyDecision) -> Void

    @State private var confirmReplace = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerBanner

                    VStack(alignment: .leading, spacing: 10) {
                        labeledMonoRow(title: "HOST", value: challenge.presented.hostDisplay)
                        labeledMonoRow(title: "KEY ALGORITHM", value: challenge.presented.algorithm)

                        if let existing = challenge.existingEntry {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("EXPECTED FINGERPRINT (PINNED)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(ChromePalette.accentEmerald)
                                Text(existing.sha256Fingerprint)
                                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                    .foregroundColor(ChromePalette.primaryText)
                                    .textSelection(.enabled)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(ChromePalette.windowBackground)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(challenge.isMismatch ? "PRESENTED FINGERPRINT (MISMATCH)" : "PRESENTED SHA-256 FINGERPRINT")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundColor(challenge.isMismatch ? ChromePalette.dangerRed : ChromePalette.warningAmber)
                            Text(challenge.presented.sha256Fingerprint)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundColor(ChromePalette.primaryText)
                                .textSelection(.enabled)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(ChromePalette.windowBackground)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(
                                            (challenge.isMismatch ? ChromePalette.dangerRed : ChromePalette.border).opacity(0.8),
                                            lineWidth: 1
                                        )
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(14)
                    .background(ChromePalette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    // Verification tip for Kali Linux
                    VStack(alignment: .leading, spacing: 6) {
                        Text("HOW TO VERIFY ON KALI LINUX")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(ChromePalette.secondaryText)
                        Text("Run this command locally on your Kali machine and compare the SHA256 fingerprint:")
                            .font(.system(size: 13))
                            .foregroundColor(ChromePalette.secondaryText)
                        Text("ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(ChromePalette.accentEmerald)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ChromePalette.windowBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(14)
                    .background(ChromePalette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    if challenge.isMismatch {
                        Toggle(isOn: $confirmReplace) {
                            Text("I intentionally reinstalled this host or rotated its SSH host keys and want to replace the pinned key.")
                                .font(.system(size: 13))
                                .foregroundColor(ChromePalette.primaryText)
                        }
                        .tint(ChromePalette.dangerRed)
                        .padding(12)
                        .background(ChromePalette.dangerRed.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    HStack(spacing: 12) {
                        Button(role: .cancel) {
                            onDecision(.reject)
                        } label: {
                            Text(challenge.isMismatch ? "Block Connection" : "Reject")
                                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(ChromePalette.surfaceElevated)
                                .foregroundColor(ChromePalette.primaryText)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        if challenge.isMismatch {
                            Button {
                                onDecision(.replaceAndTrust)
                            } label: {
                                Text("Replace Pinned Key")
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(confirmReplace ? ChromePalette.dangerRed : ChromePalette.dangerRed.opacity(0.3))
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .disabled(!confirmReplace)
                        } else {
                            Button {
                                onDecision(.trustAndSave)
                            } label: {
                                Text("Trust & Save Key")
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(ChromePalette.accentEmerald)
                                    .foregroundColor(ChromePalette.windowBackground)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(ChromePalette.windowBackground)
            .navigationTitle(challenge.isMismatch ? "Host Key Mismatch" : "Verify SSH Host Key")
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled(true)
        .preferredColorScheme(.dark)
    }

    private var headerBanner: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: challenge.isMismatch ? "exclamationmark.shield.fill" : "lock.shield.fill")
                .font(.system(size: 28))
                .foregroundColor(challenge.isMismatch ? ChromePalette.dangerRed : ChromePalette.warningAmber)

            VStack(alignment: .leading, spacing: 4) {
                Text(challenge.isMismatch ? "WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED" : "Unknown SSH Host")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(challenge.isMismatch ? ChromePalette.dangerRed : ChromePalette.warningAmber)
                Text(challenge.isMismatch
                     ? "Someone could be intercepting this connection (MITM attack), or the host's SSH keys were regenerated. Connection is blocked by default."
                     : "The authenticity of '\(challenge.presented.hostDisplay)' cannot be automatically established yet. Verify the fingerprint before trusting.")
                    .font(.system(size: 13))
                    .foregroundColor(ChromePalette.primaryText)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((challenge.isMismatch ? ChromePalette.dangerRed : ChromePalette.warningAmber).opacity(0.12))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke((challenge.isMismatch ? ChromePalette.dangerRed : ChromePalette.warningAmber).opacity(0.5), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func labeledMonoRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(ChromePalette.secondaryText)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(ChromePalette.primaryText)
        }
    }
}
