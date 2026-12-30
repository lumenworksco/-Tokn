import SwiftUI

enum UsageStatus: Int, Comparable, Sendable {
    case safe
    case warning
    case critical

    var color: Color {
        switch self {
        case .safe:     return Color(red: 0.22, green: 1.00, blue: 0.42)
        case .warning:  return Color(red: 1.00, green: 0.62, blue: 0.04)
        case .critical: return Color(red: 1.00, green: 0.27, blue: 0.23)
        }
    }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Darker variants that stay legible on a light menu bar.
    var lightBackgroundColor: Color {
        switch self {
        case .safe:     return Color(red: 0.05, green: 0.55, blue: 0.20)
        case .warning:  return Color(red: 0.80, green: 0.42, blue: 0.00)
        case .critical: return Color(red: 0.85, green: 0.12, blue: 0.10)
        }
    }

    var label: String {
        switch self {
        case .safe:     return "Safe"
        case .warning:  return "Warning"
        case .critical: return "Critical"
        }
    }
}
