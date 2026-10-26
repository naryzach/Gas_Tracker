import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct CompareView: View {
    @EnvironmentObject var state: AppState

    public init() {}

    private var comparisons: [VehicleComparison] {
        AnalyticsEngine.comparisons(vehicles: state.vehicles, fillUps: state.fillUps)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if comparisons.isEmpty {
                        emptyState
                    } else {
                        ForEach(comparisons) { c in
                            ComparisonCard(comparison: c)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Compare Vehicles")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 60)
            Image(systemName: "car.2.fill")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No Vehicles to Compare")
                .font(.headline)
            Text("Add vehicles in the Garage tab to compare efficiency and spending.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }
}

private struct ComparisonCard: View {
    let comparison: VehicleComparison
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: comparison.vehicle.type.sfSymbol)
                    .font(.title2)
                    .foregroundColor(.blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text(comparison.vehicle.name)
                        .font(.headline)
                    if !comparison.vehicle.description.isEmpty {
                        Text(comparison.vehicle.description)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
                Text(comparison.vehicle.typeLabel)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(UIColor.tertiarySystemBackground))
                    .cornerRadius(6)
            }

            Divider()

            let stats = comparison.stats
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                StatCol(title: "Avg Efficiency", value: state.formatMpg(stats.averageMpg))
                StatCol(title: "Cost / Mile", value: stats.costPerMile.map { String(format: "%@%.3f", state.repository.currencySymbol, $0) } ?? "—")
                StatCol(title: "Total Spent", value: state.formatPrice(stats.totalSpend))
                StatCol(title: "Total Dist", value: String(format: "%.0f %@", stats.totalMiles, state.repository.unitSettings.distance.short))
                StatCol(title: "Total Fuel", value: String(format: "%.1f %@", stats.totalGallons, state.repository.unitSettings.volume.short))
                StatCol(title: "Fill-ups", value: "\(stats.fillUps)")
            }
        }
        .padding()
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(12)
    }
}

private struct StatCol: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.subheadline)
                .fontWeight(.semibold)
        }
    }
}
