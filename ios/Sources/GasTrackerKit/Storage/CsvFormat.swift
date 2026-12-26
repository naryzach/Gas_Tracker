import Foundation

public struct CsvRow: Equatable, Sendable {
    public let vehicle: String
    public let date: String
    public let gallons: Double
    public let miles: Double
    public let price: Double
    public let odometer: Double?
    public let fullTank: Bool
    public let missedPrevious: Bool
    public let station: String?
    public let grade: String?
    public let notes: String?
    public let electric: Bool
    public let rating: String?

    public init(
        vehicle: String,
        date: String,
        gallons: Double,
        miles: Double,
        price: Double,
        odometer: Double? = nil,
        fullTank: Bool = true,
        missedPrevious: Bool = false,
        station: String? = nil,
        grade: String? = nil,
        notes: String? = nil,
        electric: Bool = false,
        rating: String? = nil
    ) {
        self.vehicle = vehicle
        self.date = date
        self.gallons = gallons
        self.miles = miles
        self.price = price
        self.odometer = odometer
        self.fullTank = fullTank
        self.missedPrevious = missedPrevious
        self.station = station
        self.grade = grade
        self.notes = notes
        self.electric = electric
        self.rating = rating
    }
}

public enum CsvFormat {
    public static let exportHeader = [
        "date", "vehicle", "gallons", "miles", "price", "odometer", "full_tank",
        "missed_previous", "station", "grade", "notes", "kwh", "price_per_kwh", "octane", "charge_speed"
    ]

