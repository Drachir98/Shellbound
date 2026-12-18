import Foundation

enum TmuxServiceError: LocalizedError {
    case tmuxNotInstalled

    var errorDescription: String? {
        switch self {
        case .tmuxNotInstalled:
            return "tmux is not installed on the remote host. Install it on Kali with: sudo apt update && sudo apt install -y tmux"
        }
    }
}

enum TmuxSessionService {
    static func fetchSessions(
        using engine: SSHConnectionEngine,
        tmuxBinaryPath: String = "tmux"
    ) async throws -> [TmuxSessionInfo] {
        let cmd = TmuxCommandBuilder.listSessionsCommand(tmuxBinaryPath: tmuxBinaryPath)
        let result = try await engine.executeCommand(cmd)
        let trimmed = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed == "__SHELLBOUND_NO_TMUX__" {
            throw TmuxServiceError.tmuxNotInstalled
        }

        guard !trimmed.isEmpty else {
            return []
        }

        var sessions: [TmuxSessionInfo] = []
        for rawLine in trimmed.split(whereSeparator: \.isNewline) {
            let columns = rawLine.split(separator: "\t", omittingEmptySubsequences: false)
            guard columns.count >= 3 else { continue }

            let name = String(columns[0])
            let windows = Int(columns[1]) ?? 1
            let attachedCount = Int(columns[2]) ?? 0
            let createdDate: Date?
            if columns.count >= 4, let epoch = TimeInterval(columns[3]) {
                createdDate = Date(timeIntervalSince1970: epoch)
            } else {
                createdDate = nil
            }

            sessions.append(
                TmuxSessionInfo(
                    name: name,
                    windowCount: windows,
                    isAttached: attachedCount > 0,
                    createdAt: createdDate
                )
            )
        }

        return sessions.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
