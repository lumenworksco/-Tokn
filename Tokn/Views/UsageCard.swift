import SwiftUI

struct UsageCard: View {
    let icon: String
    let title: String
    let limit: UsageLimit
    let windowLength: TimeInterval
    let history: [UsagePoint]
    let pct: KeyPath<UsagePoint, Double>

    // Initialised from limit so the card never starts at 0 on (re-)appear
    @State private var displayed: Double
    @State private var fillFraction: Double
    @State private var showHistory = false
    @State private var showPrecisePct = false

    init(icon: String, title: String, limit: UsageLimit, windowLength: TimeInterval,
         history: [UsagePoint], pct: KeyPath<UsagePoint, Double>) {
        self.icon    = icon
        self.title   = title
        self.limit   = limit
        self.windowLength = windowLength
        self.history = history
        self.pct     = pct
        _displayed    = State(initialValue: limit.utilization)
        _fillFraction = State(initialValue: min(limit.utilization / 100, 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Title row
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(white: 0.42))
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .kerning(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(Color(white: 0.45))
                Spacer()
                statusPill
            }

            // Big number + reset clock time
            HStack(alignment: .firstTextBaseline) {
                Text("\(Int(displayed))%")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(limit.status.color)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.4, dampingFraction: 0.82), value: displayed)
                Spacer()
                if let clock = limit.resetClockDescription() {
                    Text("resets \(clock)")
                        .font(Theme.mono(10))
                        .foregroundStyle(Color(white: 0.42))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)

            // The marker moves with the clock, so the bar re-evaluates with the countdown.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                UsageBar(fraction: fillFraction, color: limit.status.color,
                         elapsed: limit.elapsedFraction(windowLength: windowLength, now: context.date))
            }

            // Sparkline / history chart — tap to toggle between compact and full view
            if history.count >= 3 {
                Group {
                    if showHistory {
                        HistoryChartView(points: history, pct: pct, color: limit.status.color)
                    } else {
                        SparklineView(points: history, pct: pct, color: limit.status.color)
                            .frame(height: 22)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { showHistory.toggle() }
                }
                .help(showHistory ? "Hide history" : "Show history")
                .accessibilityElement()
                .accessibilityLabel("Usage history")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { showHistory.toggle() }
                }
            }

            // Countdown + ETA; re-evaluated every 30 s so it stays live while the popover is open.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(limit.countdownDescription(now: context.date))
                            .foregroundStyle(Color(white: 0.42))
                        Spacer()
                        if let elapsed = limit.elapsedFraction(windowLength: windowLength, now: context.date) {
                            Text("\(Int(elapsed * 100))% through")
                                .foregroundStyle(Color(white: 0.55))
                                .help("How far through this window you are — the line on the bar")
                        }
                    }
                    if let eta = history.etaDescription(for: limit, pct: pct, now: context.date) {
                        Text(eta)
                            .foregroundStyle(limit.status.color.opacity(0.8))
                    }
                }
                .font(Theme.mono(10))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.cardBg)
                .strokeBorder(Theme.stroke, lineWidth: 0.5)
        )
        .onChange(of: limit.utilization) { _, newVal in
            displayed    = newVal
            fillFraction = min(newVal / 100, 1)
        }
    }

    private var accessibilitySummary: String {
        var parts = ["\(title), \(Int(limit.utilization)) percent used", limit.status.label,
                     limit.countdownDescription()]
        if let elapsed = limit.elapsedFraction(windowLength: windowLength) {
            parts.append("\(Int(elapsed * 100)) percent of the window elapsed")
        }
        return parts.joined(separator: ", ")
    }

    // Triple-tap to reveal exact decimal precision
    private var statusPill: some View {
        HStack(spacing: 4) {
            Circle().fill(limit.status.color).frame(width: 5, height: 5)
            Text(showPrecisePct
                ? String(format: "%.1f%%", limit.utilization)
                : limit.status.label.lowercased())
                .font(Theme.mono(9, .medium))
                .foregroundStyle(limit.status.color.opacity(0.85))
                .contentTransition(.numericText())
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: showPrecisePct)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(limit.status.color.opacity(0.1)))
        .onTapGesture(count: 3) {
            guard !showPrecisePct else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) { showPrecisePct = true }
            Task {
                try? await Task.sleep(for: .seconds(2))
                withAnimation(.easeOut(duration: 0.4)) { showPrecisePct = false }
            }
        }
    }
}

