import Foundation

public struct GasTrackerDatabasePayload: Codable, Sendable {
    public var vehicles: [Vehicle]
    public var fillUps: [FillUp]
    public var prefs: AppPrefs?
    public var hasInitialized: Bool?
    // Legacy fields for seamless migration from v1 iOS JSON
    public var unitSettings: UnitSettings?
    public var currencySymbol: String?
    public var selectedVehicleId: Int64?

    public init(
        vehicles: [Vehicle] = [],
        fillUps: [FillUp] = [],
        prefs: AppPrefs = AppPrefs(),
        hasInitialized: Bool = true,
        selectedVehicleId: Int64? = nil
    ) {
        self.vehicles = vehicles
        self.fillUps = fillUps
        self.prefs = prefs
        self.hasInitialized = hasInitialized
        self.unitSettings = prefs.units
        self.currencySymbol = prefs.currency.symbol()
        self.selectedVehicleId = selectedVehicleId
    }
}

public enum RestoreMode: String, CaseIterable, Identifiable, Sendable {
    case replace
    case merge

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .replace: return "Replace"
        case .merge: return "Merge"
        }
    }
}

public final class GasTrackerRepository: @unchecked Sendable {
    public let baseDirectory: URL
    private let dbFile: URL
    private let lock = NSLock()

    public private(set) var vehicles: [Vehicle] = []
    public private(set) var fillUps: [FillUp] = []
    public private(set) var prefs: AppPrefs = AppPrefs()
    public private(set) var selectedVehicleId: Int64? = nil
    public private(set) var hasInitialized: Bool = false

    public var unitSettings: UnitSettings {
        prefs.units
    }

