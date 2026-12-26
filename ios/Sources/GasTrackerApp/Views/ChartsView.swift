import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public let ChartGutter: CGFloat = 44

public struct ChartLinePoint: Equatable {
    public let x: Float // 0...1
    public let y: Double?

    public init(x: Float, y: Double?) {
        self.x = x
        self.y = y
    }
}

public struct ChartBarSeries: Identifiable {
    public let id = UUID()
    public let color: Color
    public let values: [Double]

    public init(color: Color, values: [Double]) {
        self.color = color
        self.values = values
    }
}

public struct ChartTipLine {
    public let color: Color
    public let text: String

    public init(color: Color, text: String) {
        self.color = color
        self.text = text
    }
}

public struct ChartTip {
    public let title: String
    public let value: String
    public let lines: [ChartTipLine]

    public init(title: String, value: String, lines: [ChartTipLine] = []) {
        self.title = title
        self.value = value
        self.lines = lines
    }

    /// The whole chart for VoiceOver, from the first to the last value.
    static func spoken(_ tips: [ChartTip?]) -> String {
        let known = tips.compactMap { $0 }
        guard let first = known.first, let last = known.last else { return "Chart without values" }
        if known.count == 1 { return "Chart with one value. \(first.title): \(first.value)" }
        return "Chart with \(known.count) values, from \(first.title): \(first.value) to \(last.title): \(last.value)"
    }
}

/// Interactive smooth monotone-cubic line chart with drag scrub tooltip (ported from Android `Charts.kt`).
public struct GasLineChart: View {
    @Environment(\.gasColors) private var c
    let points: [ChartLinePoint]
    let yLabel: (Double) -> String
    var height: CGFloat = 148
    var lastLabel: String? = nil
    var referenceLine: Double? = nil
    var connectGaps: Bool = true
    var tips: [ChartTip?] = []

    @State private var selectedIndex: Int? = nil

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let padTop: CGFloat = 16
            let padBottom: CGFloat = 8
            let padRight: CGFloat = 10
            let plotLeft = ChartGutter + 8
            let plotSpan = max(1, size.width - plotLeft - padRight)
            let plotH = max(1, size.height - padTop - padBottom)
            let values = points.compactMap(\.y)

