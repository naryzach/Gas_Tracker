import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct InsightsView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var range: InsightRange = .months12
    @State private var selectedId: Int64? = nil // nil = all

    public init() {}

    private var vehicles: [Vehicle] { state.vehicles }
    private var fmt: GasFormatter { state.formatter }
    private var units: UnitSettings { state.prefs.units }

    /// What the page shows at the moment, worked out once each time it is drawn.
    private struct Shown {
        let vehicle: Vehicle?
        let months: [YearMonth]
        let fillUps: [FillUp]
        let stats: Stats
        /// The kinds that are really there. Gas and electric are never mixed in one chart.
        let kinds: [Powertrain]
        let spendChange: Double?
        let electricIds: Set<Int64>
    }

    private func shown() -> Shown {
        let derived = state.derived
        let vehicle = selectedId.flatMap { derived.vehicleById[$0] }
        let end = YearMonth.now()
        let scoped = vehicle.map { v in derived.newest.filter { $0.vehicleId == v.id } } ?? derived.newest
        let months = range.months.map { AnalyticsEngine.lastMonths(count: $0, end: end) }
            ?? AnalyticsEngine.monthsCovering(fillUps: scoped, end: end)
        let inRange = AnalyticsEngine.inRange(fillUps: scoped, months: months)
        let stats = Stats.compute(for: inRange)
        let change = range.months.flatMap { count -> Double? in
            let before = AnalyticsEngine.lastMonths(count: count, end: end.minusMonths(count))
            let spend = AnalyticsEngine.inRange(fillUps: scoped, months: before).reduce(0.0) { $0 + $1.cost }
            return AnalyticsEngine.percentChange(current: stats.totalSpend, previous: spend)
        }
        return Shown(
            vehicle: vehicle,
            months: months,
            fillUps: inRange,
            stats: stats,
            kinds: Powertrain.allCases.filter { kind in
                inRange.contains { derived.electricIds.contains($0.vehicleId) == (kind == .electric) }
            },
            spendChange: change,
            electricIds: derived.electricIds
        )
    }

    private func headerSubtitle(_ months: [YearMonth]) -> String? {
        guard !state.fillUps.isEmpty, let first = months.first, let last = months.last else { return nil }
        func label(_ m: YearMonth) -> String { "\(m.monthName(style: .short)) \(m.year)" }
        return first == last ? label(first) : "\(label(first)) to \(label(last))"
    }

    public var body: some View {
        let shown = self.shown()
        VStack(spacing: 0) {
            ScreenHeader(
                "Insights",
                subtitle: {
                    if let sub = headerSubtitle(shown.months) {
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
                                    .font(.gas(13, .bold))
                                    .foregroundColor(c.ink)
                                Image(systemName: "chevron.down")
                                    .font(.gas(11, .bold))
                                    .foregroundColor(c.ink)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 42)
                            .background(c.card)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .accessibilityLabel("Period")
                        .accessibilityValue(range.label)
                        SettingsButton { state.push(.settings) }
                    }
                }
            )

            if state.fillUps.isEmpty {
                Spacer()
                EmptyStateView(
                    title: "No fill-ups yet",
                    bodyText: "Add your first one and your charts appear here."
                )
                Spacer()
            } else {
                VehicleFilterTabs(
                    vehicles: vehicles,
                    selectedId: Binding(get: { shown.vehicle?.id }, set: { selectedId = $0 })
                )

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        heroSection(shown)

                        if shown.fillUps.isEmpty {
                            Text(range == .all ? "No fill-ups yet." : "No fill-ups in this period. Try a longer range.")
                                .font(GasType.bodyFont)
                                .foregroundColor(c.sub)
                        } else {
                            // Price charts — strictly separated by powertrain (gas vs EV)
                            ForEach(shown.kinds, id: \.self) { kind in
                                priceChartSection(for: kind, shown)
                            }

                            // Stacked monthly spend chart
                            spendByMonthSection(shown)

                            // Efficiency over time (single vehicle only — never mixes gas & EV!)
                            if let v = shown.vehicle {
                                efficiencySection(for: v, shown)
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

    private func heroSection(_ shown: Shown) -> some View {
        let stats = shown.stats
        let power = shown.vehicle?.powertrain ?? .gas
        let statItems: [(String, String)]
        if shown.vehicle == nil {
            let third: (String, String)
            if shown.kinds.count == 1, let single = shown.kinds.first {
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

        let badgeText: String? = shown.spendChange.map { change in
            let sign = change < 0 ? "−" : (change > 0 ? "+" : "")
            // After a month with hardly any fill-ups the number means nothing.
            let amount = abs(change) >= 1000 ? "999" : abs(change).formatted(.number.precision(.fractionLength(abs(change) < 100 ? 1 : 0)))
            return "\(abs(change) >= 1000 ? ">" : sign)\(amount)% vs prior"
        }

        return HeroBlock(
            label: "Spent · \(range.label.lowercased())",
            value: fmt.money(stats.totalSpend),
            badge: badgeText,
            stats: statItems
        )
    }

    private func priceChartSection(for kind: Powertrain, _ shown: Shown) -> some View {
        let months = shown.months
        let ofKind = shown.fillUps.filter { shown.electricIds.contains($0.vehicleId) == (kind == .electric) }
        let monthlyPrices = AnalyticsEngine.monthlyAveragePrice(fillUps: ofKind, months: months)
        let values = monthlyPrices.map { p in p.map { fmt.unitPriceValue($0, powertrain: kind) } }
        let known = values.enumerated().compactMap { i, v in v.map { (i, $0) } }
        let decimals = kind == .electric ? 3 : 2
        let perUnit = fmt.energyUnit(kind)

        let badge: String? = {
            guard known.count >= 2, let first = known.first, let last = known.last else { return nil }
            guard let ch = AnalyticsEngine.percentChange(current: last.1, previous: first.1), abs(ch) >= 1 else { return nil }
            let arrow = ch > 0 ? "▲ " : "▼ "
            return "\(arrow)\(abs(ch).wholeNumber)% since \(months[first.0].monthName(style: .short))"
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
                    yLabel: { fmt.axisLabel($0, decimals: decimals) },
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

    private func spendByMonthSection(_ shown: Shown) -> some View {
        let months = shown.months
        let spendMap = AnalyticsEngine.monthlySpendByVehicle(fillUps: shown.fillUps, months: months)
        let seriesVehicles = (shown.vehicle.map { [$0] } ?? vehicles).filter { spendMap[$0.id] != nil }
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

        let legend = shown.vehicle == nil ? seriesVehicles : []

        return chartSection(title: "Spend by month", legend: legend) {
            GasStackedBarChart(
                series: barSeries,
                count: months.count,
                yLabel: { fmt.axisLabel($0) },
                tips: tips
            )
            MonthLabelsRow(months: months)
        }
    }

    @ViewBuilder
    private func efficiencySection(for vehicle: Vehicle, _ shown: Shown) -> some View {
        let months = shown.months
        let intervals = Efficiency.intervals(for: shown.fillUps)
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
            let tips: [ChartTip?] = dated.map { _, iv in
                ChartTip(
                    title: CalendarDay.shortText(iv.date, withYear: true),
                    value: fmt.efficiencyFull(canonical: iv.mpg, powertrain: power)
                )
            }

            chartSection(title: "Efficiency · \(fmt.efficiencyLabel(power))") {
                GasLineChart(
                    points: points,
                    yLabel: { fmt.efficiencyValue($0) },
                    lastLabel: points.last?.y.map { fmt.efficiencyValue($0) },
                    referenceLine: fmt.efficiencyOf(canonical: shown.stats.averageMpg, powertrain: power),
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
            }
            if legend.count > 1 {
                GasFlowLayout(spacing: 10) {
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
            content()
        }
    }
}
