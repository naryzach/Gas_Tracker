import Foundation

public struct HistoryFilter: Equatable, Sendable {
    public var vehicleId: Int64?
    public var station: String?
    public var grade: String?
    public var fromDate: String?
    public var toDate: String?
    public var outliersOnly: Bool
    public var powertrain: Powertrain?

    public init(
        vehicleId: Int64? = nil,
        station: String? = nil,
        grade: String? = nil,
        fromDate: String? = nil,
        toDate: String? = nil,
        outliersOnly: Bool = false,
        powertrain: Powertrain? = nil
    ) {
        self.vehicleId = vehicleId
        self.station = station
        self.grade = grade
        self.fromDate = fromDate
        self.toDate = toDate
        self.outliersOnly = outliersOnly
        self.powertrain = powertrain
    }

    public var hasActiveFilters: Bool {
        station != nil || grade != nil || fromDate != nil || toDate != nil || outliersOnly || powertrain != nil
    }
}

/// Multi-word full-text search & structured filter for History entries (ported from Android `HistorySearch`).
public enum HistorySearch {
    public static func haystack(
        fillUp: FillUp,
        vehicle: Vehicle?,
        formatter: GasFormatter,
        locale: Locale = .current
    ) -> String {
        let power = vehicle?.powertrain ?? .gas
        var parts: [String] = []
        if let v = vehicle {
            parts.append(v.name)
            parts.append(v.typeLabel)
        }
        if let station = fillUp.station { parts.append(station) }
        if let grade = fillUp.grade { parts.append(grade) }
        if let rating = fillUp.rating {
            parts.append(rating)
            parts.append(power.ratingLabel)
        }
        if let notes = fillUp.notes { parts.append(notes) }
        parts.append(fillUp.date)

        if let date = AnalyticsEngine.parseDate(fillUp.date) {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(secondsFromGMT: 0)!
            let comps = cal.dateComponents([.year, .month, .day, .weekday], from: date)
            let df = DateFormatter()
            df.locale = locale
            if let m = comps.month, (1...12).contains(m) {
                parts.append(df.standaloneMonthSymbols?[m - 1] ?? df.monthSymbols[m - 1])
                parts.append(df.shortStandaloneMonthSymbols?[m - 1] ?? df.shortMonthSymbols[m - 1])
            }
            if let d = comps.day { parts.append("\(d)") }
            if let y = comps.year { parts.append("\(y)") }
            if let wd = comps.weekday, (1...7).contains(wd) {
                parts.append(df.standaloneWeekdaySymbols?[wd - 1] ?? df.weekdaySymbols[wd - 1])
            }
        }

        parts.append(formatter.money(fillUp.cost))
        parts.append(String(format: "%.2f", fillUp.cost))
        parts.append(formatter.unitPrice(fillUp.pricePerGallon, powertrain: power))
        parts.append(GasFormatter.inputString(fillUp.pricePerGallon, decimals: 3))
        parts.append(formatter.amountWithUnit(fillUp.gallons, powertrain: power))
        if let odo = fillUp.odometerMiles {
            parts.append(formatter.distance(odo, decimals: 0))
        }
        if !fillUp.fullTank { parts.append("partial") }
        if fillUp.skippedPrevious { parts.append("missed") }
        parts.append(power == .electric ? "electric" : "gas")

        return parts.joined(separator: " ").lowercased(with: locale)
    }

    public static func words(_ query: String, locale: Locale = .current) -> [String] {
        query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(with: locale)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
    }

    public static func matches(
        fillUp: FillUp,
        vehicle: Vehicle?,
        query: String,
        formatter: GasFormatter,
        locale: Locale = .current
    ) -> Bool {
        let terms = words(query, locale: locale)
        guard !terms.isEmpty else { return true }
        let text = haystack(fillUp: fillUp, vehicle: vehicle, formatter: formatter, locale: locale)
        return terms.allSatisfy { text.contains($0) }
    }

    public static func matchesFilter(
        fillUp: FillUp,
        vehicle: Vehicle?,
        filter: HistoryFilter,
        outlierIds: Set<Int64>
    ) -> Bool {
        if let vId = filter.vehicleId, fillUp.vehicleId != vId {
            return false
        }
        if let station = filter.station, !station.isEmpty {
            guard let fStation = fillUp.station, fStation.caseInsensitiveCompare(station) == .orderedSame else {
                return false
            }
        }
        if let grade = filter.grade, !grade.isEmpty {
            guard let fGrade = fillUp.grade, fGrade.caseInsensitiveCompare(grade) == .orderedSame else {
                return false
            }
        }
        if let from = filter.fromDate, !from.isEmpty, fillUp.date < from {
            return false
        }
        if let to = filter.toDate, !to.isEmpty, fillUp.date > to {
            return false
        }
        if filter.outliersOnly && !outlierIds.contains(fillUp.id) {
            return false
        }
        if let power = filter.powertrain {
            let actual = vehicle?.powertrain ?? .gas
            if actual != power { return false }
        }
        return true
    }
}