    public var currencySymbol: String {
        prefs.currency.symbol()
    }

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
            // Start cleanly with no resurrected demo fill-ups (matches Android v2.0.2).
            self.vehicles = []
            self.fillUps = []
            self.prefs = AppPrefs()
            self.selectedVehicleId = nil
            self.hasInitialized = true
            saveLocked()
            return
        }

        let decoder = JSONDecoder()
        if let payload = try? decoder.decode(GasTrackerDatabasePayload.self, from: data) {
            self.vehicles = payload.vehicles
            self.fillUps = payload.fillUps
            if let loadedPrefs = payload.prefs {
                self.prefs = loadedPrefs
            } else {
                var migrated = AppPrefs()
                if let u = payload.unitSettings { migrated.units = u }
                if let sym = payload.currencySymbol { migrated.currency = CurrencySetting.fromSymbol(sym) }
                self.prefs = migrated
            }
            self.selectedVehicleId = payload.selectedVehicleId ?? (prefs.lastVehicleId > 0 ? prefs.lastVehicleId : vehicles.first?.id)
            self.hasInitialized = true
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
            prefs: self.prefs,
            hasInitialized: true,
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
        if let id = id {
            self.prefs.lastVehicleId = id
        }
        saveLocked()
    }

    @discardableResult
    public func addVehicle(_ vehicle: Vehicle) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        var v = vehicle
        let nextId = (vehicles.map(\.id).max() ?? 0) + 1
        v.id = nextId
        vehicles.append(v)
        if selectedVehicleId == nil {
            selectedVehicleId = nextId
            prefs.lastVehicleId = nextId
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
        if prefs.lastVehicleId == id {
            prefs.lastVehicleId = vehicles.first?.id ?? 0
        }
        saveLocked()
    }

    // MARK: - Fill-Up Management

    @discardableResult
    public func addFillUp(_ fillUp: FillUp) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        var f = fillUp
        let nextId = (fillUps.map(\.id).max() ?? 0) + 1
        f.id = nextId
        fillUps.append(f)
        saveLocked()
        return nextId
    }

    /// Re-inserts a previously deleted fill-up (for Undo delete).
    @discardableResult
    public func restoreFillUp(_ fillUp: FillUp) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        var f = fillUp
        if f.id <= 0 || fillUps.contains(where: { $0.id == f.id }) {
            f.id = (fillUps.map(\.id).max() ?? 0) + 1
        }
        fillUps.append(f)
        saveLocked()
        return f.id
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

    /// Replaces every vehicle and fill-up (used by Backup Restore in Replace mode).
    public func replaceAll(vehicles newVehicles: [Vehicle], fillUps newFillUps: [FillUp]) {
        lock.lock()
        defer { lock.unlock() }
        self.vehicles = newVehicles
        var nextFillId: Int64 = 1
        self.fillUps = newFillUps.map { f in
            var copy = f
            copy.id = nextFillId
            nextFillId += 1
            return copy
        }
        self.selectedVehicleId = newVehicles.first?.id
        self.prefs.lastVehicleId = newVehicles.first?.id ?? 0
        saveLocked()
    }

    /// Merges vehicles and fill-ups from a backup without duplicating matching entries.
    /// Returns `(addedVehicles, addedFillUps, skippedFillUps)`.
    @discardableResult
    public func mergeAll(vehicles incomingVehicles: [Vehicle], fillUps incomingFillUps: [FillUp]) -> (addedVehicles: Int, addedFillUps: Int, skippedFillUps: Int) {
        lock.lock()
        defer { lock.unlock() }

        var idMap: [Int64: Int64] = [:]
        var existingByName: [String: Vehicle] = [:]
        for v in vehicles {
            existingByName[v.name.lowercased()] = v
        }

        var addedVehicles = 0
        for inc in incomingVehicles {
            let key = inc.name.lowercased()
            if let match = existingByName[key] {
                idMap[inc.id] = match.id
            } else {
                let nextVId = (vehicles.map(\.id).max() ?? 0) + 1
                var created = inc
                created.id = nextVId
                vehicles.append(created)
                existingByName[key] = created
                idMap[inc.id] = nextVId
                addedVehicles += 1
            }
        }

        var addedFillUps = 0
        var skippedFillUps = 0
        for inc in incomingFillUps {
            guard let targetVehicleId = idMap[inc.vehicleId] else {
                skippedFillUps += 1
                continue
            }
            let duplicate = fillUps.contains { existing in
                existing.vehicleId == targetVehicleId &&
                existing.date == inc.date &&
                abs(existing.gallons - inc.gallons) < 0.001 &&
                abs(existing.tripMiles - inc.tripMiles) < 0.001 &&
                abs(existing.pricePerGallon - inc.pricePerGallon) < 0.001
            }
            if duplicate {
                skippedFillUps += 1
                continue
            }
            let nextFId = (fillUps.map(\.id).max() ?? 0) + 1
            var copy = inc
            copy.id = nextFId
            copy.vehicleId = targetVehicleId
            fillUps.append(copy)
            addedFillUps += 1
        }

        if selectedVehicleId == nil {
            selectedVehicleId = vehicles.first?.id
        }
        saveLocked()
        return (addedVehicles, addedFillUps, skippedFillUps)
    }

    // MARK: - Settings Management

    public func updatePrefs(_ transform: (inout AppPrefs) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        transform(&self.prefs)
        saveLocked()
    }

    public func applyBackupPrefs(_ backupPrefs: AppPrefs) {
        lock.lock()
        defer { lock.unlock() }
        let keepLastVehicle = self.prefs.lastVehicleId
        self.prefs = backupPrefs
        self.prefs.lastVehicleId = keepLastVehicle
        saveLocked()
    }

    public func updateUnitSettings(_ settings: UnitSettings) {
        lock.lock()
        defer { lock.unlock() }
        self.prefs.units = settings
        saveLocked()
    }

    public func updateCurrency(_ currency: CurrencySetting) {
        lock.lock()
        defer { lock.unlock() }
        self.prefs.currency = currency
        saveLocked()
    }

    public func updateCurrencySymbol(_ symbol: String) {
        updateCurrency(CurrencySetting.fromSymbol(symbol))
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

        var vehicleMap: [String: Vehicle] = [:]
        for v in vehicles {
            vehicleMap[v.name.lowercased()] = v
        }

        for row in rows {
            let cleanName = InputRules.cleanVehicleName(row.vehicle)
            let vKey = (cleanName.isEmpty ? "imported vehicle" : cleanName).lowercased()
            var targetVehicle = vehicleMap[vKey]

            if targetVehicle == nil {
                let nextVId = (vehicles.map(\.id).max() ?? 0) + 1
                let newV = Vehicle(
                    id: nextVId,
                    name: cleanName.isEmpty ? "Imported Vehicle" : cleanName,
                    type: row.electric ? .car : VehicleType.inferFromAverageGallons(row.gallons),
                    color: VehicleColors.forIndex(vehicles.count),
                    powertrain: row.electric ? .electric : .gas
                )
                vehicles.append(newV)
                targetVehicle = newV
                vehicleMap[vKey] = newV
            }

            guard let vehicle = targetVehicle else {
                skippedCount += 1
                continue
            }

            // Skip mismatched powertrain rows or invalid rows
            guard vehicle.isElectric == row.electric,
                  row.gallons > 0,
                  row.price >= 0,
                  row.miles >= 0,
                  let normalizedDate = InputRules.normalizeDate(row.date)
            else {
                skippedCount += 1
                continue
            }

            let isDuplicate = fillUps.contains {
                $0.vehicleId == vehicle.id && $0.date == normalizedDate &&
                abs($0.gallons - row.gallons) < 0.001 &&
                abs($0.tripMiles - row.miles) < 0.001
            }

            if isDuplicate {
                skippedCount += 1
                continue
            }

            let nextFId = (fillUps.map(\.id).max() ?? 0) + 1
            let fillUp = FillUp(
                id: nextFId,
                vehicleId: vehicle.id,
                date: normalizedDate,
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

        if selectedVehicleId == nil {
            selectedVehicleId = vehicles.first?.id
        }
        saveLocked()
        return (importedCount, skippedCount)
    }
}
