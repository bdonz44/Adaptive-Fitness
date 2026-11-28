import Foundation

/// Your order and visibility for a screen's cards (Home, Progress).
public struct ScreenLayout: Codable, Equatable, Sendable {
    public var order: [String]
    public var hidden: Set<String>

    public init(order: [String], hidden: Set<String> = []) {
        self.order = order
        self.hidden = hidden
    }

    /// A saved layout fitted to the screen's current cards: cards that no longer exist drop out,
    /// new ones go at the end (shown), duplicates are removed.
    public func fitted(to defaults: [String]) -> ScreenLayout {
        var seen = Set<String>()
        var out = order.filter { defaults.contains($0) && seen.insert($0).inserted }
        out += defaults.filter { !seen.contains($0) }
        return ScreenLayout(order: out, hidden: hidden.intersection(defaults))
    }

    public var visible: [String] { order.filter { !hidden.contains($0) } }
}
