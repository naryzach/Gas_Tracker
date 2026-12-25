import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct MainTabView: View {
    @EnvironmentObject var state: AppState
    @State private var selectedTab: Int = 0

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            HistoryView()
                .tabItem {
                    Label("Fill-ups", systemImage: "fuelpump.fill")
                }
                .tag(0)

            InsightsView()
                .tabItem {
                    Label("Insights", systemImage: "chart.xyaxis.line")
                }
                .tag(1)

            GarageView()
                .tabItem {
                    Label("Garage", systemImage: "car.2.fill")
                }
                .tag(2)

            CompareView()
                .tabItem {
                    Label("Compare", systemImage: "arrow.left.arrow.right")
                }
                .tag(3)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(4)
        }
        .sheet(isPresented: $state.showingAddSheet) {
            AddFillUpView(existingFillUp: nil)
        }
        .sheet(item: $state.editingFillUp) { item in
            AddFillUpView(existingFillUp: item)
        }
    }
}
