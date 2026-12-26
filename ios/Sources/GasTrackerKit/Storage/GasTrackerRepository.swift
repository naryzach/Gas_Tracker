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

    /// Leaves out an entry that can't be read, and keeps all the others.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard c.contains(.vehicles) || c.contains(.fillUps) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "This is no Gas Tracker file."))
        }
        vehicles = c.list(.vehicles)
        fillUps = c.list(.fillUps)
        prefs = c.value(.prefs)
        hasInitialized = c.value(.hasInitialized)
        unitSettings = c.value(.unitSettings)
        currencySymbol = c.value(.currencySymbol)
        selectedVehicleId = c.value(.selectedVehicleId)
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

/// Vehicles, fill-ups and settings, in one JSON file. Can be used from any thread.
public final class GasTrackerRepository: @unchecked Sendable {
    /// All data at one moment.
    public struct Snapshot: Equatable, Sendable {
        public var vehicles: [Vehicle] = []
        public var fillUps: [FillUp] = []
        public var prefs = AppPrefs()
        public var selectedVehicleId: Int64?
    }

    public let baseDirectory: URL
    private let file: DataFile
    private let lock = NSLock()
    private var data = Snapshot()
    private var changes = 0

    public var vehicles: [Vehicle] { snapshot().vehicles }
    public var fillUps: [FillUp] { snapshot().fillUps }
    public var prefs: AppPrefs { snapshot().prefs }
    public var selectedVehicleId: Int64? { snapshot().selectedVehicleId }
    public var unitSettings: UnitSettings { prefs.units }
    public var currencySymbol: String { prefs.currency.symbol() }

    /// - Parameter saveDelay: how long to collect changes before they are written. 0 writes every change at once.
    public init(baseDirectory: URL, saveDelay: TimeInterval = 0) {
        self.baseDirectory = baseDirectory
        self.file = DataFile(url: baseDirectory.appendingPathComponent("gas_tracker.json"), delay: saveDelay)
        load()
    }

