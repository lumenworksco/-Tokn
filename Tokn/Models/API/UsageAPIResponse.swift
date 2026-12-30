import Foundation

struct UsageAPIResponse: Decodable {
    let fiveHour: LimitResponse?
    let sevenDay: LimitResponse?

    enum CodingKeys: String, CodingKey {
        case fiveHour = "five_hour"
        case sevenDay = "seven_day"
    }
}

struct LimitResponse: Decodable {
    let utilization: Double?
    let resetsAt: String?

    enum CodingKeys: String, CodingKey {
        case utilization
        case resetsAt = "resets_at"
    }
}

extension UsageAPIResponse {
    // A null utilization means nothing has been used yet. But if neither limit is present the
    // response format changed — fail loudly rather than show a reassuring 0%.
    func toUsageData(now: Date = Date()) throws -> UsageData {
        guard fiveHour != nil || sevenDay != nil else { throw NetworkError.decodingFailed }
        return UsageData(
            sessionUsage: Self.limit(fiveHour),
            weeklyUsage:  Self.limit(sevenDay),
            lastUpdated:  now
        )
    }

    private static func limit(_ r: LimitResponse?) -> UsageLimit {
        UsageLimit(utilization: r?.utilization ?? 0, resetAt: r?.resetsAt.flatMap(parseDate))
    }

    /// Accepts timestamps with or without fractional seconds ("…00.123Z" and "…00Z").
    static func parseDate(_ raw: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: raw) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }
}
