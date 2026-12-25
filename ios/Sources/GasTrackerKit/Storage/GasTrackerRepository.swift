import Foundation

public struct GasTrackerDatabasePayload: Codable, Sendable {
    public var vehicles: [Vehicle]
    public var fillUps: [FillUp]
    public var unitSettings: UnitSettings
    public var currencySymbol: String
    public var selectedVehicleId: Int64?

    public init(
        vehicles: [Vehicle] = [],
        fillUps: [FillUp] = [],
        unitSettings: UnitSettings = UnitSettings(),
        currencySymbol: String = "$",
        selectedVehicleId: Int64? = nil
    ) {
        self.vehicles = vehicles
        self.fillUps = fillUps
        self.unitSettings = unitSettings
        self.currencySymbol = currencySymbol
        self.selectedVehicleId = selectedVehicleId
    }
}

public final class GasTrackerRepository: @unchecked Sendable {
    public let baseDirectory: URL
    private let dbFile: URL
    private let lock = NSLock()

    public private(set) var vehicles: [Vehicle] = []
    public private(set) var fillUps: [FillUp] = []
    public private(set) var unitSettings: UnitSettings = UnitSettings()
    public private(set) var currencySymbol: String = "$"
    public private(set) var selectedVehicleId: Int64? = nil

    public init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory
        self.dbFile = baseDirectory.appendingPathComponent("gas_tracker.json")
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        load()
    }

    public static func defaultLocation() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("GasTracker", isDirectory: true)
    }

    public func load() {
        lock.lock()
        defer { lock.unlock() }

        guard let data = try? Data(contentsOf: dbFile) else {
            let defaultVehicle = Vehicle(id: 1, name: "Toyota RAV4", type: .suv, color: VehicleColors.choices[0], make: "Toyota", model: "RAV4", year: 2023, tankGallons: 14.5, powertrain: .gas)
            self.vehicles = [defaultVehicle]
            self.selectedVehicleId = 1
            self.fillUps = [
                FillUp(id: 1, vehicleId: 1, date: "2026-10-01", gallons: 11.2, pricePerGallon: 3.45, tripMiles: 380.0, odometerMiles: 14200.0, fullTank: true, skippedPrevious: false, station: "Chevron", grade: "Regular", notes: "Highway commute"),
                FillUp(id: 2, vehicleId: 1, date: "2026-10-08", gallons: 10.6, pricePerGallon: 3.42, tripMiles: 372.0, odometerMiles: 14572.0, fullTank: true, skippedPrevious: false, station: "Shell", grade: "Regular", notes: "City driving"),
                FillUp(id: 3, vehicleId: 1, date: "2026-10-15", gallons: 10.9, pricePerGallon: 3.49, tripMiles: 388.0, odometerMiles: 14960.0, fullTank: true, skippedPrevious: false, station: "Costco Gas", grade: "Regular", notes: "Weekend trip"),
                FillUp(id: 4, vehicleId: 1, date: "2026-10-22", gallons: 11.1, pricePerGallon: 3.52, tripMiles: 395.0, odometerMiles: 15355.0, fullTank: true, skippedPrevious: false, station: "Chevron", grade: "Regular", notes: "Commute")
            ]
            saveLocked()
            return
        }

        let decoder = JSONDecoder()
        if let payload = try? decoder.decode(GasTrackerDatabasePayload.self, from: data) {
            self.vehicles = payload.vehicles
            self.fillUps = payload.fillUps
            self.unitSettings = payload.unitSettings
            self.currencySymbol = payload.currencySymbol
            self.selectedVehicleId = payload.selectedVehicleId ?? vehicles.first?.id
        }
    }

    public func save() {
        lock.lock()
        defer { lock.unlock() }
        saveLocked()
    }

    private func saveLocked() {
        let payload = GasTrackerDatabasePayload(
            vehicles: self.vehicles,
            fillUps: self.fillUps,
            unitSettings: self.unitSettings,
            currencySymbol: self.currencySymbol,
            selectedVehicleId: self.selectedVehicleId
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(payload) {
            try? data.write(to: dbFile, options: .atomic)
        }
    }

    // MARK: - Vehicle Management

    public func selectVehicle(id: Int64?) {
        lock.lock()
        defer { lock.unlock() }
        self.selectedVehicleId = id
        saveLocked()
    }

    public func addVehicle(_ vehicle: Vehicle) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        var v = vehicle
        let nextId = (vehicles.map { $0.id }.max() ?? 0) + 1
        v.id = nextId
        vehicles.append(v)
        if selectedVehicleId == nil {
            selectedVehicleId = nextId
        }
        saveLocked()
        return nextId
    }

    public func updateVehicle(_ vehicle: Vehicle) {
        lock.lock()
        defer { lock.unlock() }
        if let idx = vehicles.firstIndex(where: { $0.id == vehicle.id }) {
            vehicles[idx] = vehicle
            saveLocked()
        }
    }

    public func deleteVehicle(id: Int64) {
        lock.lock()
        defer { lock.unlock() }
        vehicles.removeAll { $0.id == id }
        fillUps.removeAll { $0.vehicleId == id }
        if selectedVehicleId == id {
            selectedVehicleId = vehicles.first?.id
        }
        saveLocked()
    }

    // MARK: - Fill-Up Management

    public func addFillUp(_ fillUp: FillUp) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        var f = fillUp
        let nextId = (fillUps.map { $0.id }.max() ?? 0) + 1
        f.id = nextId
        fillUps.append(f)
        saveLocked()
        return nextId
    }

    public func updateFillUp(_ fillUp: FillUp) {
        lock.lock()
        defer { lock.unlock() }
        if let idx = fillUps.firstIndex(where: { $0.id == fillUp.id }) {
            fillUps[idx] = fillUp
            saveLocked()
        }
    }

    public func deleteFillUp(id: Int64) {
        lock.lock()
        defer { lock.unlock() }
        fillUps.removeAll { $0.id == id }
        saveLocked()
    }

    public func deleteAllFillUps(for vehicleId: Int64? = nil) {
        lock.lock()
        defer { lock.unlock() }
        if let vId = vehicleId {
            fillUps.removeAll { $0.vehicleId == vId }
        } else {
            fillUps.removeAll()
        }
        saveLocked()
    }

    // MARK: - Settings Management

    public func updateUnitSettings(_ settings: UnitSettings) {
        lock.lock()
        defer { lock.unlock() }
        self.unitSettings = settings
        saveLocked()
    }

    public func updateCurrencySymbol(_ symbol: String) {
        lock.lock()
        defer { lock.unlock() }
        self.currencySymbol = symbol
        saveLocked()
    }

    // MARK: - CSV Import & Export

    public func exportCsv() -> String {
        lock.lock()
        defer { lock.unlock() }
        return CsvFormat.export(fillUps: fillUps, vehicles: vehicles)
    }

    public func importCsv(_ csvText: String) -> (imported: Int, skipped: Int) {
        lock.lock()
        defer { lock.unlock() }

        let rows = CsvFormat.parse(csvText)
        guard !rows.isEmpty else { return (0, 0) }

        var importedCount = 0
        var skippedCount = 0

        // Create missing vehicles as needed
        var vehicleMap: [String: Int64] = [:]
        for v in vehicles {
            vehicleMap[v.name.lowercased()] = v.id
        }

        for row in rows {
            let vKey = row.vehicle.trimmingCharacters(in: .whitespaces).lowercased()
            var vehicleId = vehicleMap[vKey]

            if vehicleId == nil {
                let nextVId = (vehicles.map { $0.id }.max() ?? 0) + 1
                let newV = Vehicle(
                    id: nextVId,
                    name: row.vehicle.isEmpty ? "Imported Vehicle" : row.vehicle,
                    type: row.electric ? .car : VehicleType.inferFromAverageGallons(row.gallons),
                    color: VehicleColors.forIndex(vehicles.count),
                    powertrain: row.electric ? .electric : .gas
                )
                vehicles.append(newV)
                vehicleId = nextVId
                vehicleMap[vKey] = nextVId
            }

            guard let vId = vehicleId else {
                skippedCount += 1
                continue
            }

            // Check for duplicate (same vehicle, date, gallons, miles)
            let isDuplicate = fillUps.contains {
                $0.vehicleId == vId && $0.date == row.date &&
                abs($0.gallons - row.gallons) < 0.001 &&
                abs($0.tripMiles - row.miles) < 0.001
            }

            if isDuplicate {
                skippedCount += 1
                continue
            }

            let nextFId = (fillUps.map { $0.id }.max() ?? 0) + 1
            let fillUp = FillUp(
                id: nextFId,
                vehicleId: vId,
                date: row.date,
                gallons: row.gallons,
                pricePerGallon: row.price,
                tripMiles: row.miles,
                odometerMiles: row.odometer,
                fullTank: row.fullTank,
                skippedPrevious: row.missedPrevious,
                station: row.station,
                grade: row.grade,
                notes: row.notes,
                rating: row.rating
            )
            fillUps.append(fillUp)
            importedCount += 1
        }

        saveLocked()
        return (importedCount, skippedCount)
    }
}
