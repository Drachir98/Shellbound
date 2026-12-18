import SwiftUI

struct TmuxSessionPickerSheet: View {
    @ObservedObject var session: TerminalTabSession
    let onOpenInNewTab: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var sessions: [TmuxSessionInfo] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var newSessionName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Create or Attach Named Session") {
                    HStack(spacing: 10) {
                        TextField("Session name (e.g. recon, dev, notes)", text: $newSessionName)
                            .font(.system(size: 14, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button("Attach Here") {
                            let target = TmuxCommandBuilder.sanitizeSessionName(newSessionName)
                            session.switchTmuxSession(to: target)
                            dismiss()
                        }
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .buttonStyle(.borderedProminent)
                        .tint(ChromePalette.accentEmerald)
                        .disabled(newSessionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button("New Tab") {
                            let target = TmuxCommandBuilder.sanitizeSessionName(newSessionName)
                            onOpenInNewTab(target)
                        }
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .buttonStyle(.bordered)
                        .disabled(newSessionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .listRowBackground(ChromePalette.surface)

                Section {
                    if isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                                .tint(ChromePalette.accentEmerald)
                            Text("Querying tmux sessions on \(session.profile.host)…")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                        }
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(ChromePalette.dangerRed)
                    } else if sessions.isEmpty {
                        Text("No active tmux sessions found yet on \(session.profile.host). Creating one above will start the tmux server automatically.")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(ChromePalette.secondaryText)
                    } else {
                        ForEach(sessions) { info in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(info.name)
                                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                            .foregroundColor(ChromePalette.primaryText)

                                        if info.name == session.activeTmuxSession {
                                            Text("CURRENT")
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 2)
                                                .background(ChromePalette.accentEmerald.opacity(0.2))
                                                .foregroundColor(ChromePalette.accentEmerald)
                                                .clipShape(RoundedRectangle(cornerRadius: 4))
                                        }
                                    }

                                    Text(info.summaryLabel)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(ChromePalette.secondaryText)
                                }

                                Spacer()

                                Button("Switch") {
                                    session.switchTmuxSession(to: info.name)
                                    dismiss()
                                }
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .buttonStyle(.borderedProminent)
                                .tint(ChromePalette.accentEmerald)

                                Button("New Tab") {
                                    onOpenInNewTab(info.name)
                                }
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .buttonStyle(.bordered)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } header: {
                    HStack {
                        Text("Live Remote tmux Sessions (\(session.profile.name))")
                        Spacer()
                        Button {
                            Task { await reloadSessions() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                } footer: {
                    Text("Switching sessions detaches your previous tmux client without killing the old session.")
                        .font(.system(size: 11))
                        .foregroundColor(ChromePalette.mutedText)
                }
                .listRowBackground(ChromePalette.surface)
            }
            .scrollContentBackground(.hidden)
            .background(ChromePalette.windowBackground)
            .navigationTitle("tmux Sessions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                await reloadSessions()
            }
        }
        .preferredColorScheme(.dark)
    }

    private func reloadSessions() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            sessions = try await session.fetchRemoteTmuxSessions()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
