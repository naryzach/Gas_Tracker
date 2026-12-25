import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

@main
public struct GasTrackerApp: App {
    @StateObject private var appState = AppState()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(appState)
        }
    }
}
