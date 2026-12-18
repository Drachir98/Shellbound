import Foundation

struct TmuxSessionInfo: Identifiable, Equatable, Hashable {
    var id: String { name }
    let name: String
    let windowCount: Int
    let isAttached: Bool
    let createdAt: Date?

    var summaryLabel: String {
        let windows = windowCount == 1 ? "1 window" : "\(windowCount) windows"
        let state = isAttached ? "attached" : "detached"
        return "\(windows) • \(state)"
    }
}