    /// Wraps a field in quotes when it needs them. A line break becomes a space, because the Android app reads line by line.
    public static func quote(_ field: String) -> String {
        let line = field.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard line.contains(where: { $0 == "," || $0 == ";" || $0 == "\"" }) else { return line }
        return "\"" + line.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// With a point and without trailing zeros. Six decimals, so that a price per liter comes back as it was typed.
    public static func plain(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        var text = String(format: "%.6f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    public static func export(fillUps: [FillUp], vehicles: [Vehicle]) -> String {
        let vehicleMap = Dictionary(vehicles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var lines: [String] = [exportHeader.joined(separator: ",")]

        let sorted = fillUps.sorted { (a, b) in
            if a.date != b.date { return a.date < b.date }
            return a.id < b.id
        }

        for f in sorted {
            let v = vehicleMap[f.vehicleId]
            let vName = v?.name ?? "Vehicle \(f.vehicleId)"
            let isElectric = v?.isElectric ?? false

            let cols: [String] = [
                f.date,
                quote(vName),
                isElectric ? "" : plain(f.gallons),
                plain(f.tripMiles),
                isElectric ? "" : plain(f.pricePerGallon),
                f.odometerMiles.map { plain($0) } ?? "",
                f.fullTank ? "1" : "0",
                f.skippedPrevious ? "1" : "0",
                quote(f.station ?? ""),
                quote(f.grade ?? ""),
                quote(f.notes ?? ""),
                isElectric ? plain(f.gallons) : "",
                isElectric ? plain(f.pricePerGallon) : "",
                isElectric ? "" : quote(f.rating ?? ""),
                isElectric ? quote(f.rating ?? "") : ""
            ]
            lines.append(cols.joined(separator: ","))
        }

        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Reading

    public static func splitLine(_ line: String) -> [String] { records(line).first ?? [""] }

    /// Splits a file into records and fields. A quoted field may hold separators, line breaks and doubled quotes.
    /// Spreadsheets in many countries separate with a semicolon, because the comma is in the numbers.
    static func records(_ text: String) -> [[String]] {
        let scalars = Array(text.unicodeScalars.drop { $0 == "\u{FEFF}" })
        let separator = Self.separator(of: scalars)
        var records: [[String]] = []
        var record: [String] = []
        var field = String.UnicodeScalarView()
        var inQuotes = false
        var quoteStart = 0
        var ignoresQuotes = false

        func endField() {
            record.append(String(field))
            field = String.UnicodeScalarView()
        }
        func endRecord() {
            endField()
            if record.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { records.append(record) }
            record = []
        }

        var i = 0
        while true {
            if i >= scalars.count {
                guard inQuotes else { break }
                // The quote never ended, so it was only a character. Read that part again, and take it as it is.
                field = String.UnicodeScalarView()
                inQuotes = false
                ignoresQuotes = true
                i = quoteStart
                continue
            }
            let c = scalars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < scalars.count, scalars[i + 1] == "\"" {
                        field.append(c)
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else if c == "\"", !ignoresQuotes, field.allSatisfy({ $0 == " " }) {
                field = String.UnicodeScalarView()
                inQuotes = true
                quoteStart = i
            } else if c == separator {
                endField()
            } else if c == "\n" || c == "\r" {
                if c == "\r", i + 1 < scalars.count, scalars[i + 1] == "\n" { i += 1 }
                endRecord()
            } else {
                field.append(c)
            }
            i += 1
        }
        endRecord()
        return records
    }

    private static func separator(of scalars: [Unicode.Scalar]) -> Unicode.Scalar {
        var counts: [Unicode.Scalar: Int] = [:]
        var inQuotes = false
        for c in scalars {
            if c == "\"" { inQuotes.toggle() }
            if inQuotes { continue }
            if c == "\n" || c == "\r" {
                if counts.isEmpty { continue }
                break
            }
            if c == "," || c == ";" || c == "\t" { counts[c, default: 0] += 1 }
        }
        if let semicolons = counts[";"], semicolons > (counts[","] ?? 0) { return ";" }
        if let tabs = counts["\t"], tabs > (counts[","] ?? 0) { return "\t" }
        return ","
    }

    private static let synonyms: [String: String] = [
        "vehicle": "vehicle", "name": "vehicle",
        "gallons": "gallons", "volume": "gallons",
        "miles": "miles", "trip_miles": "miles", "distance": "miles",
        "price": "price", "price_per_gallon": "price",
        "date": "date",
        "odometer": "odometer",
        "full_tank": "full_tank", "full": "full_tank", "fulltank": "full_tank",
        "missed_previous": "missed_previous",
        "station": "station",
        "grade": "grade", "fuel_grade": "grade",
        "notes": "notes", "note": "notes",
        "kwh": "kwh",
        "price_per_kwh": "price_per_kwh",
        "octane": "octane",
        "charge_speed": "charge_speed", "charging_speed": "charge_speed"
    ]
    private static let legacyOrder = ["vehicle", "gallons", "miles", "price", "date"]

    /// Reads a whole file. The columns are found by their names in the first line. Without names they are taken to be in
    /// the order of the export, or of the old five-column one.
    /// - Returns: the rows that can be used, and how many others there were.
    public static func read(_ text: String) -> (rows: [CsvRow], invalid: Int) {
        var records = Self.records(text)
        guard let first = records.first else { return ([], 0) }
        let names = first.map { field -> String in
            let key = field.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: " ", with: "_")
            return synonyms[key] ?? ""
        }
        let columns: [String]
        if names.contains("vehicle"), names.contains("gallons") || names.contains("kwh") {
            columns = names
            records.removeFirst()
        } else {
            columns = first.count >= 11 ? exportHeader : legacyOrder
        }
        var place: [String: Int] = [:]
        for (index, name) in columns.enumerated() where !name.isEmpty && place[name] == nil { place[name] = index }

        let rows = records.compactMap { row(from: $0, place: place) }
        return (rows, records.count - rows.count)
    }

    public static func parse(_ text: String) -> [CsvRow] { read(text).rows }

    private static func row(from fields: [String], place: [String: Int]) -> CsvRow? {
        func text(_ name: String) -> String? {
            guard let index = place[name], index < fields.count else { return nil }
            let value = fields[index].trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        func number(_ name: String) -> Double? { text(name).flatMap(InputRules.parseNumber) }
        func yes(_ name: String, otherwise: Bool) -> Bool {
            switch text(name)?.lowercased() {
            case "1", "true", "yes", "y": return true
            case "0", "false", "no", "n": return false
            default: return otherwise
            }
        }

        let gallons = number("gallons").flatMap { $0 > 0 ? $0 : nil }
        let kwh = number("kwh").flatMap { $0 > 0 ? $0 : nil }
        let electric = gallons == nil && kwh != nil
        guard let amount = gallons ?? kwh,
              let miles = number("miles"), miles >= 0,
              let price = (electric ? number("price_per_kwh") : nil) ?? number("price"), price >= 0,
              let date = text("date").flatMap(InputRules.normalizeDate)
        else { return nil }
        let name = InputRules.cleanVehicleName(text("vehicle") ?? "")
        return CsvRow(
            vehicle: name.isEmpty ? "Imported vehicle" : name,
            date: date,
            gallons: amount,
            miles: miles,
            price: price,
            odometer: number("odometer").flatMap { $0 > 0 ? $0 : nil },
            fullTank: yes("full_tank", otherwise: true),
            missedPrevious: yes("missed_previous", otherwise: false),
            station: text("station"),
            grade: text("grade"),
            notes: text("notes"),
            electric: electric,
            rating: text(electric ? "charge_speed" : "octane")
        )
    }
}
