import SwiftUI

struct SparklineView: View {
    let points: [UsagePoint]   // oldest first
    let pct: KeyPath<UsagePoint, Double>
    let color: Color

    var body: some View {
        GeometryReader { geo in
            if points.count >= 2 {
                let pts = scaled(to: geo.size)
                ZStack(alignment: .bottom) {
                    fillPath(pts, size: geo.size)
                        .fill(LinearGradient(
                            colors: [color.opacity(0.25), color.opacity(0)],
                            startPoint: .top, endPoint: .bottom
                        ))
                    linePath(pts)
                        .stroke(color.opacity(0.7),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    // x is time (history is thinned, so index spacing would distort it).
    // y is scaled to a local min–max range so any variation fills the chart height;
    // a flat line (all identical values) renders centered.
    private func scaled(to size: CGSize) -> [CGPoint] {
        let values = points.map { $0[keyPath: pct] }
        guard let lo = values.min(), let hi = values.max(),
              let first = points.first?.date, let last = points.last?.date else { return [] }
        let spread  = hi - lo
        // At least 6pp of visible range so tiny movements are still legible
        let padding = max(spread * 0.25, 3)
        let visMin  = max(0,   lo - padding)
        let visMax  = min(100, hi + padding)
        let range   = visMax - visMin
        let span    = last.timeIntervalSince(first)

        return points.map { p in
            let x = span > 0 ? CGFloat(p.date.timeIntervalSince(first) / span) * size.width : 0
            let norm = range > 0 ? (p[keyPath: pct] - visMin) / range : 0.5
            return CGPoint(x: x, y: size.height - CGFloat(norm) * size.height)
        }
    }

    private func linePath(_ pts: [CGPoint]) -> Path {
        Path { p in
            for (i, pt) in pts.enumerated() {
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
        }
    }

    private func fillPath(_ pts: [CGPoint], size: CGSize) -> Path {
        Path { p in
            guard let first = pts.first, let last = pts.last else { return }
            p.move(to: CGPoint(x: first.x, y: size.height))
            pts.forEach { p.addLine(to: $0) }
            p.addLine(to: CGPoint(x: last.x, y: size.height))
            p.closeSubpath()
        }
    }
}
