import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct AddFillUpView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var state: AppState

    let existingFillUp: FillUp?

    @State private var vehicleId: Int64 = 1
    @State private var date: Date = Date()
    @State private var gallonsText: String = ""
    @State private var priceText: String = ""
    @State private var totalCostText: String = ""
    @State private var tripMilesText: String = ""
    @State private var odometerText: String = ""
    @State private var fullTank: Bool = true
    @State private var skippedPrevious: Bool = false
    @State private var station: String = ""
    @State private var grade: String = "Regular"
    @State private var rating: String = "87"
    @State private var notes: String = ""

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public init(existingFillUp: FillUp? = nil) {
        self.existingFillUp = existingFillUp
    }

    private var selectedVehicle: Vehicle? {
        state.vehicles.first { $0.id == vehicleId } ?? state.vehicles.first
    }

    private var isElectric: Bool {
        selectedVehicle?.isElectric ?? false
    }

    public var body: some View {
        NavigationStack {
            Form {
                // Vehicle selection
                Section(header: Text("Vehicle")) {
                    Picker("Select Vehicle", selection: $vehicleId) {
                        ForEach(state.vehicles) { v in
                            Text(v.name).tag(v.id)
                        }
                    }
                    .onChange(of: vehicleId) { newId in
                        updateDefaultsForVehicle(newId)
                    }

                    DatePicker("Date", selection: $date, displayedComponents: [.date])
                }

                // Volume & Price
                Section(header: Text(isElectric ? "Charge Details" : "Fuel Details")) {
                    HStack {
                        Text(isElectric ? "Energy (kWh)" : "Volume (\(state.repository.unitSettings.volume.short))")
                        Spacer()
                        TextField("0.00", text: $gallonsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: gallonsText) { _ in recalculateTotal() }
                    }

                    HStack {
                        Text(isElectric ? "Price per kWh" : "Price per \(state.repository.unitSettings.volume.short)")
                        Spacer()
                        TextField("0.000", text: $priceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: priceText) { _ in recalculateTotal() }
                    }

                    HStack {
                        Text("Total Cost")
                        Spacer()
                        Text(state.repository.currencySymbol + (totalCostText.isEmpty ? "0.00" : totalCostText))
                            .fontWeight(.bold)
                            .foregroundColor(.primary)
                    }
                }

                // Mileage
                Section(header: Text("Distance & Odometer")) {
                    HStack {
                        Text("Trip Distance (\(state.repository.unitSettings.distance.short))")
                        Spacer()
                        TextField("0.0", text: $tripMilesText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }

                    HStack {
                        Text("Odometer Reading")
                        Spacer()
                        TextField("Optional", text: $odometerText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: odometerText) { newOdo in
                                computeTripFromOdometer(newOdo)
                            }
                    }

                    Toggle(isElectric ? "Charged to 100%" : "Full Tank (Filled completely)", isOn: $fullTank)
                    Toggle("Missed Previous Fill-up", isOn: $skippedPrevious)
                }

                // Station & Grades
                Section(header: Text("Location & Grade")) {
                    TextField(isElectric ? "Charging Station (e.g. Supercharger, Home)" : "Gas Station (e.g. Shell, Chevron)", text: $station)

                    let grades = (selectedVehicle?.powertrain ?? .gas).defaultGrades
                    Picker(selectedVehicle?.powertrain.gradeLabel ?? "Grade", selection: $grade) {
                        ForEach(grades, id: \.self) { g in
                            Text(g).tag(g)
                        }
                    }

                    HStack {
                        Text(selectedVehicle?.powertrain.ratingLabel ?? "Octane")
                        Spacer()
                        TextField("Optional", text: $rating)
                            .multilineTextAlignment(.trailing)
                    }
                }

                // Notes
                Section(header: Text("Notes")) {
                    TextField("Additional notes, road trip, driving conditions...", text: $notes, axis: .vertical)
                        .lineLimit(3...5)
                }
            }
            .navigationTitle(existingFillUp != nil ? "Edit Fill-up" : "Log Fill-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveFillUp()
                        dismiss()
                    }
                    .disabled(Double(gallonsText) ?? 0 <= 0 || Double(priceText) ?? 0 <= 0)
                }
            }
            .onAppear {
                populateForm()
            }
        }
    }

    private func populateForm() {
        if let f = existingFillUp {
            vehicleId = f.vehicleId
            if let parsedDate = Self.dateFormatter.date(from: f.date) {
                date = parsedDate
            }
            gallonsText = String(format: "%.2f", f.gallons)
            priceText = String(format: "%.3f", f.pricePerGallon)
            totalCostText = String(format: "%.2f", f.cost)
            tripMilesText = f.tripMiles > 0 ? String(format: "%.1f", f.tripMiles) : ""
            odometerText = f.odometerMiles.map { String(format: "%.0f", $0) } ?? ""
            fullTank = f.fullTank
            skippedPrevious = f.skippedPrevious
            station = f.station ?? ""
            grade = f.grade ?? "Regular"
            rating = f.rating ?? ""
            notes = f.notes ?? ""
        } else {
            vehicleId = state.currentVehicle?.id ?? 1
            updateDefaultsForVehicle(vehicleId)
        }
    }

    private func updateDefaultsForVehicle(_ vId: Int64) {
        guard let v = state.vehicles.first(where: { $0.id == vId }) else { return }
        grade = v.powertrain.defaultGrades.first ?? "Regular"
        rating = v.powertrain.defaultRatings.first ?? ""
    }

    private func recalculateTotal() {
        guard let gal = Double(gallonsText), let p = Double(priceText) else { return }
        totalCostText = String(format: "%.2f", gal * p)
    }

    private func computeTripFromOdometer(_ odoStr: String) {
        guard let currentOdo = Double(odoStr) else { return }
        // Find previous odometer reading for this vehicle
        let prevFillUps = state.fillUps.filter { $0.vehicleId == vehicleId && $0.odometerMiles != nil }
        if let lastOdo = prevFillUps.compactMap({ $0.odometerMiles }).max(), currentOdo > lastOdo {
            let diff = currentOdo - lastOdo
            tripMilesText = String(format: "%.1f", diff)
        }
    }

    private func saveFillUp() {
        let gallons = Double(gallonsText) ?? 0.0
        let price = Double(priceText) ?? 0.0
        let trip = Double(tripMilesText) ?? 0.0
        let odo = Double(odometerText)
        let dateStr = Self.dateFormatter.string(from: date)

        if let existing = existingFillUp {
            let updated = FillUp(
                id: existing.id,
                vehicleId: vehicleId,
                date: dateStr,
                gallons: gallons,
                pricePerGallon: price,
                tripMiles: trip,
                odometerMiles: odo,
                fullTank: fullTank,
                skippedPrevious: skippedPrevious,
                station: station.isEmpty ? nil : station,
                grade: grade.isEmpty ? nil : grade,
                notes: notes.isEmpty ? nil : notes,
                rating: rating.isEmpty ? nil : rating
            )
            state.updateFillUp(updated)
        } else {
            let newFillUp = FillUp(
                vehicleId: vehicleId,
                date: dateStr,
                gallons: gallons,
                pricePerGallon: price,
                tripMiles: trip,
                odometerMiles: odo,
                fullTank: fullTank,
                skippedPrevious: skippedPrevious,
                station: station.isEmpty ? nil : station,
                grade: grade.isEmpty ? nil : grade,
                notes: notes.isEmpty ? nil : notes,
                rating: rating.isEmpty ? nil : rating
            )
            state.addFillUp(newFillUp)
        }
    }
}
