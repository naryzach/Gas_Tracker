import Foundation
import CryptoKit

/// Everything a backup holds: vehicles, fill-ups, and display settings (never passwords or server details).
public struct BackupData: Equatable, Sendable {
    public let createdAt: String
    public let appVersion: String
    public let vehicles: [Vehicle]
    public let fillUps: [FillUp]
    public let prefs: AppPrefs?

    public init(
        createdAt: String,
        appVersion: String,
        vehicles: [Vehicle],
        fillUps: [FillUp],
        prefs: AppPrefs? = nil
    ) {
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.vehicles = vehicles
        self.fillUps = fillUps
        self.prefs = prefs
    }
}

public enum BackupFormatError: Error, LocalizedError, Equatable {
    case invalid(String)

    public var errorDescription: String? {
        switch self {
        case .invalid(let msg): return msg
        }
    }
}

/// Backup file format v2 — 100% JSON compatible with Android Gas Tracker v2.0.2.
public enum BackupFormat {
    public static let format = "gas-tracker-backup"
    public static let version = 2

    private static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return f
    }()

    private static let nameRegex = try! NSRegularExpression(pattern: #"^gas-tracker-backup-(\d{4}-\d{2}-\d{2}-\d{4}).*\.json$"#)

    public static func fileName(date: Date = Date(), timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return "gas-tracker-backup-\(f.string(from: date)).json"
    }

    public static func isBackupName(_ name: String) -> Bool {
        let range = NSRange(name.startIndex..<name.endIndex, in: name)
        return nameRegex.firstMatch(in: name, range: range) != nil
    }

    public static func timeOf(_ name: String, timeZone: TimeZone = .current) -> Date? {
        let range = NSRange(name.startIndex..<name.endIndex, in: name)
        guard let match = nameRegex.firstMatch(in: name, range: range),
              match.numberOfRanges > 1,
              let stampRange = Range(match.range(at: 1), in: name)
        else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return f.date(from: String(name[stampRange]))
    }

    /// Oldest backup filenames beyond the newest `keep`. Non-backup files are never returned.
    public static func namesToPrune(_ names: [String], keep: Int) -> [String] {
        let keepCount = max(1, keep)
        let sorted = names.filter(isBackupName).sorted(by: >)
        if sorted.count <= keepCount { return [] }
        return Array(sorted.dropFirst(keepCount))
    }

    // MARK: - Encoding

    public static func encode(_ data: BackupData, includeStamp: Bool = true) throws -> String {
        var root: [String: Any] = [
            "format": format,
            "version": version
        ]
        if includeStamp {
            root["createdAt"] = data.createdAt
            root["appVersion"] = data.appVersion
        }

        let vehiclesArray: [[String: Any]] = data.vehicles.map { v in
            var obj: [String: Any] = [
                "id": v.id,
                "name": v.name,
                "type": v.type.rawValue,
                "color": v.color,
                "powertrain": v.powertrain.rawValue
            ]
            if let make = v.make { obj["make"] = make }
            if let model = v.model { obj["model"] = model }
            if let year = v.year { obj["year"] = year }
            if let tank = v.tankGallons { obj["tankGallons"] = tank }
            if let fuelType = v.fuelType { obj["fuelType"] = fuelType }
            if let odo = v.startOdometerMiles { obj["startOdometerMiles"] = odo }
            return obj
        }
        root["vehicles"] = vehiclesArray

        let fillUpsArray: [[String: Any]] = data.fillUps.map { f in
            var obj: [String: Any] = [
                "vehicleId": f.vehicleId,
                "date": f.date,
                "gallons": f.gallons,
                "pricePerGallon": f.pricePerGallon,
                "tripMiles": f.tripMiles,
                "fullTank": f.fullTank,
                "skippedPrevious": f.skippedPrevious
            ]
            if let odo = f.odometerMiles { obj["odometerMiles"] = odo }
            if let station = f.station { obj["station"] = station }
            if let grade = f.grade { obj["grade"] = grade }
            if let rating = f.rating { obj["rating"] = rating }
            if let notes = f.notes { obj["notes"] = notes }
            return obj
        }
        root["fillUps"] = fillUpsArray

        if let p = data.prefs {
            var choicesObj: [String: [String]] = [:]
            for (k, v) in p.choices.customLists() {
                choicesObj[k] = v
            }
            let settingsObj: [String: Any] = [
                "themeMode": p.themeMode.rawValue,
                "palette": p.palette.rawValue,
                "wallpaperColors": p.wallpaperColors,
                "distance": p.units.distance.backupName,
                "volume": p.units.volume.backupName,
                "efficiency": p.units.efficiency.backupName,
                "electricEfficiency": p.units.electricEfficiency.backupName,
                "currency": p.currency.code,
                "openDetailsByDefault": p.openDetailsByDefault,
                "odometerByDefault": p.odometerByDefault,
                "choices": choicesObj
            ]
            root["settings"] = settingsObj
        }

        let jsonData = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        guard let str = String(data: jsonData, encoding: .utf8) else {
            throw BackupFormatError.invalid("Failed to encode backup as UTF-8.")
        }
        return str
    }

    /// SHA-256 of the content alone (no timestamp), deterministic so unchanged data isn't re-uploaded.
    public static func contentHash(_ data: BackupData) -> String {
        guard let json = try? encode(data, includeStamp: false),
              let bytes = json.data(using: .utf8)
        else { return "" }
        let digest = SHA256.hash(data: bytes)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Decoding

    public static func decode(_ text: String) throws -> BackupData {
        guard let rawData = text.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: rawData),
              let root = parsed as? [String: Any]
        else {
            throw BackupFormatError.invalid("This isn't a Gas Tracker backup file.")
        }

        guard (root["format"] as? String) == format else {
            throw BackupFormatError.invalid("This isn't a Gas Tracker backup file.")
        }

        let ver = (root["version"] as? NSNumber)?.intValue ?? 0
        if ver > version {
            throw BackupFormatError.invalid("This backup was made by a newer version of Gas Tracker. Update the app and try again.")
        }
        if ver < 1 {
            throw BackupFormatError.invalid("This backup file is damaged.")
        }

        func str(_ dict: [String: Any], _ key: String) -> String? {
            guard let val = dict[key], !(val is NSNull) else { return nil }
            return val as? String
        }

        func dbl(_ dict: [String: Any], _ key: String) -> Double? {
            guard let val = dict[key], !(val is NSNull) else { return nil }
            return (val as? NSNumber)?.doubleValue
        }

        func int64(_ dict: [String: Any], _ key: String) -> Int64? {
            guard let val = dict[key], !(val is NSNull) else { return nil }
            return (val as? NSNumber)?.int64Value
        }

        func bool(_ dict: [String: Any], _ key: String, default def: Bool) -> Bool {
            guard let val = dict[key], !(val is NSNull) else { return def }
            if let b = val as? Bool { return b }
            if let n = val as? NSNumber { return n.boolValue }
            return def
        }

        let vehicleArray = (root["vehicles"] as? [[String: Any]]) ?? []
        var vehicles: [Vehicle] = []
        var seenIds = Set<Int64>()

        for o in vehicleArray {
            guard let id = int64(o, "id"),
                  let rawName = str(o, "name"),
                  let color = int64(o, "color")
            else {
                throw BackupFormatError.invalid("This backup file is damaged or incomplete.")
            }
            let cleaned = InputRules.cleanVehicleName(rawName)
            guard !cleaned.isEmpty else {
                throw BackupFormatError.invalid("A vehicle in this backup has no name.")
            }
            guard !seenIds.contains(id) else {
                throw BackupFormatError.invalid("This backup lists the same vehicle twice.")
            }
            seenIds.insert(id)

            let year = (o["year"] as? NSNumber)?.intValue
            vehicles.append(Vehicle(
                id: id,
                name: cleaned,
                type: VehicleType.fromKey(str(o, "type")),
                color: color,
                make: str(o, "make"),
                model: str(o, "model"),
                year: year,
                tankGallons: dbl(o, "tankGallons"),
                fuelType: str(o, "fuelType"),
                startOdometerMiles: dbl(o, "startOdometerMiles"),
                powertrain: Powertrain.fromKey(str(o, "powertrain"))
            ))
        }

        let fillArray = (root["fillUps"] as? [[String: Any]]) ?? []
        var fillUps: [FillUp] = []
        for (i, o) in fillArray.enumerated() {
            guard let vehicleId = int64(o, "vehicleId") else {
                throw BackupFormatError.invalid("This backup file is damaged or incomplete.")
            }
            guard seenIds.contains(vehicleId) else {
                throw BackupFormatError.invalid("Fill-up \(i + 1) belongs to a vehicle that isn't in the backup.")
            }
            guard let rawDate = str(o, "date"), let date = InputRules.normalizeDate(rawDate) else {
                throw BackupFormatError.invalid("Fill-up \(i + 1) has an invalid date.")
            }
            guard let gallons = dbl(o, "gallons"),
                  let price = dbl(o, "pricePerGallon"),
                  let trip = dbl(o, "tripMiles")
            else {
                throw BackupFormatError.invalid("This backup file is damaged or incomplete.")
            }
            guard gallons > 0 && price >= 0 && trip >= 0 else {
                throw BackupFormatError.invalid("Fill-up \(i + 1) has an invalid amount.")
            }

            fillUps.append(FillUp(
                id: Int64(i + 1),
                vehicleId: vehicleId,
                date: date,
                gallons: gallons,
                pricePerGallon: price,
                tripMiles: trip,
                odometerMiles: dbl(o, "odometerMiles"),
                fullTank: bool(o, "fullTank", default: true),
                skippedPrevious: bool(o, "skippedPrevious", default: false),
                station: str(o, "station"),
                grade: str(o, "grade"),
                notes: str(o, "notes"),
                rating: str(o, "rating")
            ))
        }

        var prefs: AppPrefs? = nil
        if let s = root["settings"] as? [String: Any] {
            let eff = EfficiencyUnit.fromBackupName(str(s, "efficiency"))
            let units = UnitSettings(
                distance: DistanceUnit.fromBackupName(str(s, "distance")),
                volume: VolumeUnit.fromBackupName(str(s, "volume")),
                efficiency: eff,
                electricEfficiency: ElectricEfficiencyUnit.fromBackupName(str(s, "electricEfficiency"), fallbackEfficiency: eff)
            )
            var rawChoices: [String: [String]] = [:]
            if let cObj = s["choices"] as? [String: Any] {
                for (k, v) in cObj {
                    if let arr = v as? [String] {
                        rawChoices[k] = arr
                    }
                }
            }
            prefs = AppPrefs(
                themeMode: ThemeMode.fromBackupName(str(s, "themeMode")),
                palette: PaletteId.fromBackupName(str(s, "palette")),
                wallpaperColors: bool(s, "wallpaperColors", default: false),
                units: units,
                currency: CurrencySetting(code: str(s, "currency") ?? "USD"),
                openDetailsByDefault: bool(s, "openDetailsByDefault", default: false),
                odometerByDefault: bool(s, "odometerByDefault", default: false),
                choices: ChoiceLists.fromSaved(rawChoices)
            )
        }

        return BackupData(
            createdAt: str(root, "createdAt") ?? "",
            appVersion: str(root, "appVersion") ?? "",
            vehicles: vehicles,
            fillUps: fillUps,
            prefs: prefs
        )
    }
}
