import Foundation

/// Everything the menu bar label draws, derived from usage + settings.
/// Kept free of SwiftUI so the formatting is unit-testable.
struct MenuBarDisplay: Equatable, Sendable {
    struct Item: Equatable, Sendable {
        let tag: String       // "5h" / "7d"
        let percent: Int      // clamped 0–100
        let status: UsageStatus

        var text: String { "\(percent)%" }
    }

    let items: [Item]
    let style: MenuBarStyle
    let gameOver: Bool
    /// The numbers can't be trusted: the last refresh failed, or a shown window has already reset.
    let isStale: Bool

    init(data: UsageData, limits: MenuBarLimits, style: MenuBarStyle,
         refreshFailed: Bool = false, now: Date = Date()) {
        let session = Item(tag: "5h", limit: data.sessionUsage)
        let weekly  = Item(tag: "7d", limit: data.weeklyUsage)
        let shown: [UsageLimit]
        switch limits {
        case .both:    items = [session, weekly]; shown = [data.sessionUsage, data.weeklyUsage]
        case .session: items = [session];         shown = [data.sessionUsage]
        case .weekly:  items = [weekly];          shown = [data.weeklyUsage]
        }
        self.style = style
        gameOver = data.weeklyUsage.isExceeded && !data.weeklyUsage.hasReset(now: now)
        isStale = refreshFailed || shown.contains { $0.hasReset(now: now) }
    }

    /// Two values stack vertically; tags are only needed then to tell them apart.
    var isStacked: Bool { items.count > 1 }

    /// The dot reflects whichever shown limit is closest to running out.
    var dotStatus: UsageStatus { items.map(\.status).max() ?? .safe }

    var accessibilityLabel: String {
        let suffix = isStale ? " (out of date)" : ""
        if gameOver { return "Claude weekly limit reached" + suffix }
        let names = ["5h": "session", "7d": "weekly"]
        return "Claude usage: " + items
            .map { "\(names[$0.tag] ?? $0.tag) \($0.percent) percent" }
            .joined(separator: ", ") + suffix
    }
}

extension MenuBarDisplay.Item {
    init(tag: String, limit: UsageLimit) {
        self.init(tag: tag,
                  percent: Int(max(0, min(100, limit.utilization))),
                  status: limit.status)
    }
}