            ZStack(alignment: .topLeading) {
                Canvas { context, canvasSize in
                    guard !values.isEmpty else { return }
                    var lo = values.min()!
                    var hi = values.max()!
                    if let ref = referenceLine {
                        lo = min(lo, ref)
                        hi = max(hi, ref)
                    }
                    let rawSpan = (hi - lo) > 1e-9 ? (hi - lo) : (abs(hi) * 0.1 + 1.0)
                    lo -= rawSpan * 0.18
                    hi += rawSpan * 0.18

                    func yPos(_ v: Double) -> CGFloat {
                        padTop + plotH * CGFloat(1.0 - (v - lo) / (hi - lo))
                    }
                    func xPos(_ x: Float) -> CGFloat {
                        plotLeft + plotSpan * CGFloat(x)
                    }

                    // Horizontal grid + Y labels
                    let step = MonotoneCubic.niceStep((hi - lo) / 3.0)
                    for v in MonotoneCubic.gridValues(lo: lo, hi: hi, step: step) {
                        let y = yPos(v)
                        var gridPath = Path()
                        gridPath.move(to: CGPoint(x: ChartGutter, y: y))
                        gridPath.addLine(to: CGPoint(x: canvasSize.width, y: y))
                        context.stroke(gridPath, with: .color(c.line), lineWidth: 1)

                        let labelText = Text(yLabel(v))
                            .font(.gas(10, .semibold).monospacedDigit())
                            .foregroundColor(c.sub)
                        context.draw(labelText, at: CGPoint(x: ChartGutter - 6, y: y), anchor: .trailing)
                    }

                    // Dashed average reference line
                    if let ref = referenceLine {
                        let y = yPos(ref)
                        var refPath = Path()
                        refPath.move(to: CGPoint(x: ChartGutter, y: y))
                        refPath.addLine(to: CGPoint(x: canvasSize.width, y: y))
                        context.stroke(refPath, with: .color(c.sub), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    }

                    // Continuous runs of points
                    var runs: [[CGPoint]] = []
                    var current: [CGPoint] = []
                    for pt in points {
                        if let yVal = pt.y {
                            current.append(CGPoint(x: xPos(pt.x), y: yPos(yVal)))
                        } else if !connectGaps && !current.isEmpty {
                            runs.append(current)
                            current = []
                        }
                    }
                    if !current.isEmpty { runs.append(current) }

                    let base = padTop + plotH
                    for run in runs where run.count >= 2 {
                        let prepared = MonotoneCubic.prepare(run.map { Point2D(x: Float($0.x), y: Float($0.y)) })
                        guard prepared.count >= 2 else { continue }
                        var linePath = Path()
                        linePath.move(to: CGPoint(x: CGFloat(prepared[0].x), y: CGFloat(prepared[0].y)))
                        for seg in MonotoneCubic.segments(prepared) {
                            linePath.addCurve(
                                to: CGPoint(x: CGFloat(seg.x1), y: CGFloat(seg.y1)),
                                control1: CGPoint(x: CGFloat(seg.c1x), y: CGFloat(seg.c1y)),
                                control2: CGPoint(x: CGFloat(seg.c2x), y: CGFloat(seg.c2y))
                            )
                        }
                        var areaPath = linePath
                        if let maxX = run.map(\.x).max(), let minX = run.map(\.x).min() {
                            areaPath.addLine(to: CGPoint(x: maxX, y: base))
                            areaPath.addLine(to: CGPoint(x: minX, y: base))
                            areaPath.closeSubpath()
                            context.fill(areaPath, with: .color(c.ink.opacity(c.isDark ? 0.09 : 0.06)))
                        }
                        context.stroke(linePath, with: .color(c.ink), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }

                    // Hollow dots on all points except last
                    let allPts = runs.flatMap { $0 }
                    for pt in allPts.dropLast() {
                        let r: CGFloat = 3
                        let rect = CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)
                        context.fill(Path(ellipseIn: rect), with: .color(c.bg))
                        context.stroke(Path(ellipseIn: rect), with: .color(c.ink), lineWidth: 2)
                    }

                    // Active selection index (if valid)
                    let activeIdx: Int? = selectedIndex.flatMap { idx in
                        (idx >= 0 && idx < points.count && points[idx].y != nil) ? idx : nil
                    }

                    // Filled accent dot on latest point
                    if let last = allPts.last {
                        let r: CGFloat = 5.5
                        let rect = CGRect(x: last.x - r, y: last.y - r, width: r * 2, height: r * 2)
                        context.fill(Path(ellipseIn: rect), with: .color(c.acc))

                        if let lastLabel = lastLabel, activeIdx == nil {
                            let lbl = Text(lastLabel)
                                .font(.gas(12, .bold).monospacedDigit())
                                .foregroundColor(c.ink)
                            // Above the line, also where it comes down to the last point.
                            let right = min(canvasSize.width - 2, last.x + 2)
                            let left = right - context.resolve(lbl).measure(in: canvasSize).width - 4
                            let under = allPts.suffix(from: max(0, (allPts.lastIndex { $0.x < left } ?? 0)))
                            let top = under.map(\.y).min() ?? last.y
                            context.draw(lbl, at: CGPoint(x: right, y: max(8, top - 14)), anchor: .trailing)
                        }
                    }

                    // Scrub cursor
                    if let sel = activeIdx, let yVal = points[sel].y {
                        let at = CGPoint(x: xPos(points[sel].x), y: yPos(yVal))
                        var vLine = Path()
                        vLine.move(to: CGPoint(x: at.x, y: padTop))
                        vLine.addLine(to: CGPoint(x: at.x, y: base))
                        context.stroke(vLine, with: .color(c.ink.opacity(0.28)), lineWidth: 1.5)
                        context.fill(Path(ellipseIn: CGRect(x: at.x - 8, y: at.y - 8, width: 16, height: 16)), with: .color(c.bg))
                        context.fill(Path(ellipseIn: CGRect(x: at.x - 5.5, y: at.y - 5.5, width: 11, height: 11)), with: .color(c.acc))
                    }
                }

                // Floating tooltip overlay
                if let sel = selectedIndex,
                   sel >= 0, sel < points.count,
                   let yVal = points[sel].y,
                   sel < tips.count, let tip = tips[sel],
                   !values.isEmpty {
                    let loVal = min(values.min()!, referenceLine ?? values.min()!)
                    let hiVal = max(values.max()!, referenceLine ?? values.max()!)
                    let span = (hiVal - loVal) > 1e-9 ? (hiVal - loVal) : (abs(hiVal) * 0.1 + 1.0)
                    let adjLo = loVal - span * 0.18
                    let adjHi = hiVal + span * 0.18
                    let anchorX = plotLeft + plotSpan * CGFloat(points[sel].x)
                    let anchorY = padTop + plotH * CGFloat(1.0 - (yVal - adjLo) / (adjHi - adjLo))
                    ChartTooltipBubble(tip: tip, anchorX: anchorX, anchorY: anchorY, containerSize: size)
                }
            }
            .contentShape(Rectangle())
            // From a distance on, so that a drag up or down over the chart still scrolls the page.
            .gesture(DragGesture(minimumDistance: 15).onChanged {
                selectedIndex = self.index(at: $0.location.x, plotLeft: plotLeft, plotSpan: plotSpan)
            })
            .simultaneousGesture(SpatialTapGesture().onEnded {
                let index = self.index(at: $0.location.x, plotLeft: plotLeft, plotSpan: plotSpan)
                selectedIndex = selectedIndex == index ? nil : index
            })
            .onChange(of: points) { _ in selectedIndex = nil }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ChartTip.spoken(tips))
    }

    private func index(at x: CGFloat, plotLeft: CGFloat, plotSpan: CGFloat) -> Int? {
        let xs = points.map { Float(plotLeft + plotSpan * CGFloat($0.x)) }
        let hasTip = points.indices.map { i in points[i].y != nil && i < tips.count && tips[i] != nil }
        return MonotoneCubic.nearestTipIndex(xs: xs, hasTip: hasTip, touchX: Float(x))
    }
}

