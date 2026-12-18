import Foundation

/// Builds safe POSIX shell commands for persistent `tmux` workflows.
/// Never emits `tmux kill-session` or destructive teardown commands on disconnect.
enum TmuxCommandBuilder {
    /// Sanitizes a session name to remove control characters and whitespace edges.
    static func sanitizeSessionName(_ rawName: String) -> String {
        let cleaned = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .filter { char in
                guard let scalar = char.unicodeScalars.first, char.unicodeScalars.count == 1 else {
                    return false
                }
                return scalar.value >= 0x20 && scalar.value != 0x7F && char != ":" && char != "."
            }
        return cleaned.isEmpty ? "main" : cleaned
    }

    /// Single-quote POSIX shell escaping: wraps in `'...'` and replaces `'` with `'\''`.
    static func posixQuote(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "'", with: "'\\''")
        return "'\(escaped)'"
    }

    /// Builds the interactive PTY exec command that attaches to an existing named `tmux` session
    /// or creates it if it does not yet exist (`tmux new-session -A -s <name>`).
    /// Using `exec` replaces the wrapper shell so closing the SSH transport cleanly detaches
    /// the tmux client while leaving the remote tmux server and session running indefinitely.
    static func attachOrCreateCommand(
        sessionName: String,
        tmuxBinaryPath: String = "tmux",
        fallbackToPlainShell: Bool = true
    ) -> String {
        let safeSession = sanitizeSessionName(sessionName)
        let quotedSession = posixQuote(safeSession)

        let binary = tmuxBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBinary = binary.isEmpty ? "tmux" : binary
        let quotedBinary = posixQuote(effectiveBinary)

        let fallbackBranch: String
        if fallbackToPlainShell {
            fallbackBranch = "printf '\\r\\n[Shellbound] tmux not found at %s. Starting standard login shell...\\r\\n' \(quotedBinary); exec \"${SHELL:-/bin/bash}\" -l"
        } else {
            fallbackBranch = "printf '\\r\\n[Shellbound] Error: tmux is not installed on this host (install with: sudo apt install tmux).\\r\\n'; exit 127"
        }

        return "export TERM=xterm-256color COLORTERM=truecolor; if command -v \(quotedBinary) >/dev/null 2>&1; then exec \(quotedBinary) new-session -A -s \(quotedSession); else \(fallbackBranch); fi"
    }

    /// Non-interactive command executed over a multiplexed SSH channel to list live tmux sessions.
    static func listSessionsCommand(tmuxBinaryPath: String = "tmux") -> String {
        let binary = tmuxBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBinary = binary.isEmpty ? "tmux" : binary
        let quotedBinary = posixQuote(effectiveBinary)
        let format = posixQuote("#{session_name}\t#{session_windows}\t#{session_attached}\t#{session_created}")
        return "if command -v \(quotedBinary) >/dev/null 2>&1; then \(quotedBinary) list-sessions -F \(format) 2>/dev/null || true; else echo '__SHELLBOUND_NO_TMUX__'; fi"
    }
}
