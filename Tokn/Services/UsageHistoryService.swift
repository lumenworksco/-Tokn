import Foundation

struct UsagePoint: Codable, Sendable {
    let date: Date
    let sessionPct: Double
    let weeklyPct: Double
}

final class UsageHistoryService: @unchecked Sendable {
    private static let legacyKey = "com.tokn.usageHistory"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(for accountId: UUID) -> String { "\(Self.legacyKey).\(accountId.uuidString)" }

    func record(_ data: UsageData, for accountId: UUID) {
        var pts = load(for: accountId)
        pts.append(UsagePoint(
            date: data.lastUpdated,
            sessionPct: data.sessionUsage.utilization,
            weeklyPct:  data.weeklyUsage.utilization
        ))
        pts = Self.pruned(pts, now: data.lastUpdated)
        if let encoded = try? JSONEncoder().encode(pts) {
            defaults.set(encoded, forKey: key(for: accountId))
        }
    }

    func load(for accountId: UUID) -> [UsagePoint] {
        guard let data = defaults.data(forKey: key(for: accountId)),
              let pts  = try? JSONDecoder().decode([UsagePoint].self, from: data) else {
            return []
        }
        return pts
    }

    func delete(for accountId: UUID) {
        defaults.removeObject(forKey: key(for: accountId))
    }

    /// Moves single-account history onto the account created during migration.
    func migrateLegacy(to accountId: UUID) {
        guard let data = defaults.data(forKey: Self.legacyKey) else { return }
        defaults.set(data, forKey: key(for: accountId))
        defaults.removeObject(forKey: Self.legacyKey)
    }

    static let fullResolution: TimeInterval = 6 * 3600       // burn rate + 5h chart
    static let thinnedBucket:  TimeInterval = 15 * 60        // older points: one per 15 min
    static let retention:      TimeInterval = 8 * 86400      // covers a full weekly window

    /// Keeps every point from the last 6 h, one per 15-min bucket before that, nothing past 8 days.
    /// At a 1-min refresh that's ≤ ~1,100 points per account.
    static func pruned(_ points: [UsagePoint], now: Date) -> [UsagePoint] {
        var result: [UsagePoint] = []
        var lastBucket: Int?
        for p in points.sorted(by: { $0.date < $1.date }) {
            let age = now.timeIntervalSince(p.date)
            guard age <= retention else { continue }
            if age <= fullResolution {
                result.append(p)
                lastBucket = nil
                continue
            }
            let bucket = Int(p.date.timeIntervalSince1970 / thinnedBucket)
            if bucket == lastBucket {
                result[result.count - 1] = p      // keep the latest point in each bucket
            } else {
                result.append(p)
                lastBucket = bucket
            }
        }
        return result
    }
}

// MARK: - Windows & forecast

extension Array where Element == UsagePoint {
    /// Points inside the limit's current window (e.g. the last 5 h before its reset), so a chart
    /// or burn rate never mixes in the previous window. Empty when no window is active.
    func inWindow(of limit: UsageLimit, length: TimeInterval) -> [UsagePoint] {
        guard let resetAt = limit.resetAt else { return [] }
        let start = resetAt.addingTimeInterval(-length)
        return filter { $0.date >= start && $0.date <= resetAt }
    }

    /// "~2h 10m at this pace" — only when the limit would be hit before the window resets.
    func etaDescription(for limit: UsageLimit, pct: KeyPath<UsagePoint, Double>, now: Date = Date()) -> String? {
        guard let rate = burnRatePerHour(pct: pct, now: now), rate >= 1.0 else { return nil }
        let hoursLeft = (100.0 - limit.utilization) / rate
        guard hoursLeft > 0, hoursLeft <= 24 else { return nil }
        // Suppress when the window resets before the limit is hit — would be misleading
        // No known reset time → can't say whether the limit is hit first.
        guard let resetAt = limit.resetAt else { return nil }
        let hoursToReset = Swift.max(0, resetAt.timeIntervalSince(now)) / 3600
        guard hoursLeft < hoursToReset else { return nil }
        if hoursLeft < 1.0 / 60.0 { return "limit imminent" }
        if hoursLeft < 1 { return "~\(Swift.max(1, Int(hoursLeft * 60)))m at this pace" }
        let h = Int(hoursLeft)
        let m = Int((hoursLeft - Double(h)) * 60)
        return m == 0 ? "~\(h)h at this pace" : "~\(h)h \(m)m at this pace"
    }

    /// Least-squares slope (% per hour) over the last 30 min, so momentary bursts don't mislead.
    /// Requires 3+ points spanning ≥5 min.
    func burnRatePerHour(pct: KeyPath<UsagePoint, Double>, now: Date = Date()) -> Double? {
        let recent = filter { now.timeIntervalSince($0.date) <= 30 * 60 }
        guard recent.count >= 3,
              let first = recent.first, let last = recent.last else { return nil }
        let span = last.date.timeIntervalSince(first.date) / 3600
        guard span >= 5.0 / 60.0 else { return nil }  // < 5 min → too noisy
        let xs = recent.map { $0.date.timeIntervalSince(first.date) / 3600 }
        let ys = recent.map { $0[keyPath: pct] }
        let n  = Double(recent.count)
        let sumX  = xs.reduce(0, +)
        let sumY  = ys.reduce(0, +)
        let sumXY = zip(xs, ys).reduce(0.0) { $0 + $1.0 * $1.1 }
        let sumXX = xs.reduce(0.0) { $0 + $1 * $1 }
        let denom = n * sumXX - sumX * sumX
        guard abs(denom) > 1e-9 else { return nil }
        return (n * sumXY - sumX * sumY) / denom
    }
}
