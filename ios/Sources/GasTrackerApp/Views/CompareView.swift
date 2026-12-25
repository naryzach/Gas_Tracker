import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct CompareView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var metric: Int = 0 // 0 = cost/dist, 1 = efficiency, 2 = per month
    @State private var excludedIds: Set<Int64> = []

    public init() {}

    private var fmt: GasFormatter { state.formatter }
    private var units: UnitSettings { state.prefs.units }

    private var rows: [VehicleComparison] {
        let active = state.vehicles.filter { !excludedIds.contains($0.id) }
        return AnalyticsEngine.comparisons(vehicles: active, fillUps: state.fillUps)
    }

    private func metricValue(_ row: VehicleComparison) -> Double? {
        switch metric {
        case 0:
            return row.stats.costPerMile.map { UnitsConverter.costPerDistance(costPerMile: $0, unit: units.distance) }
        case 1:
            return fmt.efficiencyEquivalentOf(canonical: row.stats.averageMpg, powertrain: row.vehicle.powertrain)
        default:
            return row.yearStats.totalSpend / 12.0
        }
    }

    private func metricText(_ row: VehicleComparison) -> String {
        switch metric {
        case 0:
            return row.stats.costPerMile.map { fmt.costPerDistance($0) } ?? GasFormatter.dash
        case 1:
            return fmt.efficiencyValue(fmt.efficiencyEquivalentOf(canonical: row.stats.averageMpg, powertrain: row.vehicle.powertrain))
        default:
            return fmt.money(row.yearStats.totalSpend / 12.0)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                "Compare",
                trailing: { SettingsButton { state.push(.settings) } }
            )

            if state.vehicles.count < 2 {
                Spacer()
                EmptyStateView(
                    title: "Add another vehicle",
                    bodyText: "Comparison needs at least two vehicles with fill-ups."
                )
                Spacer()
            } else {
                // Vehicle toggle chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(state.vehicles) { v in
                            let on = !excludedIds.contains(v.id)
                            Button {
                                if on { excludedIds.insert(v.id) } else { excludedIds.remove(v.id) }
                            } label: {
                                HStack(spacing: 8) {
                                    VehicleArtView(type: v.type, color: Color(argb: v.color), electric: v.isElectric)
                                        .frame(width: 38)
                                    Text(v.name)
                                        .font(GasType.bodyStrongFont)
                                        .foregroundColor(on ? c.bg : c.ink)
                                        .lineLimit(1)
                                }
                                .padding(.leading, 8)
                                .padding(.trailing, 14)
                                .frame(height: 42)
                                .background(on ? c.ink : c.card)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, ScreenPadding)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        GasSegmented(
                            options: ["Cost per \(units.distance.short)", units.efficiency.label, "Per month"],
                            selected: metric
                        ) { metric = $0 }

                        if rows.count < 2 {
                            Text("Turn on at least two vehicles to compare them.")
                                .font(GasType.bodyFont)
                                .foregroundColor(c.sub)
                        } else {
                            rankedBarsCard
                            comparisonTableCard

                            if rows.contains(where: { $0.vehicle.isElectric }) {
                                Text("Electric vehicles are compared as miles per gallon equivalent: 33.7 kWh counts as one gallon of gasoline.")
                                    .font(GasType.smallFont)
                                    .foregroundColor(c.sub)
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

    private var rankedBarsCard: some View {
        let lowerWins = (metric == 1) ? !units.efficiency.higherIsBetter : true
        let ranked = rows
            .filter { metricValue($0) != nil }
            .sorted { a, b in
                let va = metricValue(a) ?? 0
                let vb = metricValue(b) ?? 0
                return lowerWins ? (va < vb) : (va > vb)
            }
        let maxVal = max(ranked.compactMap { metricValue($0) }.max() ?? 1.0, 0.0001)
        let titles = ["Cost per \(units.distance.short)", "Average \(units.efficiency.label)", "Spend per month, 12 months"]
        let winnerLabel = metric == 0 ? "Cheapest" : (metric == 1 ? "Most efficient" : "Spends least")

        return GasCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    CapsLabel(titles[metric])
                    Spacer()
                    if let winner = ranked.first {
                        GasPill("\(winnerLabel): \(winner.vehicle.name)")
                    }
                }

                ForEach(ranked) { row in
                    let frac = min(1.0, max(0.05, (metricValue(row) ?? 0) / maxVal))
                    HStack(spacing: 10) {
                        VehicleArtView(type: row.vehicle.type, color: Color(argb: row.vehicle.color), electric: row.vehicle.isElectric)
                            .frame(width: 58)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(c.bg)
                                Capsule()
                                    .fill(Color(argb: row.vehicle.color))
                                    .frame(width: max(12, geo.size.width * frac))
                            }
                        }
                        .frame(height: 28)
                        Text(metricText(row))
                            .font(GasType.numSmallFont)
                            .foregroundColor(c.ink)
                            .frame(width: 68, alignment: .trailing)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }
            }
        }
    }

    private var comparisonTableCard: some View {
        GasCard(padding: EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)) {
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    Spacer().frame(maxWidth: .infinity)
                    ForEach(rows) { r in
                        VehicleArtView(type: r.vehicle.type, color: Color(argb: r.vehicle.color), electric: r.vehicle.isElectric)
                            .frame(width: 38)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 8)

                compareTableRow(
                    "Avg \(units.efficiency.label)",
                    values: rows.map { fmt.efficiencyValue(fmt.efficiencyEquivalentOf(canonical: $0.stats.averageMpg, powertrain: $0.vehicle.powertrain)) }
                )
                compareTableRow(
                    "Avg fill-up",
                    values: rows.map { r in r.stats.fillUps > 0 ? fmt.money(r.stats.totalSpend / Double(r.stats.fillUps)) : GasFormatter.dash }
                )
                compareTableRow(
                    "Fill-ups",
                    values: rows.map { "\($0.stats.fillUps)" }
                )
                compareTableRow(
                    "Spent, 12 mo",
                    values: rows.map { fmt.money($0.yearStats.totalSpend) }
                )
            }
        }
    }

    private func compareTableRow(_ label: String, values: [String]) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(alignment: .center) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(c.sub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(Array(values.enumerated()), id: \.offset) { _, val in
                    Text(val)
                        .font(.system(size: 13.5, weight: .bold).monospacedDigit())
                        .foregroundColor(c.ink)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            .padding(.vertical, 11)
        }
    }
}
