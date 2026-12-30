import Foundation

struct UsageLimit: Equatable, Sendable {
    let utilization: Double
    /// nil when the API reports no active window (nothing used since the last reset).
    let resetAt: Date?

    var status: UsageStatus {
        switch utilization {
        case 0..<50: return .safe
        case 50..<80: return .warning
        default:     return .critical
        }
    }

    var isExceeded: Bool { utilization >= 100 }

    static let sessionWindow: TimeInterval = 5 * 3600
    static let weeklyWindow:  TimeInterval = 7 * 86400

    /// How far through its window this limit is, 0…1 — 0.5 is halfway through a 5 h session.
    /// Using more than this fraction of the limit means you're ahead of an even pace.
    func elapsedFraction(windowLength: TimeInterval, now: Date = Date()) -> Double? {
        guard let resetAt, windowLength > 0 else { return nil }
        return min(1, max(0, 1 - resetAt.timeIntervalSince(now) / windowLength))
    }

    /// True once the reported reset time has passed — the numbers belong to an old window.
    func hasReset(now: Date = Date()) -> Bool {
        resetAt.map { $0 <= now } ?? false
    }

    /// Exact countdown for the card footer: "resets in 2h 14m", "resets in 3d 4h".
    func countdownDescription(now: Date = Date()) -> String {
        guard let resetAt else { return "window starts with your next message" }
        let remaining = resetAt.timeIntervalSince(now)
        guard remaining > 0 else { return "resets now" }
        let totalMin = Int(ceil(remaining / 60))
        let d = totalMin / 1440, h = (totalMin % 1440) / 60, m = totalMin % 60
        if d > 0 { return h == 0 ? "resets in \(d)d" : "resets in \(d)d \(h)h" }
        if h > 0 { return m == 0 ? "resets in \(h)h" : "resets in \(h)h \(m)m" }
        return "resets in \(m)m"
    }

    /// Wall-clock reset time: "16:30" within the next 20 h, "Mon 09:00" further out.
    func resetClockDescription(now: Date = Date()) -> String? {
        guard let resetAt, resetAt > now else { return nil }
        let style: Date.FormatStyle = resetAt.timeIntervalSince(now) < 20 * 3600
            ? .dateTime.hour().minute()
            : .dateTime.weekday(.abbreviated).hour().minute()
        return resetAt.formatted(style)
    }
}
