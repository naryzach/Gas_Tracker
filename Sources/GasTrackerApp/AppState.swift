import Foundation
import SwiftUI
import Combine
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public final class AppState: ObservableObject {
    @Published public var repository: GasTrackerRepository
    @Published public var selectedVehicleId: Int64?
    @Published public var showingAddSheet: Bool = false
    @Published public var editingFillUp: FillUp? = nil
    @Published public var editingVehicle: Vehicle? = nil
    @Published public var showingNewVehicleSheet: Bool = false

    public init(repository: GasTrackerRepository = GasTrackerRepository(baseDirectory: GasTrackerRepository.defaultLocation())) {
        self.repository = repository
        self.selectedVehicleId = repository.selectedVehicleId
    }

    public var vehicles: [Vehicle] {
        return repository.vehicles
    }

    public var fillUps: [FillUp] {
        return repository.fillUps
    }

    public var currentVehicle: Vehicle? {
        if let id = selectedVehicleId {
            return vehicles.first(where: { $0.id == id }) ?? vehicles.first
        }
        return vehicles.first
    }

    public var filteredFillUps: [FillUp] {
        if let vId = selectedVehicleId {
            return fillUps.filter { $0.vehicleId == vId }
        }
        return fillUps
    }

    public var currentStats: Stats {
        return Stats.compute(for: filteredFillUps)
    }

    public func refresh() {
        objectWillChange.send()
    }

    public func selectVehicle(id: Int64?) {
        selectedVehicleId = id
        repository.selectVehicle(id: id)
        refresh()
    }

    public func addVehicle(_ vehicle: Vehicle) {
        let id = repository.addVehicle(vehicle)
        selectedVehicleId = id
        refresh()
    }

    public func updateVehicle(_ vehicle: Vehicle) {
        repository.updateVehicle(vehicle)
        refresh()
    }

    public func deleteVehicle(id: Int64) {
        repository.deleteVehicle(id: id)
        if selectedVehicleId == id {
            selectedVehicleId = repository.selectedVehicleId
        }
        refresh()
    }

    public func addFillUp(_ fillUp: FillUp) {
        _ = repository.addFillUp(fillUp)
        refresh()
    }

    public func updateFillUp(_ fillUp: FillUp) {
        repository.updateFillUp(fillUp)
        refresh()
    }

    public func deleteFillUp(id: Int64) {
        repository.deleteFillUp(id: id)
        refresh()
    }

    public func formatPrice(_ amount: Double) -> String {
        return String(format: "%@%.2f", repository.currencySymbol, amount)
    }

    public func formatMpg(_ mpg: Double?) -> String {
        guard let mpg = mpg, mpg > 0 else { return "—" }
        return String(format: "%.1f %@", mpg, repository.unitSettings.efficiency.label)
    }
}