    public static func defaultLocation() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("GasTracker", isDirectory: true)
    }

    public func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return data
    }

    /// Goes up with every change, so that what was worked out from the data can be kept until then.
    public var revision: Int {
        lock.lock()
        defer { lock.unlock() }
        return changes
    }

    public var problem: DataFile.Problem? { file.problem }

    /// Called on the main thread when the data could not be read or written.
    public func onProblem(_ handler: @escaping (DataFile.Problem) -> Void) { file.onProblem(handler) }

    /// Writes what is still waiting. Call it when the app leaves the screen.
    public func flush() { file.flush() }

    private func load() {
        guard let payload = file.load({ try JSONDecoder().decode(GasTrackerDatabasePayload.self, from: $0) }) else { return }
        var loaded = Snapshot()
        var knownVehicles = Set<Int64>()
        loaded.vehicles = payload.vehicles.filter { knownVehicles.insert($0.id).inserted }
        var knownFillUps = Set<Int64>()
        loaded.fillUps = payload.fillUps.filter { knownFillUps.insert($0.id).inserted }
        if let prefs = payload.prefs {
            loaded.prefs = prefs
        } else {
            // A file from the first version for the iPhone
            if let units = payload.unitSettings { loaded.prefs.units = units }
            if let symbol = payload.currencySymbol { loaded.prefs.currency = CurrencySetting.fromSymbol(symbol) }
        }
        let last = payload.selectedVehicleId ?? loaded.prefs.lastVehicleId
        loaded.selectedVehicleId = knownVehicles.contains(last) ? last : loaded.vehicles.first?.id
        data = loaded
    }

    /// Changes the data and saves it.
    private func change<T>(_ body: (inout Snapshot) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        let before = data
        let result = body(&data)
        if data != before {
            changes += 1
            let new = data
            file.save {
                let payload = GasTrackerDatabasePayload(
                    vehicles: new.vehicles,
                    fillUps: new.fillUps,
                    prefs: new.prefs,
                    selectedVehicleId: new.selectedVehicleId
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                return try encoder.encode(payload)
            }
        }
        return result
    }

    private static func nextId(_ ids: [Int64]) -> Int64 { max(0, ids.max() ?? 0) + 1 }

    // MARK: - Vehicle Management

    public func selectVehicle(id: Int64?) {
        change { data in
            data.selectedVehicleId = id
            if let id { data.prefs.lastVehicleId = id }
        }
    }

    @discardableResult
    public func addVehicle(_ vehicle: Vehicle) -> Int64 {
        change { data in
            var new = vehicle
            new.id = Self.nextId(data.vehicles.map(\.id))
            data.vehicles.append(new)
            if data.selectedVehicleId == nil {
                data.selectedVehicleId = new.id
                data.prefs.lastVehicleId = new.id
            }
            return new.id
        }
    }

    public func updateVehicle(_ vehicle: Vehicle) {
        change { data in
            guard let index = data.vehicles.firstIndex(where: { $0.id == vehicle.id }) else { return }
            data.vehicles[index] = vehicle
        }
    }

    public func deleteVehicle(id: Int64) {
        change { data in
            data.vehicles.removeAll { $0.id == id }
            data.fillUps.removeAll { $0.vehicleId == id }
            if data.selectedVehicleId == id { data.selectedVehicleId = data.vehicles.first?.id }
            if data.prefs.lastVehicleId == id { data.prefs.lastVehicleId = data.vehicles.first?.id ?? 0 }
        }
    }

    // MARK: - Fill-Up Management

    @discardableResult
    public func addFillUp(_ fillUp: FillUp) -> Int64 {
        change { data in
            var new = fillUp
            new.id = Self.nextId(data.fillUps.map(\.id))
            data.fillUps.append(new)
            return new.id
        }
    }

    /// Re-inserts a previously deleted fill-up (for Undo delete).
    @discardableResult
    public func restoreFillUp(_ fillUp: FillUp) -> Int64 {
        change { data in
            var old = fillUp
            if old.id <= 0 || data.fillUps.contains(where: { $0.id == old.id }) {
                old.id = Self.nextId(data.fillUps.map(\.id))
            }
            data.fillUps.append(old)
            return old.id
        }
    }

    public func updateFillUp(_ fillUp: FillUp) {
        change { data in
            guard let index = data.fillUps.firstIndex(where: { $0.id == fillUp.id }) else { return }
            data.fillUps[index] = fillUp
        }
    }

    public func deleteFillUp(id: Int64) {
        change { $0.fillUps.removeAll { $0.id == id } }
    }

    public func deleteAllFillUps(for vehicleId: Int64? = nil) {
        change { data in
            if let vehicleId {
                data.fillUps.removeAll { $0.vehicleId == vehicleId }
            } else {
                data.fillUps.removeAll()
            }
        }
    }

    /// Replaces every vehicle and fill-up (used by Backup Restore in Replace mode).
    public func replaceAll(vehicles: [Vehicle], fillUps: [FillUp]) {
        change { data in
            data.vehicles = vehicles
            data.fillUps = fillUps.enumerated().map { index, fillUp in
                var copy = fillUp
                copy.id = Int64(index + 1)
                return copy
            }
            data.selectedVehicleId = vehicles.first?.id
            data.prefs.lastVehicleId = vehicles.first?.id ?? 0
        }
    }

    /// Merges vehicles and fill-ups from a backup without duplicating matching entries. A vehicle is the same one when it
    /// has the same name and runs on the same: an electric car never takes over the fill-ups of a gas car.
    /// Returns `(addedVehicles, addedFillUps, skippedFillUps)`.
    @discardableResult
    public func mergeAll(vehicles incomingVehicles: [Vehicle], fillUps incomingFillUps: [FillUp]) -> (addedVehicles: Int, addedFillUps: Int, skippedFillUps: Int) {
        change { data in
            var result = (addedVehicles: 0, addedFillUps: 0, skippedFillUps: 0)
            var idMap: [Int64: Int64] = [:]
            // Only what was here before: two vehicles of the same name in the backup stay two.
            var free = data.vehicles
            var nextVehicle = Self.nextId(data.vehicles.map(\.id))
            for incoming in incomingVehicles {
                let match = free.firstIndex {
                    $0.name.caseInsensitiveCompare(incoming.name) == .orderedSame && $0.powertrain == incoming.powertrain
                }
                if let match {
                    idMap[incoming.id] = free[match].id
                    free.remove(at: match)
                    continue
                }
                var new = incoming
                new.id = nextVehicle
                nextVehicle += 1
                data.vehicles.append(new)
                idMap[incoming.id] = new.id
                result.addedVehicles += 1
            }

            var known = KnownFillUps(data.fillUps)
            var nextFillUp = Self.nextId(data.fillUps.map(\.id))
            for incoming in incomingFillUps {
                guard let vehicleId = idMap[incoming.vehicleId] else {
                    result.skippedFillUps += 1
                    continue
                }
                var new = incoming
                new.vehicleId = vehicleId
                guard !known.contains(new, comparePrice: true) else {
                    result.skippedFillUps += 1
                    continue
                }
                new.id = nextFillUp
                nextFillUp += 1
                data.fillUps.append(new)
                known.insert(new)
                result.addedFillUps += 1
            }
            if data.selectedVehicleId == nil { data.selectedVehicleId = data.vehicles.first?.id }
            return result
        }
    }

    /// Finds fill-ups that are there already, without comparing each new one with all the others.
    private struct KnownFillUps {
        private struct Day: Hashable {
            let vehicleId: Int64
            let date: String
        }

        private var byDay: [Day: [FillUp]] = [:]

        init(_ fillUps: [FillUp]) {
            byDay = Dictionary(grouping: fillUps) { Day(vehicleId: $0.vehicleId, date: $0.date) }
        }

        func contains(_ fillUp: FillUp, comparePrice: Bool) -> Bool {
            (byDay[Day(vehicleId: fillUp.vehicleId, date: fillUp.date)] ?? []).contains {
                abs($0.gallons - fillUp.gallons) < 0.001 &&
                    abs($0.tripMiles - fillUp.tripMiles) < 0.001 &&
                    (!comparePrice || abs($0.pricePerGallon - fillUp.pricePerGallon) < 0.001)
            }
        }

        mutating func insert(_ fillUp: FillUp) {
            byDay[Day(vehicleId: fillUp.vehicleId, date: fillUp.date), default: []].append(fillUp)
        }
    }

    // MARK: - Settings Management

    public func updatePrefs(_ transform: (inout AppPrefs) -> Void) {
        change { transform(&$0.prefs) }
    }

    public func applyBackupPrefs(_ backupPrefs: AppPrefs) {
        change { data in
            let lastVehicle = data.prefs.lastVehicleId
            data.prefs = backupPrefs
            data.prefs.lastVehicleId = lastVehicle
        }
    }

    public func updateUnitSettings(_ settings: UnitSettings) { updatePrefs { $0.units = settings } }

    public func updateCurrency(_ currency: CurrencySetting) { updatePrefs { $0.currency = currency } }

    public func updateCurrencySymbol(_ symbol: String) { updateCurrency(CurrencySetting.fromSymbol(symbol)) }

    // MARK: - CSV Import & Export

    public func exportCsv() -> String {
        let now = snapshot()
        return CsvFormat.export(fillUps: now.fillUps, vehicles: now.vehicles)
    }

    /// Adds the fill-ups of a CSV file, and the vehicles that they need. Skipped are rows that can't be read, that are
    /// here already, or that put gas into an electric vehicle.
    public func importCsv(_ csvText: String) -> (imported: Int, skipped: Int) {
        let file = CsvFormat.read(csvText)
        guard !file.rows.isEmpty else { return (0, file.invalid) }

        // The usual amount tells a scooter from a car.
        let amounts = Dictionary(grouping: file.rows) { $0.vehicle.lowercased() }
            .mapValues { rows in rows.reduce(0) { $0 + $1.gallons } / Double(rows.count) }

        return change { data in
            var imported = 0
            var skipped = file.invalid
            var byName = Dictionary(grouping: data.vehicles) { $0.name.lowercased() }
            var known = KnownFillUps(data.fillUps)
            var nextVehicle = Self.nextId(data.vehicles.map(\.id))
            var nextFillUp = Self.nextId(data.fillUps.map(\.id))

            for row in file.rows {
                let key = row.vehicle.lowercased()
                let vehicle: Vehicle
                let sameName = byName[key] ?? []
                if let one = sameName.first(where: { $0.isElectric == row.electric }) {
                    vehicle = one
                } else if !sameName.isEmpty {
                    skipped += 1
                    continue
                } else {
                    vehicle = Vehicle(
                        id: nextVehicle,
                        name: row.vehicle,
                        type: row.electric ? .car : VehicleType.inferFromAverageGallons(amounts[key] ?? row.gallons),
                        color: VehicleColors.forIndex(data.vehicles.count),
                        powertrain: row.electric ? .electric : .gas
                    )
                    nextVehicle += 1
                    data.vehicles.append(vehicle)
                    byName[key] = [vehicle]
                }
                let new = FillUp(
                    id: nextFillUp,
                    vehicleId: vehicle.id,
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
                guard !known.contains(new, comparePrice: false) else {
                    skipped += 1
                    continue
                }
                nextFillUp += 1
                data.fillUps.append(new)
                known.insert(new)
                imported += 1
            }
            if data.selectedVehicleId == nil { data.selectedVehicleId = data.vehicles.first?.id }
            return (imported, skipped)
        }
    }
}
