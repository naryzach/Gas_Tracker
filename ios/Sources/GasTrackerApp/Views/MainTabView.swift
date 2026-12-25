import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct MainTabView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var systemScheme

    public init() {}

    private var isDark: Bool {
        switch state.prefs.themeMode {
        case .system: return systemScheme == .dark
        case .light: return false
        case .dark: return true
        }
    }

    private var colors: GasColors {
        GasColors.resolved(dark: isDark, paletteId: state.prefs.palette)
    }

    private var showBottomBar: Bool {
        state.navPath.isEmpty
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $state.navPath) {
                VStack(spacing: 0) {
                    ZStack {
                        switch state.selectedRoute {
                        case .add:
                            AddFillUpView(editing: false)
                        case .insights:
                            InsightsView()
                        case .history:
                            HistoryView()
                        case .compare:
                            CompareView()
                        case .garage:
                            GarageView()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showBottomBar {
                        GasBottomBar(
                            route: state.selectedRoute,
                            centerDim: state.selectedRoute == .add && !state.form.hasInput,
                            onSelectTab: { tab in
                                state.goTop(tab.route)
                            },
                            onCenter: {
                                if state.selectedRoute == .add {
                                    state.saveFillUp()
                                } else {
                                    state.goTop(.add)
                                }
                            }
                        )
                    }
                }
                .background(colors.bg.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppDestination.self) { dest in
                    destinationView(for: dest)
                        .toolbar(.hidden, for: .navigationBar)
                        .background(colors.bg.ignoresSafeArea())
                }
            }

            if let toast = state.toast {
                ToastBannerView(toast: toast) {
                    state.performUndo()
                }
                .padding(.bottom, showBottomBar ? 92 : 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.toast?.id)
            }
        }
        .preferredColorScheme(state.prefs.themeMode.preferredColorScheme)
        .environment(\.gasColors, colors)
        .tint(colors.accText)
    }

    @ViewBuilder
    private func destinationView(for dest: AppDestination) -> some View {
        switch dest {
        case .settings:
            SettingsView()
        case .units:
            UnitsView()
        case .appearance:
            AppearanceView()
        case .choices:
            ChoicesView()
        case .backup:
            BackupView()
        case .backupServer:
            BackupServerView()
        case .vehicleDetail(let id):
            VehicleDetailView(vehicleId: id)
        case .vehicleEdit(let id):
            VehicleEditView(vehicleId: id)
        case .entryDetail(let id):
            EntryDetailView(entryId: id)
        case .entryEdit:
            AddFillUpView(editing: true)
        }
    }
}
