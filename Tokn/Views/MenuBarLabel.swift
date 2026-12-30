import SwiftUI
import AppKit

struct MenuBarLabel: View {
    let appModel: AppModel

    var body: some View {
        Group {
            if let data = appModel.usageData {
                RenderedMenuBarLabel(display: MenuBarDisplay(
                    data: data,
                    limits: appModel.settings.menuBarLimits,
                    style: appModel.settings.menuBarStyle,
                    refreshFailed: appModel.errorMessage != nil
                ))
            } else if appModel.isLoading {
                ProgressView().controlSize(.mini).scaleEffect(0.7)
            } else {
                Image("MenuBarIcon")
            }
        }
    }
}

// macOS strips color from MenuBarExtra labels via template rendering.
// Rendering to a non-template NSImage preserves the colors; because the image is no longer
// a template, it picks light- or dark-bar colors itself from the label's color scheme.
@MainActor
private struct RenderedMenuBarLabel: View {
    let display: MenuBarDisplay
    @Environment(\.colorScheme) private var scheme
    @State private var rendered: NSImage?

    var body: some View {
        Group {
            if let rendered {
                Image(nsImage: rendered)
            } else {
                MenuBarLabelContent(display: display, scheme: scheme)
            }
        }
        .accessibilityLabel(display.accessibilityLabel)
        .onAppear { render() }
        .onChange(of: display) { _, _ in render() }
        .onChange(of: scheme)  { _, _ in render() }
    }

    private func render() {
        rendered = MenuBarLabelContent.image(display: display, scheme: scheme)
    }
}

/// The drawn label. Also used offscreen by `image(display:scheme:)`.
struct MenuBarLabelContent: View {
    let display: MenuBarDisplay
    let scheme: ColorScheme

    var body: some View {
        Group {
            if display.gameOver {
                Text("☠ GAME OVER")
                    .font(Theme.mono(11, .heavy))
                    .foregroundStyle(color(.critical))
            } else if display.isStacked {
                stacked
            } else if let item = display.items.first {
                single(item)
            }
        }
        // Out-of-date numbers stay readable but visibly faded.
        .opacity(display.isStale ? 0.45 : 1)
        .fixedSize()
    }

    // 5h over 7d, small enough to fit both lines in a 22pt menu bar.
    private var stacked: some View {
        HStack(spacing: 4) {
            switch display.style {
            case .dotOnly:
                VStack(spacing: 3) {
                    ForEach(display.items, id: \.tag) { dot($0.status, size: 6) }
                }
            case .dotAndPercent:
                dot(display.dotStatus, size: 7)
                rows
            case .percentOnly:
                rows
            }
        }
    }

    private var rows: some View {
        Grid(alignment: .trailing, horizontalSpacing: 3, verticalSpacing: -2) {
            ForEach(display.items, id: \.tag) { item in
                GridRow {
                    Text(item.tag)
                        .foregroundStyle(tagColor)
                        .gridColumnAlignment(.leading)
                    // Reserve two-digit width so the item doesn't jitter between 9% and 10%.
                    ZStack(alignment: .trailing) {
                        Text("00%").hidden()
                        Text(item.text).foregroundStyle(color(item.status))
                    }
                }
            }
        }
        .font(Theme.mono(9.5, .semibold))
    }

    @ViewBuilder
    private func single(_ item: MenuBarDisplay.Item) -> some View {
        switch display.style {
        case .dotAndPercent:
            HStack(spacing: 4) {
                dot(item.status, size: 7)
                percent(item)
            }
        case .percentOnly:
            percent(item)
        case .dotOnly:
            dot(item.status, size: 8)
        }
    }

    private func percent(_ item: MenuBarDisplay.Item) -> some View {
        Text(item.text)
            .font(Theme.mono(12, .medium))
            .foregroundStyle(color(item.status))
    }

    private func dot(_ status: UsageStatus, size: CGFloat) -> some View {
        Circle().fill(color(status)).frame(width: size, height: size)
    }

    private func color(_ status: UsageStatus) -> Color {
        scheme == .dark ? status.color : status.lightBackgroundColor
    }

    private var tagColor: Color {
        scheme == .dark ? Color(white: 1, opacity: 0.55) : Color(white: 0, opacity: 0.5)
    }

    @MainActor
    static func image(display: MenuBarDisplay, scheme: ColorScheme, scale: CGFloat = 2) -> NSImage? {
        let r = ImageRenderer(content: MenuBarLabelContent(display: display, scheme: scheme))
        r.scale = scale
        guard let cg = r.cgImage else { return nil }
        let img = NSImage(
            cgImage: cg,
            size: NSSize(width: CGFloat(cg.width) / scale, height: CGFloat(cg.height) / scale)
        )
        img.isTemplate = false
        return img
    }
}
