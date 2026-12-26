import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct MainTabView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var keyboardUp = false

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

    /// Hidden above the keyboard, where it would take the room that the form needs.
    private var showBottomBar: Bool {
        state.navPath.isEmpty && !keyboardUp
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
                .background(SwipeBack { state.navPath.last?.keepsInput != true })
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
                .onTapGesture { state.dismissToast() }
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: state.toast?.id)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active: state.becameActive()
            case .background: state.leftScreen()
            default: break
            }
        }
        .task { state.becameActive() }
        .alert(
            state.problem?.title ?? "",
            isPresented: Binding(get: { state.problem != nil }, set: { if !$0 { state.problem = nil } }),
            presenting: state.problem
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(problem.message)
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
