import SwiftUI

struct KnownHostsManagerView: View {
    @ObservedObject var knownHostsStore: KnownHostsStore

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        List {
            Section {
                if knownHostsStore.entries.isEmpty {
                    Text("No trusted SSH host keys stored yet. When you connect to a host for the first time, Shellbound verifies and pins its SHA-256 host key fingerprint here.")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(ChromePalette.secondaryText)
                        .padding(.vertical, 8)
                } else {
                    ForEach(knownHostsStore.entries) { entry in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(entry.hostDisplay)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundColor(ChromePalette.primaryText)
                                Spacer()
                                Text(entry.algorithm)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(ChromePalette.surfaceElevated)
                                    .foregroundColor(ChromePalette.accentEmerald)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }

                            Text(entry.sha256Fingerprint)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(ChromePalette.secondaryText)
                                .textSelection(.enabled)

                            Text("Verified: \(Self.dateFormatter.string(from: entry.lastVerifiedAt))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(ChromePalette.mutedText)
                        }
                        .padding(.vertical, 4)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                knownHostsStore.remove(id: entry.id)
                            } label: {
                                Label("Forget Key", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("Pinned Host Keys (known_hosts)")
            } footer: {
                Text("Host key verification is always enforced. If you rebuild your Kali machine and its host key changes, swipe to remove its old fingerprint here.")
                    .font(.system(size: 11))
                    .foregroundColor(ChromePalette.mutedText)
            }
            .listRowBackground(ChromePalette.surface)
        }
        .scrollContentBackground(.hidden)
        .background(ChromePalette.windowBackground)
        .navigationTitle("Known Hosts")
        .navigationBarTitleDisplayMode(.inline)
    }
}
