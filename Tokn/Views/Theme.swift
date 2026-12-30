import SwiftUI
import AppKit

/// Shared palette for the popover. The panel is always dark (see MenuBarContentView).
enum Theme {
    static let bg      = Color(red: 0.085, green: 0.085, blue: 0.11)
    static let bgNS    = NSColor(red: 0.085, green: 0.085, blue: 0.11, alpha: 1)
    static let cardBg  = Color(white: 1, opacity: 0.055)
    static let stroke  = Color(white: 1, opacity: 0.08)
    static let div     = Color(white: 1, opacity: 0.07)
    static let accent  = Color(red: 0.55, green: 0.36, blue: 0.96)
    static let red     = Color(red: 1.0, green: 0.27, blue: 0.23)

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Uppercase section caption used in settings and setup.
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Color(white: 0.42))
            .kerning(0.8)
            .textCase(.uppercase)
            .padding(.bottom, 6)
    }
}

struct ThemeDivider: View {
    var body: some View { Theme.div.frame(height: 1) }
}
