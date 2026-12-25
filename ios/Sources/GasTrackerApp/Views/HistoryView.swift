import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct HistoryView: View {
    @EnvironmentObject var state: AppState
    @State private var searchText = ""

    public init() {}

    private var mpgMap: [Int64: Double] {
        return Efficiency.mpgByFillUp(state.fillUps)
    }

    private var displayedFillUps: [FillUp] {
        let list = state.filteredFillUps
        if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            return list.sorted { $0.date > $1.date }
        }
        let q = searchText.lowercased()
        return list.filter {
            $0.date.contains(q) ||
            ($0.station?.lowercased().contains(q) ?? false) ||
            ($0.notes?.lowercased().contains(q) ?? false) ||
            ($0.grade?.lowercased().contains(q) ?? false)
        }.sorted { $0.date > $1.date }
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Vehicle selection picker bar
                vehicleSelectorBar

                // Stats summary header
                statsSummaryCard

                // Fill-ups list
                if displayedFillUps.isEmpty {
                    emptyStateView
                } else {
                    List {
                        ForEach(displayedFillUps) { f in
                            FillUpRow(fillUp: f, mpg: mpgMap[f.id])
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    state.editingFillUp = f
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        state.deleteFillUp(id: f.id)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                    .searchable(text: $searchText, prompt: "Search stations, grades, notes...")
                }
            }
            .navigationTitle("Fill-ups")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        state.showingAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                }
            }
        }
    }

    private var vehicleSelectorBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(
                    title: "All Vehicles",
                    isSelected: state.selectedVehicleId == nil,
                    action: { state.selectVehicle(id: nil) }
                )

                ForEach(state.vehicles) { v in
                    FilterChip(
                        title: v.name,
                        icon: v.type.sfSymbol,
                        isSelected: state.selectedVehicleId == v.id,
                        action: { state.selectVehicle(id: v.id) }
                    )
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(UIColor.secondarySystemBackground))
    }

    private var statsSummaryCard: some View {
        let stats = state.currentStats
        return HStack(spacing: 16) {
            StatMetricItem(title: "Avg Efficiency", value: state.formatMpg(stats.averageMpg), icon: "gauge.with.dots.needle.bottom.50percent")
            Divider().frame(height: 36)
            StatMetricItem(title: "Total Spent", value: state.formatPrice(stats.totalSpend), icon: "dollarsign.circle")
            Divider().frame(height: 36)
            StatMetricItem(title: "Total Dist", value: String(format: "%.0f %@", stats.totalMiles, state.repository.unitSettings.distance.short), icon: "road.lanes")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(UIColor.systemBackground))
        .overlay(Divider(), alignment: .bottom)
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "fuelpump")
                .font(.system(size: 48))
                .foregroundColor(.secondary.opacity(0.7))
            Text("No Fill-ups Found")
                .font(.headline)
            Text("Tap the + button above to log your first fill-up or charge.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
        }
    }
}

private struct FilterChip: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = icon {
                    Image(systemName: icon)
                }
                Text(title)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color.blue : Color(UIColor.tertiarySystemBackground))
            .foregroundColor(isSelected ? .white : .primary)
            .cornerRadius(16)
        }
    }
}

private struct StatMetricItem: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(title)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Text(value)
                .font(.subheadline)
                .fontWeight(.bold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FillUpRow: View {
    let fillUp: FillUp
    let mpg: Double?
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .center, spacing: 2) {
                if let mpg = mpg, mpg > 0 {
                    Text(String(format: "%.1f", mpg))
                        .font(.headline)
                        .fontWeight(.bold)
                        .foregroundColor(.green)
                    Text(state.repository.unitSettings.efficiency.label)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else if !fillUp.fullTank {
                    Image(systemName: "drop.triangle")
                        .foregroundColor(.orange)
                    Text("Partial")
                        .font(.caption2)
                        .foregroundColor(.orange)
                } else if fillUp.skippedPrevious {
                    Image(systemName: "forward.end.alt")
                        .foregroundColor(.secondary)
                    Text("Missed")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    Image(systemName: "fuelpump")
                        .foregroundColor(.secondary)
                    Text("First")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 58)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(fillUp.date)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Spacer()
                    Text(state.formatPrice(fillUp.cost))
                        .font(.subheadline)
                        .fontWeight(.bold)
                }

                HStack(spacing: 8) {
                    Text(String(format: "%.2f gal", fillUp.gallons))
                    Text("·")
                    Text(String(format: "%@%.3f/gal", state.repository.currencySymbol, fillUp.pricePerGallon))
                    if fillUp.tripMiles > 0 {
                        Text("·")
                        Text(String(format: "%.0f mi", fillUp.tripMiles))
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)

                if let station = fillUp.station, !station.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.caption2)
                        Text(station)
                        if let grade = fillUp.grade, !grade.isEmpty {
                            Text("(\(grade))")
                        }
                    }
                    .font(.caption2)
                    .foregroundColor(.blue)
                }

                if let notes = fillUp.notes, !notes.isEmpty {
                    Text(notes)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
