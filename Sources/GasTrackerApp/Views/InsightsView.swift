import SwiftUI
import Charts
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct InsightsView: View {
    @EnvironmentObject var state: AppState

    public init() {}

    private var stats: Stats {
        state.currentStats
    }

    private var monthlyData: [MonthlySpend] {
        AnalyticsEngine.monthlySpending(for: state.filteredFillUps)
    }

    private var efficiencyTrend: [EfficiencyPoint] {
        AnalyticsEngine.efficiencyTrend(for: state.filteredFillUps)
    }

    private var priceTrend: [PricePoint] {
        AnalyticsEngine.priceTrend(for: state.filteredFillUps)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Header Metrics Grid
                    metricsGrid

                    // Efficiency Trend Chart
                    if efficiencyTrend.count >= 2 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Efficiency Over Time")
                                .font(.headline)
                            Chart {
                                ForEach(efficiencyTrend) { pt in
                                    LineMark(
                                        x: .value("Date", pt.date),
                                        y: .value("Efficiency", pt.value)
                                    )
                                    .foregroundStyle(Color.green)
                                    .interpolationMethod(.monotone)

                                    PointMark(
                                        x: .value("Date", pt.date),
                                        y: .value("Efficiency", pt.value)
                                    )
                                    .foregroundStyle(Color.green)
                                }
                            }
                            .frame(height: 180)
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                        }
                        .padding()
                        .background(Color(UIColor.secondarySystemBackground))
                        .cornerRadius(12)
                    }

                    // Monthly Spending Chart
                    if !monthlyData.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Monthly Spending")
                                .font(.headline)
                            Chart {
                                ForEach(monthlyData) { m in
                                    BarMark(
                                        x: .value("Month", m.month),
                                        y: .value("Spend", m.totalSpend)
                                    )
                                    .foregroundStyle(Color.blue.gradient)
                                }
                            }
                            .frame(height: 180)
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                        }
                        .padding()
                        .background(Color(UIColor.secondarySystemBackground))
                        .cornerRadius(12)
                    }

                    // Price per Gallon Trend
                    if priceTrend.count >= 2 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Fuel Price Trend")
                                .font(.headline)
                            Chart {
                                ForEach(priceTrend) { pt in
                                    LineMark(
                                        x: .value("Date", pt.date),
                                        y: .value("Price", pt.price)
                                    )
                                    .foregroundStyle(Color.orange)

                                    PointMark(
                                        x: .value("Date", pt.date),
                                        y: .value("Price", pt.price)
                                    )
                                    .foregroundStyle(Color.orange)
                                }
                            }
                            .frame(height: 160)
                            .chartYAxis {
                                AxisMarks(position: .leading)
                            }
                        }
                        .padding()
                        .background(Color(UIColor.secondarySystemBackground))
                        .cornerRadius(12)
                    }
                }
                .padding()
            }
            .navigationTitle("Insights")
        }
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            InsightCard(title: "Average Efficiency", value: state.formatMpg(stats.averageMpg), icon: "gauge.medium", color: .green)
            InsightCard(title: "Cost Per Mile", value: stats.costPerMile.map { String(format: "%@%.3f/mi", state.repository.currencySymbol, $0) } ?? "—", icon: "dollarsign.circle", color: .blue)
            InsightCard(title: "Best Efficiency", value: state.formatMpg(stats.bestMpg), icon: "trophy.fill", color: .yellow)
            InsightCard(title: "Worst Efficiency", value: state.formatMpg(stats.worstMpg), icon: "arrow.down.right.circle", color: .orange)
            InsightCard(title: "Avg Fuel Price", value: stats.averagePricePerGallon.map { String(format: "%@%.3f", state.repository.currencySymbol, $0) } ?? "—", icon: "tag.fill", color: .purple)
            InsightCard(title: "Total Fill-ups", value: "\(stats.fillUps)", icon: "fuelpump.fill", color: .indigo)
        }
    }
}

private struct InsightCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(color)
                    .font(.title3)
                Spacer()
            }
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.headline)
                .fontWeight(.bold)
        }
        .padding(14)
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(12)
    }
}
