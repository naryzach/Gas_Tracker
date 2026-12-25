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

    public static func quote(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    public static func plain(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", value)
        } else {
            let str = String(format: "%.4f", value)
            return str.replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
                      .replacingOccurrences(of: "\\.$", with: "", options: .regularExpression)
        }
    }

    public static func export(fillUps: [FillUp], vehicles: [Vehicle]) -> String {
        let vehicleMap = Dictionary(uniqueKeysWithValues: vehicles.map { ($0.id, $0) })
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

    public static func splitLine(_ line: String) -> [String] {
        var fields: [String] = []
        var cur = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0

        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                    cur.append("\"")
                    i += 1
                } else {
                    inQuotes.toggle()
                }
            } else if c == "," && !inQuotes {
                fields.append(cur)
                cur = ""
            } else {
                cur.append(c)
            }
            i += 1
        }
        fields.append(cur)
        return fields
    }

    public static func parse(_ text: String) -> [CsvRow] {
        let rawLines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !rawLines.isEmpty else { return [] }

        let firstLine = splitLine(rawLines[0]).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let isExportHeader = firstLine.count >= 5 && firstLine[0] == "date" && firstLine[1] == "vehicle"
        let isLegacyHeader = firstLine.count >= 5 && firstLine[0] == "vehicle" && firstLine[1] == "gallons"

        var rows: [CsvRow] = []
        let startIndex = (isExportHeader || isLegacyHeader) ? 1 : 0

        for idx in startIndex..<rawLines.count {
            let f = splitLine(rawLines[idx])
            if isExportHeader || f.count >= 11 {
                // Header format
                guard f.count >= 5 else { continue }
                let date = f[0]
                let vehicle = f[1]
                let rawGallons = Double(f[2]) ?? 0.0
                let miles = Double(f[3]) ?? 0.0
                let rawPrice = Double(f[4]) ?? 0.0
                let odometer = f.count > 5 ? Double(f[5]) : nil
                let fullTank = f.count > 6 ? (f[6] == "1" || f[6].lowercased() == "true") : true
                let missed = f.count > 7 ? (f[7] == "1" || f[7].lowercased() == "true") : false
                let station = (f.count > 8 && !f[8].isEmpty) ? f[8] : nil
                let grade = (f.count > 9 && !f[9].isEmpty) ? f[9] : nil
                let notes = (f.count > 10 && !f[10].isEmpty) ? f[10] : nil

                let rawKwh = f.count > 11 ? Double(f[11]) : nil
                let rawPriceKwh = f.count > 12 ? Double(f[12]) : nil
                let octane = f.count > 13 ? f[13] : nil
                let chargeSpeed = f.count > 14 ? f[14] : nil

                let isElectric = (rawKwh != nil && rawKwh! > 0) || (chargeSpeed != nil && !chargeSpeed!.isEmpty)
                let gallons = isElectric ? (rawKwh ?? rawGallons) : rawGallons
                let price = isElectric ? (rawPriceKwh ?? rawPrice) : rawPrice
                let rating = isElectric ? chargeSpeed : octane

                rows.append(CsvRow(
                    vehicle: vehicle,
                    date: date,
                    gallons: gallons,
                    miles: miles,
                    price: price,
                    odometer: odometer,
                    fullTank: fullTank,
                    missedPrevious: missed,
                    station: station,
                    grade: grade,
                    notes: notes,
                    electric: isElectric,
                    rating: rating
                ))
            } else if isLegacyHeader || f.count >= 5 {
                // Legacy: vehicle,gallons,miles,price,date
                let vehicle = f[0]
                let gallons = Double(f[1]) ?? 0.0
                let miles = Double(f[2]) ?? 0.0
                let price = Double(f[3]) ?? 0.0
                let date = f[4]

                rows.append(CsvRow(
                    vehicle: vehicle,
                    date: date,
                    gallons: gallons,
                    miles: miles,
                    price: price
                ))
            }
        }

        return rows
    }
}
