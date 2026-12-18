import Foundation

enum NetworkRouteKind: String, Codable, CaseIterable, Identifiable {
    case lan
    case tailscale
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .lan: return "LAN"
        case .tailscale: return "Tailscale"
        case .custom: return "Custom"
        }
    }

    var systemImage: String {
        switch self {
        case .lan: return "wifi"
        case .tailscale: return "network.badge.shield.half.filled"
        case .custom: return "globe"
        }
    }

    /// Infer route kind from a hostname or IP address for helpful visual tagging.
    static func infer(from host: String) -> NetworkRouteKind {
        let normalized = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.hasSuffix(".ts.net") || isTailscaleCGNAT(normalized) {
            return .tailscale
        }
        if normalized.hasSuffix(".local") || isPrivateLAN(normalized) {
            return .lan
        }
        return .custom
    }

    /// Tailscale uses Carrier-Grade NAT IPv4 range 100.64.0.0/10 (100.64.x.x - 100.127.x.x)
    /// and fd7a:115c:a1e0::/48 for IPv6.
    private static func isTailscaleCGNAT(_ host: String) -> Bool {
        if host.hasPrefix("fd7a:115c:a1e0:") {
            return true
        }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, octets[0] == 100 else { return false }
        return octets[1] >= 64 && octets[1] <= 127
    }

    private static func isPrivateLAN(_ host: String) -> Bool {
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4 else { return false }
        if octets[0] == 10 { return true }
        if octets[0] == 192 && octets[1] == 168 { return true }
        if octets[0] == 172 && (16...31).contains(octets[1]) { return true }
        return false
    }
}

enum HostAuthMode: String, Codable, CaseIterable, Identifiable {
    case publicKey
    case password
    case publicKeyOrPassword

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .publicKey: return "SSH Key"
        case .password: return "Password"
        case .publicKeyOrPassword: return "SSH Key + Password Fallback"
        }
    }
}

struct HostProfile: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var host: String
    var port: Int
    var username: String
    var routeKind: NetworkRouteKind
    var authMode: HostAuthMode
    var sshKeyID: UUID?
    var useTmux: Bool
    var defaultTmuxSession: String
    var tmuxBinaryPath: String
    var fallbackToPlainShellIfTmuxMissing: Bool
    var connectTimeoutSeconds: Int
    var lastConnectedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        host: String,
        port: Int = 22,
        username: String,
        routeKind: NetworkRouteKind? = nil,
        authMode: HostAuthMode = .publicKey,
        sshKeyID: UUID? = nil,
        useTmux: Bool = true,
        defaultTmuxSession: String = "main",
        tmuxBinaryPath: String = "tmux",
        fallbackToPlainShellIfTmuxMissing: Bool = true,
        connectTimeoutSeconds: Int = 15,
        lastConnectedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.username = username
        self.routeKind = routeKind ?? NetworkRouteKind.infer(from: host)
        self.authMode = authMode
        self.sshKeyID = sshKeyID
        self.useTmux = useTmux
        self.defaultTmuxSession = defaultTmuxSession
        self.tmuxBinaryPath = tmuxBinaryPath
        self.fallbackToPlainShellIfTmuxMissing = fallbackToPlainShellIfTmuxMissing
        self.connectTimeoutSeconds = connectTimeoutSeconds
        self.lastConnectedAt = lastConnectedAt
    }

    var endpointSummary: String {
        port == 22 ? "\(username)@\(host)" : "\(username)@\(host):\(port)"
    }

    var effectiveTmuxSessionName: String {
        let trimmed = defaultTmuxSession.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "main" : trimmed
    }
}