/// Interactive stacked bar chart per month with drag scrub tooltip (ported from Android `StackedBarChart`).
public struct GasStackedBarChart: View {
    @Environment(\.gasColors) private var c
    let series: [ChartBarSeries]
    let count: Int
    let yLabel: (Double) -> String
    var height: CGFloat = 136
    var tips: [ChartTip?] = []

    @State private var selectedIndex: Int? = nil

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let padTop: CGFloat = 12
            let padBottom: CGFloat = 4
            let plotLeft = ChartGutter + 8
            let slot = count > 0 ? max(1, (size.width - 10 - plotLeft) / CGFloat(count)) : 1
            let plotH = max(1, size.height - padTop - padBottom)
            let totals: [Double] = (0..<max(0, count)).map { i in
                series.reduce(0.0) { $0 + (i < $1.values.count ? $1.values[i] : 0.0) }
            }
            let maxTotal = max(totals.max() ?? 0.0, 1.0)
            let step = MonotoneCubic.niceStep(maxTotal / 3.0)
            let top = step * ceil(maxTotal / step)

            ZStack(alignment: .topLeading) {
                Canvas { context, canvasSize in
                    guard count > 0 else { return }
                    func yPos(_ v: Double) -> CGFloat {
                        padTop + plotH * CGFloat(1.0 - v / top)
                    }

                    // Baseline
                    var basePath = Path()
                    basePath.move(to: CGPoint(x: ChartGutter, y: yPos(0)))
                    basePath.addLine(to: CGPoint(x: canvasSize.width, y: yPos(0)))
                    context.stroke(basePath, with: .color(c.line), lineWidth: 1.5)

                    // Gridlines
                    for v in MonotoneCubic.gridValues(lo: step, hi: top, step: step) {
                        let y = yPos(v)
                        var gridPath = Path()
                        gridPath.move(to: CGPoint(x: ChartGutter, y: y))
                        gridPath.addLine(to: CGPoint(x: canvasSize.width, y: y))
                        context.stroke(gridPath, with: .color(c.line), lineWidth: 1)

                        let lbl = Text(yLabel(v))
                            .font(.gas(10, .semibold).monospacedDigit())
                            .foregroundColor(c.sub)
                        context.draw(lbl, at: CGPoint(x: ChartGutter - 6, y: y), anchor: .trailing)
                    }

                    let barW = min(slot * 0.62, 22)
                    let gap: CGFloat = 1
                    let radius: CGFloat = 4

                    for i in 0..<count {
                        let x = plotLeft + CGFloat(i) * slot + (slot - barW) / 2
                        let topSeriesIdx = series.lastIndex { i < $0.values.count && $0.values[i] > 0 }
                        let alpha: Double = (selectedIndex == nil || selectedIndex == i) ? 1.0 : 0.38
                        var y = yPos(0)

                        for (k, s) in series.enumerated() {
                            let v = i < s.values.count ? s.values[i] : 0.0
                            guard v > 0 else { continue }
                            let h = max(CGFloat(v / top) * plotH, 2)
                            y -= h
                            let rect = CGRect(x: x, y: y, width: barW, height: max(h - gap, 1))
                            let isTop = (k == topSeriesIdx && rect.height > radius * 2)
                            let p = isTop
                                ? Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(topLeading: radius, bottomLeading: 0, bottomTrailing: 0, topTrailing: radius))
                                : Path(rect)
                            context.fill(p, with: .color(s.color.opacity(alpha)))
                        }
                    }
                }

