import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct InsightsView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var range: InsightRange = .months12
    @State private var selectedTab: Int = 0 // 0 = All, 1+ = vehicle

    public init() {}

    private var vehicles: [Vehicle] { state.vehicles }
    private var fillUps: [FillUp] { state.fillUps }
    private var fmt: GasFormatter { state.formatter }
    private var units: UnitSettings { state.prefs.units }

    private var selectedVehicle: Vehicle? {
        guard selectedTab > 0, selectedTab - 1 < vehicles.count else { return nil }
        return vehicles[selectedTab - 1]
    }

    private var endMonth: YearMonth { YearMonth.now() }

    private var months: [YearMonth] {
        if let count = range.months {
            return AnalyticsEngine.lastMonths(count: count, end: endMonth)
        } else {
            return AnalyticsEngine.monthsCovering(fillUps: fillUps, end: endMonth, limit: 36)
        }
    }

    private var scopedFillUps: [FillUp] {
        if let v = selectedVehicle {
            return fillUps.filter { $0.vehicleId == v.id }
        }
        return fillUps
    }

    private var inRange: [FillUp] {
        AnalyticsEngine.inRange(fillUps: scopedFillUps, months: months)
    }

    private var stats: Stats {
        Stats.compute(for: inRange)
    }

    private var electricIds: Set<Int64> {
        Set(vehicles.filter(\.isElectric).map(\.id))
    }

    /// Powertrain kinds actually present in the current view; keeps gas and EV strictly separate!
    private var presentKinds: [Powertrain] {
        Powertrain.allCases.filter { p in
            inRange.contains { electricIds.contains($0.vehicleId) == (p == .electric) }
        }
    }

    private var spendChange: Double? {
        guard let n = range.months else { return nil }
        let priorMonths = AnalyticsEngine.lastMonths(count: n, end: endMonth.minusMonths(n))
        let priorSpend = AnalyticsEngine.inRange(fillUps: scopedFillUps, months: priorMonths).reduce(0.0) { $0 + $1.cost }
        return AnalyticsEngine.percentChange(current: stats.totalSpend, previous: priorSpend)
    }

    private var headerSubtitle: String? {
        guard !fillUps.isEmpty, let first = months.first, let last = months.last else { return nil }
        func lbl(_ m: YearMonth) -> String { "\(m.monthName(style: .short)) \(m.year)" }
        return first == last ? lbl(first) : "\(lbl(first)) to \(lbl(last))"
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                "Insights",
                subtitle: {
                    if let sub = headerSubtitle {
                        Text(sub)
                            .font(GasType.bodyStrongFont)
                            .foregroundColor(c.ink)
                    }
                },
                trailing: {
                    HStack(spacing: 8) {
                        Menu {
                            ForEach(InsightRange.allCases) { r in
                                Button {
                                    range = r
                                } label: {
                                    HStack {
                                        Text(r.label)
                                        if r == range {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(range.rawValue)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(c.ink)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(c.ink)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 42)
                            .background(c.card)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        SettingsButton { state.push(.settings) }
                    }
                }
            )

            if fillUps.isEmpty {
                Spacer()
                EmptyStateView(
                    title: "No fill-ups yet",
                    bodyText: "Add your first one and your charts appear here."
                )
                Spacer()
            } else {
                TextTabs(
                    labels: ["All"] + vehicles.map(\.name),
                    selected: min(selectedTab, vehicles.count),
                    onSelect: { selectedTab = $0 }
                )

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        heroSection

                        if inRange.isEmpty {
                            Text("No fill-ups in this period. Try a longer range.")
                                .font(GasType.bodyFont)
                                .foregroundColor(c.sub)
                        } else {
                            // Price charts — strictly separated by powertrain (gas vs EV)
                            ForEach(presentKinds, id: \.self) { kind in
                                priceChartSection(for: kind)
                            }

                            // Stacked monthly spend chart
                            spendByMonthSection

                            // Efficiency over time (single vehicle only — never mixes gas & EV!)
                            if let v = selectedVehicle {
                                efficiencySection(for: v)
                            }
                        }

                        Spacer().frame(height: 28)
                    }
                    .padding(.horizontal, ScreenPadding)
                    .padding(.top, 14)
                }
            }
        }
        .background(c.bg)
    }

    private var heroSection: some View {
        let power = selectedVehicle?.powertrain ?? .gas
        let statItems: [(String, String)]
        if selectedVehicle == nil {
            let third: (String, String)
            if presentKinds.count == 1, let single = presentKinds.first {
                let priceStr = stats.averagePricePerGallon.map { fmt.unitPrice($0, powertrain: single) } ?? GasFormatter.dash
                third = (priceStr, "avg per \(fmt.energyUnit(single))")
            } else {
                third = (fmt.distance(stats.totalMiles, decimals: 0), "\(units.distance.short) driven")
            }
            statItems = [
                ("\(stats.fillUps)", "fill-ups"),
                (stats.costPerMile.map { fmt.costPerDistance($0) } ?? GasFormatter.dash, "per \(units.distance.short)"),
                third
            ]
        } else {
            statItems = [
                ("\(stats.fillUps)", "fill-ups"),
                (fmt.efficiencyNumber(canonical: stats.averageMpg, powertrain: power), "avg \(fmt.efficiencyLabel(power))"),
                (stats.costPerMile.map { fmt.costPerDistance($0) } ?? GasFormatter.dash, "per \(units.distance.short)")
            ]
        }

        let badgeText: String? = spendChange.map { ch in
            let sign = ch < 0 ? "−" : (ch > 0 ? "+" : "")
            return "\(sign)\(String(format: "%.1f", abs(ch)))% vs prior"
        }

        return HeroBlock(
            label: "Spent · \(range.label.lowercased())",
            value: fmt.money(stats.totalSpend),
            badge: badgeText,
            stats: statItems
        )
    }

    private func priceChartSection(for kind: Powertrain) -> some View {
        let ofKind = inRange.filter { electricIds.contains($0.vehicleId) == (kind == .electric) }
        let monthlyPrices = AnalyticsEngine.monthlyAveragePrice(fillUps: ofKind, months: months)
        let values = monthlyPrices.map { p in p.map { fmt.unitPriceValue($0, powertrain: kind) } }
        let known = values.enumerated().compactMap { i, v in v.map { (i, $0) } }
        let decimals = kind == .electric ? 3 : 2
        let perUnit = fmt.energyUnit(kind)

        let badge: String? = {
            guard known.count >= 2, let first = known.first, let last = known.last else { return nil }
            guard let ch = AnalyticsEngine.percentChange(current: last.1, previous: first.1), abs(ch) >= 1 else { return nil }
            let arrow = ch > 0 ? "▲ " : "▼ "
            return "\(arrow)\(Int(abs(ch).rounded()))% since \(months[first.0].monthName(style: .short))"
        }()
        let badgeWarn = (known.last?.1 ?? 0) > (known.first?.1 ?? 0)

        return chartSection(title: "Price per \(perUnit)", badge: badge, badgeWarn: badgeWarn) {
            if known.count >= 2 {
                let pts = values.enumerated().map { i, v in
                    ChartLinePoint(x: (Float(i) + 0.5) / Float(max(1, months.count)), y: v)
                }
                let tips: [ChartTip?] = values.enumerated().map { i, v in
                    guard let v = v else { return nil }
                    let m = months[i]
                    return ChartTip(
                        title: "\(m.monthName(style: .full)) \(m.year)",
                        value: "\(fmt.axisAmount(v, decimals: decimals)) per \(perUnit)"
                    )
                }
                GasLineChart(
                    points: pts,
                    yLabel: { fmt.axisAmount($0, decimals: decimals) },
                    lastLabel: known.last.map { fmt.axisAmount($0.1, decimals: decimals) },
                    tips: tips
                )
                MonthLabelsRow(months: months)
            } else {
                Text("Fill up in two different months to see how prices move.")
                    .font(GasType.bodyFont)
                    .foregroundColor(c.sub)
            }
        }
    }

    private var spendByMonthSection: some View {
        let spendMap = AnalyticsEngine.monthlySpendByVehicle(fillUps: inRange, months: months)
        let seriesVehicles = (selectedVehicle.map { [$0] } ?? vehicles).filter { spendMap[$0.id] != nil }
        let barSeries = seriesVehicles.map { v in
            ChartBarSeries(color: Color(argb: v.color), values: spendMap[v.id] ?? [])
        }
        let tips: [ChartTip?] = months.indices.map { i in
            let total = barSeries.reduce(0.0) { $0 + (i < $1.values.count ? $1.values[i] : 0.0) }
            guard total > 0 else { return nil }
            let m = months[i]
            let lines: [ChartTipLine] = seriesVehicles.count > 1
                ? seriesVehicles.enumerated().compactMap { k, v in
                    let share = i < barSeries[k].values.count ? barSeries[k].values[i] : 0.0
                    return share > 0 ? ChartTipLine(color: barSeries[k].color, text: "\(v.name)  \(fmt.money(share))") : nil
                }
                : []
            return ChartTip(title: "\(m.monthName(style: .full)) \(m.year)", value: fmt.money(total), lines: lines)
        }

        let legend = selectedVehicle == nil ? seriesVehicles : []

        return chartSection(title: "Spend by month", legend: legend) {
            GasStackedBarChart(
                series: barSeries,
                count: months.count,
                yLabel: { fmt.axisAmount($0) },
                tips: tips
            )
            MonthLabelsRow(months: months)
        }
    }

    @ViewBuilder
    private func efficiencySection(for vehicle: Vehicle) -> some View {
        let intervals = Efficiency.intervals(for: inRange)
        if intervals.count >= 2, let firstM = months.first, let lastM = months.last,
           let startDay = AnalyticsEngine.epochDay(firstM.firstDateString),
           let endDay = AnalyticsEngine.epochDay(lastM.lastDateString) {
            let span = max(1, endDay - startDay)
            let power = vehicle.powertrain
            let dated = intervals.compactMap { iv -> (Int, Interval)? in
                guard let day = AnalyticsEngine.epochDay(iv.date) else { return nil }
                return (day, iv)
            }
            let points = dated.map { day, iv in
                ChartLinePoint(
                    x: Float(day - startDay) / Float(span),
                    y: fmt.efficiencyOf(canonical: iv.mpg, powertrain: power)
                )
            }
            let df: DateFormatter = {
                let f = DateFormatter()
                f.dateFormat = "MMM d, yyyy"
                f.timeZone = TimeZone(secondsFromGMT: 0)
                return f
            }()
            let tips: [ChartTip?] = dated.map { _, iv in
                let dateTitle = AnalyticsEngine.parseDate(iv.date).map { df.string(from: $0) } ?? iv.date
                return ChartTip(title: dateTitle, value: fmt.efficiencyFull(canonical: iv.mpg, powertrain: power))
            }

            chartSection(title: "Efficiency · \(fmt.efficiencyLabel(power))") {
                GasLineChart(
                    points: points,
                    yLabel: { fmt.efficiencyValue($0) },
                    lastLabel: points.last?.y.map { fmt.efficiencyValue($0) },
                    referenceLine: fmt.efficiencyOf(canonical: stats.averageMpg, powertrain: power),
                    tips: tips
                )
                MonthLabelsRow(months: months)
            }
        }
    }

    private func chartSection<Content: View>(
        title: String,
        badge: String? = nil,
        badgeWarn: Bool = false,
        legend: [Vehicle] = [],
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                CapsLabel(title)
                Spacer(minLength: 8)
                if let badge = badge {
                    GasPill(badge, warn: badgeWarn)
                }
                if !legend.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(legend) { v in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Color(argb: v.color))
                                        .frame(width: 9, height: 9)
                                    Text(v.name)
                                        .font(GasType.tinyFont)
                                        .foregroundColor(c.sub)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            content()
        }
    }
}