// MARK: - UsageBar

/// Usage fill plus a marker for how far through the window you are. Fill past the marker
/// means the limit is being used faster than an even pace.
private struct UsageBar: View {
    let fraction: Double
    let color: Color
    let elapsed: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(white: 1, opacity: 0.07))
                    Capsule()
                        .fill(color)
                        .frame(width: max(4, geo.size.width * fraction))
                        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: fraction)
                }
                .frame(height: 6)
                .clipShape(Capsule())

                if let elapsed {
                    // Outlined in the panel colour so it reads over both the fill and the track.
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(white: 0.92))
                        .frame(width: 2, height: 12)
                        .overlay(RoundedRectangle(cornerRadius: 1.5).stroke(Theme.bg, lineWidth: 1))
                        .offset(x: min(max(0, geo.size.width * elapsed - 1), geo.size.width - 2))
                }
            }
            .frame(height: 12)
        }
        .frame(height: 12)
    }
}

// MARK: - HistoryChartView

struct HistoryChartView: View {
    let points: [UsagePoint]
    let pct: KeyPath<UsagePoint, Double>
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Canvas { ctx, size in
                guard points.count >= 2,
                      let first = points.first, let last = points.last else { return }
                let timeSpan = last.date.timeIntervalSince(first.date)
                guard timeSpan > 0 else { return }

                let pts: [CGPoint] = points.map { pt in
                    let x = CGFloat(pt.date.timeIntervalSince(first.date) / timeSpan) * size.width
                    let y = size.height * CGFloat(1.0 - pt[keyPath: pct] / 100.0)
                    return CGPoint(x: x, y: max(0, min(size.height, y)))
                }

                // Dashed threshold lines (orange = 50%, red = 80%)
                for (fraction, status): (CGFloat, UsageStatus) in [(0.80, .critical), (0.50, .warning)] {
                    let y = size.height * (1 - fraction)
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(p, with: .color(status.color.opacity(0.35)),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }

                // Fill gradient beneath the line
                var fillPath = Path()
                if let fp = pts.first, let lp = pts.last {
                    fillPath.move(to: CGPoint(x: fp.x, y: size.height))
                    pts.forEach { fillPath.addLine(to: $0) }
                    fillPath.addLine(to: CGPoint(x: lp.x, y: size.height))
                    fillPath.closeSubpath()
                }
                ctx.fill(fillPath, with: .linearGradient(
                    Gradient(colors: [color.opacity(0.22), color.opacity(0)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))

                // Chart line
                var chartLine = Path()
                for (i, pt) in pts.enumerated() {
                    i == 0 ? chartLine.move(to: pt) : chartLine.addLine(to: pt)
                }
                ctx.stroke(chartLine, with: .color(color.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))

                // Dot at current (rightmost) value
                if let lastPt = pts.last {
                    ctx.fill(Path(ellipseIn: CGRect(x: lastPt.x - 2.5, y: lastPt.y - 2.5,
                                                    width: 5, height: 5)),
                             with: .color(color))
                }
            }
            .frame(height: 52)

            // Time span: oldest recorded point → now
            HStack {
                Text(spanLabel)
                Spacer()
                Text("now")
            }
            .font(Theme.mono(9))
            .foregroundStyle(Color(white: 0.42))
        }
    }

    private var spanLabel: String {
        guard let first = points.first else { return "" }
        let elapsed = Date().timeIntervalSince(first.date)
        if elapsed < 3600 { return "\(max(1, Int(elapsed / 60)))m ago" }
        let h = Int(elapsed / 3600)
        let m = Int(elapsed.truncatingRemainder(dividingBy: 3600) / 60)
        return m == 0 ? "\(h)h ago" : "\(h)h \(m)m ago"
    }
}
