import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct GarageView: View {
    @EnvironmentObject var state: AppState
    @State private var showingAddVehicle = false
    @State private var vehicleToEdit: Vehicle? = nil

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                ForEach(state.vehicles) { v in
                    VehicleCardRow(vehicle: v)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            vehicleToEdit = v
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if state.vehicles.count > 1 {
                                Button(role: .destructive) {
                                    state.deleteVehicle(id: v.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Garage")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddVehicle = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddVehicle) {
                VehicleEditSheet(vehicleToEdit: nil)
            }
            .sheet(item: $vehicleToEdit) { v in
                VehicleEditSheet(vehicleToEdit: v)
            }
        }
    }
}

private struct VehicleCardRow: View {
    let vehicle: Vehicle
    @EnvironmentObject var state: AppState

    private var stats: Stats {
        let vFillUps = state.fillUps.filter { $0.vehicleId == vehicle.id }
        return Stats.compute(for: vFillUps)
    }

    private var vehicleColor: Color {
        let hex = UInt32(vehicle.color & 0xFFFFFFFF)
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    var body: some View {
        HStack(spacing: 16) {
            Circle()
                .fill(vehicleColor)
                .frame(width: 48, height: 48)
                .overlay(
                    Image(systemName: vehicle.type.sfSymbol)
                        .foregroundColor(.white)
                        .font(.title3)
                )

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(vehicle.name)
                        .font(.headline)
                    if vehicle.isElectric {
                        Text("EV")
                            .font(.caption2)
                            .fontWeight(.bold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.2))
                            .foregroundColor(.green)
                            .cornerRadius(4)
                    }
                }

                if !vehicle.description.isEmpty {
                    Text(vehicle.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack(spacing: 8) {
                    Text("\(stats.fillUps) fill-ups")
                    Text("·")
                    Text(state.formatMpg(stats.averageMpg))
                    Text("·")
                    Text(String(format: "%.0f %@", stats.totalMiles, state.repository.unitSettings.distance.short))
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

public struct VehicleEditSheet: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: AppState

    let vehicleToEdit: Vehicle?

    @State private var name: String = ""
    @State private var make: String = ""
    @State private var model: String = ""
    @State private var yearText: String = ""
    @State private var type: VehicleType = .car
    @State private var powertrain: Powertrain = .gas
    @State private var selectedColor: Int64 = VehicleColors.choices[0]
    @State private var tankCapacityText: String = ""
    @State private var startOdometerText: String = ""

    public init(vehicleToEdit: Vehicle? = nil) {
        self.vehicleToEdit = vehicleToEdit
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("General Info")) {
                    TextField("Vehicle Name (e.g. My Civic)", text: $name)
                    Picker("Vehicle Type", selection: $type) {
                        ForEach(VehicleType.allCases, id: \.self) { t in
                            Text(t.label).tag(t)
                        }
                    }
                    Picker("Powertrain", selection: $powertrain) {
                        ForEach(Powertrain.allCases, id: \.self) { p in
                            Text(p.label).tag(p)
                        }
                    }
                }

                Section(header: Text("Details (Optional)")) {
                    TextField("Make (e.g. Honda)", text: $make)
                    TextField("Model (e.g. Accord)", text: $model)
                    TextField("Year (e.g. 2023)", text: $yearText)
                        .keyboardType(.numberPad)
                    TextField(powertrain == .electric ? "Battery Capacity (kWh)" : "Fuel Tank Capacity (gal)", text: $tankCapacityText)
                        .keyboardType(.decimalPad)
                    TextField("Starting Odometer", text: $startOdometerText)
                        .keyboardType(.decimalPad)
                }

                Section(header: Text("Accent Color")) {
                    HStack(spacing: 12) {
                        ForEach(VehicleColors.choices, id: \.self) { c in
                            let hex = UInt32(c & 0xFFFFFFFF)
                            let color = Color(red: Double((hex >> 16) & 0xFF) / 255.0,
                                              green: Double((hex >> 8) & 0xFF) / 255.0,
                                              blue: Double(hex & 0xFF) / 255.0)
                            Circle()
                                .fill(color)
                                .frame(width: 32, height: 32)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: selectedColor == c ? 3 : 0)
                                )
                                .onTapGesture {
                                    selectedColor = c
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(vehicleToEdit != nil ? "Edit Vehicle" : "Add Vehicle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveVehicle()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let v = vehicleToEdit {
                    name = v.name
                    make = v.make ?? ""
                    model = v.model ?? ""
                    yearText = v.year.map { "\($0)" } ?? ""
                    type = v.type
                    powertrain = v.powertrain
                    selectedColor = v.color
                    tankCapacityText = v.tankGallons.map { String(format: "%.1f", $0) } ?? ""
                    startOdometerText = v.startOdometerMiles.map { String(format: "%.0f", $0) } ?? ""
                }
            }
        }
    }

    private func saveVehicle() {
        let yr = Int(yearText)
        let tank = Double(tankCapacityText)
        let odo = Double(startOdometerText)

        if let existing = vehicleToEdit {
            let updated = Vehicle(
                id: existing.id,
                name: name,
                type: type,
                color: selectedColor,
                make: make.isEmpty ? nil : make,
                model: model.isEmpty ? nil : model,
                year: yr,
                tankGallons: tank,
                fuelType: nil,
                startOdometerMiles: odo,
                powertrain: powertrain
            )
            state.updateVehicle(updated)
        } else {
            let newV = Vehicle(
                name: name,
                type: type,
                color: selectedColor,
                make: make.isEmpty ? nil : make,
                model: model.isEmpty ? nil : model,
                year: yr,
                tankGallons: tank,
                fuelType: nil,
                startOdometerMiles: odo,
                powertrain: powertrain
            )
            state.addVehicle(newV)
        }
    }
}