                if let sel = selectedIndex, sel >= 0, sel < count, sel < tips.count, let tip = tips[sel] {
                    let centerX = plotLeft + CGFloat(sel) * slot + slot / 2
                    let anchorY = padTop + plotH * CGFloat(1.0 - totals[sel] / top)
                    ChartTooltipBubble(tip: tip, anchorX: centerX, anchorY: anchorY, containerSize: size)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 15).onChanged {
                if let month = self.month(at: $0.location.x, plotLeft: plotLeft, slot: slot) { selectedIndex = month }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded {
                let month = self.month(at: $0.location.x, plotLeft: plotLeft, slot: slot)
                selectedIndex = selectedIndex == month ? nil : month
            })
            .onChange(of: count) { _ in selectedIndex = nil }
            .onChange(of: totals) { _ in selectedIndex = nil }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ChartTip.spoken(tips))
    }

    private func month(at x: CGFloat, plotLeft: CGFloat, slot: CGFloat) -> Int? {
        guard count > 0 else { return nil }
        let column = MonotoneCubic.columnAt(touchX: Float(x), left: Float(plotLeft), slot: Float(slot), count: count)
        return column >= 0 && column < tips.count && tips[column] != nil ? column : nil
    }
}

private struct ChartTooltipBubble: View {
    @Environment(\.gasColors) private var c
    let tip: ChartTip
    let anchorX: CGFloat
    let anchorY: CGFloat
    let containerSize: CGSize

    var body: some View {
        let estW: CGFloat = 152
        let clampedX = min(max(estW / 2 + 4, anchorX), max(estW / 2 + 4, containerSize.width - estW / 2 - 4))
        let showBelow = anchorY < 56
        let posY = showBelow ? min(containerSize.height - 26, anchorY + 34) : max(28, anchorY - 34)

        VStack(alignment: .leading, spacing: 2) {
            Text(tip.title)
                .font(.gas(10.5, .semibold))
                .foregroundColor(c.bg.opacity(0.75))
            Text(tip.value)
                .font(.gas(13.5, .bold).monospacedDigit())
                .foregroundColor(c.bg)
            if !tip.lines.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(tip.lines.enumerated()), id: \.offset) { _, line in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(line.color)
                                .frame(width: 7, height: 7)
                            Text(line.text)
                                .font(.gas(11, .medium).monospacedDigit())
                                .foregroundColor(c.bg)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(c.ink)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
        .position(x: clampedX, y: posY)
        .allowsHitTesting(false)
    }
}

public struct MonthLabelsRow: View {
    @Environment(\.gasColors) private var c
    let months: [YearMonth]

    public var body: some View {
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(max(1, months.count))
            // Many months get a label now and then, wide enough to be read, counted back from the newest one.
            let step = months.count <= 12 ? 1 : max(1, Int((52 / max(slot, 0.1)).rounded(.up)))
            ForEach(Array(months.enumerated()), id: \.offset) { i, month in
                if (months.count - 1 - i) % step == 0 {
                    let center = (CGFloat(i) + 0.5) * slot
                    Text(label(month))
                        .font(.gas(10.5, .semibold))
                        .foregroundColor(c.sub)
                        .fixedSize()
                        // The first and the last label stay inside the row.
                        .position(x: step == 1 ? center : min(max(center, 20), geo.size.width - 14), y: geo.size.height / 2)
                }
            }
        }
        .frame(height: 18)
        .padding(.leading, ChartGutter + 8)
        .padding(.trailing, 10)
        .padding(.top, 2)
        .accessibilityHidden(true)
    }

    private func label(_ month: YearMonth) -> String {
        if months.count <= 12 { return month.monthName(style: .narrow) }
        let year = month.year % 100
        return "\(month.monthName(style: .short)) \(year < 10 ? "0" : "")\(year)"
    }
}
