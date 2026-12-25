import Foundation

/// A calendar year-month (e.g., 2026-03), value-typed and Comparable.
public struct YearMonth: Hashable, Comparable, Codable, Sendable, Identifiable {
    public let year: Int
    public let month: Int // 1...12

    public var id: String { formatted }

    public init(year: Int, month: Int) {
        let total = year * 12 + (month - 1)
        let normYear = Int(floor(Double(total) / 12.0))
        let normMonth = ((total % 12) + 12) % 12 + 1
        self.year = normYear
        self.month = normMonth
    }

    public static func now(calendar: Calendar = Calendar(identifier: .gregorian)) -> YearMonth {
        let comps = calendar.dateComponents([.year, .month], from: Date())
        return YearMonth(year: comps.year ?? 2026, month: comps.month ?? 1)
    }

    public static func from(dateString: String) -> YearMonth? {
        guard let normalized = InputRules.normalizeDate(dateString) else { return nil }
        let parts = normalized.split(separator: "-")
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return YearMonth(year: y, month: m)
    }

    public static func parse(_ ym: String) -> YearMonth? {
        let parts = ym.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m) else {
            return nil
        }
        return YearMonth(year: y, month: m)
    }

    public var formatted: String {
        String(format: "%04d-%02d", year, month)
    }

    public var firstDateString: String {
        String(format: "%04d-%02d-01", year, month)
    }

    public var lastDateString: String {
        let lastDay = InputRules.daysInMonth(year: year, month: month)
        return String(format: "%04d-%02d-%02d", year, month, lastDay)
    }

    public func minusMonths(_ count: Int) -> YearMonth {
        YearMonth(year: year, month: month - count)
    }

    public func monthsUntil(_ other: YearMonth) -> Int {
        (other.year - year) * 12 + (other.month - month)
    }

    public func monthName(style: MonthNameStyle, locale: Locale = .current) -> String {
        let fmt = DateFormatter()
        fmt.locale = locale
        let idx = max(0, min(11, month - 1))
        switch style {
        case .full:
            return fmt.standaloneMonthSymbols?[idx] ?? fmt.monthSymbols[idx]
        case .short:
            return fmt.shortStandaloneMonthSymbols?[idx] ?? fmt.shortMonthSymbols[idx]
        case .narrow:
            return fmt.veryShortStandaloneMonthSymbols?[idx] ?? fmt.veryShortMonthSymbols[idx]
        }
    }

    public static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        return lhs.month < rhs.month
    }
}

public enum MonthNameStyle: Sendable {
    case full, short, narrow
}

/// How far back the Insights screen looks.
public enum InsightRange: String, CaseIterable, Identifiable, Codable, Sendable {
    case months3 = "3M"
    case months6 = "6M"
    case months12 = "12M"
    case all = "All"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .months3: return "3 months"
        case .months6: return "6 months"
        case .months12: return "12 months"
        case .all: return "All time"
        }
    }

    public var months: Int? {
        switch self {
        case .months3: return 3
        case .months6: return 6
        case .months12: return 12
        case .all: return nil
        }
    }
}

public struct MonthlySpend: Identifiable, Sendable {
    public var id: String { month }
    public let month: String
    public let totalSpend: Double
    public let totalGallons: Double
    public let totalMiles: Double
    public let count: Int

    public init(month: String, totalSpend: Double, totalGallons: Double, totalMiles: Double, count: Int) {
        self.month = month
        self.totalSpend = totalSpend
        self.totalGallons = totalGallons
        self.totalMiles = totalMiles
        self.count = count
    }
}

public struct EfficiencyPoint: Identifiable, Sendable {
    public var id: Int64 { fillUpId }
    public let fillUpId: Int64
    public let vehicleId: Int64
    public let date: String
    public let value: Double

    public init(fillUpId: Int64, vehicleId: Int64, date: String, value: Double) {
        self.fillUpId = fillUpId
        self.vehicleId = vehicleId
        self.date = date
        self.value = value
    }
}

public struct PricePoint: Identifiable, Sendable {
    public var id: Int64 { fillUpId }
    public let fillUpId: Int64
    public let date: String
    public let price: Double
    public let station: String?

    public init(fillUpId: Int64, date: String, price: Double, station: String?) {
        self.fillUpId = fillUpId
        self.date = date
        self.price = price
        self.station = station
    }
}

public struct VehicleComparison: Identifiable, Sendable {
    public var id: Int64 { vehicle.id }
    public let vehicle: Vehicle
    public let stats: Stats
    public let yearStats: Stats

    public init(vehicle: Vehicle, stats: Stats, yearStats: Stats? = nil) {
        self.vehicle = vehicle
        self.stats = stats
        self.yearStats = yearStats ?? stats
    }
}

public enum AnalyticsEngine {
    private static let gregorianUtc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    /// Parses `yyyy-MM-dd` into a UTC Date at midnight, or nil if invalid.
    public static func parseDate(_ date: String) -> Date? {
        guard let normalized = InputRules.normalizeDate(date) else { return nil }
        let parts = normalized.split(separator: "-")
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        var comps = DateComponents()
        comps.calendar = gregorianUtc
        comps.timeZone = TimeZone(secondsFromGMT: 0)
        comps.year = y
        comps.month = m
        comps.day = d
        return comps.date
    }

    public static func epochDay(_ dateString: String) -> Int? {
        guard let d = parseDate(dateString) else { return nil }
        return Int(floor(d.timeIntervalSince1970 / 86_400.0))
    }

    /// The `count` calendar months ending at `end`, oldest first.
    public static func lastMonths(count: Int, end: YearMonth = .now()) -> [YearMonth] {
        guard count > 0 else { return [] }
        return (0..<count).reversed().map { end.minusMonths($0) }
    }

    /// Months spanned by the data, oldest first, capped to the most recent `limit`.
    public static func monthsCovering(fillUps: [FillUp], end: YearMonth = .now(), limit: Int = 24) -> [YearMonth] {
        guard let first = fillUps.compactMap({ YearMonth.from(dateString: $0.date) }).min() else {
            return [end]
        }
        let rawSpan = first.monthsUntil(end) + 1
        let span = max(1, min(limit, rawSpan))
        return lastMonths(count: span, end: end)
    }

    public static func inRange(fillUps: [FillUp], months: [YearMonth]) -> [FillUp] {
        guard let first = months.first?.firstDateString, let last = months.last?.lastDateString else {
            return []
        }
        return fillUps.filter { f in
            guard let normalized = InputRules.normalizeDate(f.date) else { return false }
            return normalized >= first && normalized <= last
        }
    }

    /// Total spent per month for each vehicle: vehicleId -> array aligned with `months`.
    public static func monthlySpendByVehicle(fillUps: [FillUp], months: [YearMonth]) -> [Int64: [Double]] {
        var indexByMonth: [YearMonth: Int] = [:]
        for (i, ym) in months.enumerated() {
            indexByMonth[ym] = i
        }
        var out: [Int64: [Double]] = [:]
        for f in fillUps {
            guard let ym = YearMonth.from(dateString: f.date), let idx = indexByMonth[ym] else { continue }
            var arr = out[f.vehicleId] ?? Array(repeating: 0.0, count: months.count)
            arr[idx] += f.cost
            out[f.vehicleId] = arr
        }
        return out
    }

    /// Weighted average price per gallon (or per kWh) in each month; nil when nothing was bought.
    public static func monthlyAveragePrice(fillUps: [FillUp], months: [YearMonth]) -> [Double?] {
        months.map { ym in
            let ofMonth = fillUps.filter { YearMonth.from(dateString: $0.date) == ym }
            let gallons = ofMonth.reduce(0.0) { $0 + $1.gallons }
            guard gallons > 0 else { return nil }
            return ofMonth.reduce(0.0) { $0 + $1.cost } / gallons
        }
    }

    /// Percent change from `previous` to `current`; nil when previous <= 0.
    public static func percentChange(current: Double, previous: Double) -> Double? {
        guard previous > 0 else { return nil }
        return (current / previous - 1.0) * 100.0
    }

    public static func monthlySpending(for fillUps: [FillUp]) -> [MonthlySpend] {
        var months: [String: (spend: Double, gallons: Double, miles: Double, count: Int)] = [:]
        for f in fillUps {
            guard f.date.count >= 7 else { continue }
            let month = String(f.date.prefix(7))
            let prev = months[month] ?? (0.0, 0.0, 0.0, 0)
            months[month] = (prev.spend + f.cost, prev.gallons + f.gallons, prev.miles + f.tripMiles, prev.count + 1)
        }
        return months.keys.sorted().map { m in
            let data = months[m]!
            return MonthlySpend(month: m, totalSpend: data.spend, totalGallons: data.gallons, totalMiles: data.miles, count: data.count)
        }
    }

    public static func efficiencyTrend(for fillUps: [FillUp]) -> [EfficiencyPoint] {
        Efficiency.intervals(for: fillUps).map {
            EfficiencyPoint(fillUpId: $0.fillUpId, vehicleId: $0.vehicleId, date: $0.date, value: $0.mpg)
        }
    }

    public static func priceTrend(for fillUps: [FillUp]) -> [PricePoint] {
        fillUps.sorted { $0.date < $1.date }.map {
            PricePoint(fillUpId: $0.id, date: $0.date, price: $0.pricePerGallon, station: $0.station)
        }
    }

    public static func comparisons(vehicles: [Vehicle], fillUps: [FillUp], end: YearMonth = .now()) -> [VehicleComparison] {
        let yearMonths = lastMonths(count: 12, end: end)
        return vehicles.map { v in
            let vFillUps = fillUps.filter { $0.vehicleId == v.id }
            let stats = Stats.compute(for: vFillUps)
            let yearStats = Stats.compute(for: inRange(fillUps: vFillUps, months: yearMonths))
            return VehicleComparison(vehicle: v, stats: stats, yearStats: yearStats)
        }
    }
}

/// Why a fill-up looks out of place, and which other vehicle it likely belongs to.
public struct OutlierHint: Equatable, Sendable {
    public let fillUpId: Int64
    public let typicalGallons: Double
    public let typicalMpg: Double
    public let suggestedVehicleId: Int64?

    public init(fillUpId: Int64, typicalGallons: Double, typicalMpg: Double, suggestedVehicleId: Int64?) {
        self.fillUpId = fillUpId
        self.typicalGallons = typicalGallons
        self.typicalMpg = typicalMpg
        self.suggestedVehicleId = suggestedVehicleId
    }
}

/// Detects fill-ups that look anomalous for their vehicle (exact port of Android `Outliers`).
public enum Outliers {
    private static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        if s.count % 2 == 1 {
            return s[s.count / 2]
        } else {
            return (s[s.count / 2 - 1] + s[s.count / 2]) / 2.0
        }
    }

    /// Flags a fill-up that is much smaller than the vehicle's usual one (< 50% median) AND whose efficiency
    /// deviates by more than 30% from the vehicle's median efficiency, and suggests another vehicle if one fits.
    public static func check(
        _ fillUp: FillUp,
        all: [FillUp],
        minHistory: Int = 5,
        mpgById: [Int64: Double]? = nil
    ) -> OutlierHint? {
        let map = mpgById ?? Efficiency.mpgByFillUp(all)
        guard let mine = map[fillUp.id] else { return nil }
        let others = all.filter { $0.vehicleId == fillUp.vehicleId && $0.id != fillUp.id }
        guard others.count >= minHistory else { return nil }
        guard let typicalGallons = median(others.map(\.gallons)),
              let typicalMpg = median(others.compactMap { map[$0.id] })
        else {
            return nil
        }

        let smallFill = fillUp.gallons < typicalGallons * 0.5
        let oddEfficiency = typicalMpg > 0 && abs(mine / typicalMpg - 1.0) > 0.30
        guard smallFill && oddEfficiency else { return nil }

        // Find another vehicle whose fill-ups look like this one.
        let otherByVehicle = Dictionary(grouping: all.filter { $0.vehicleId != fillUp.vehicleId }, by: \.vehicleId)
        var bestSuggestion: (vid: Int64, delta: Double)? = nil
        for (vid, entries) in otherByVehicle {
            guard entries.count >= minHistory else { continue }
            guard let g = median(entries.map(\.gallons)),
                  let m = median(entries.compactMap { map[$0.id] }),
                  m > 0
            else { continue }
            let gallonsClose = fillUp.gallons >= g * 0.5 && fillUp.gallons <= g * 2.0
            let delta = abs(mine / m - 1.0)
            let mpgClose = delta <= 0.20
            if gallonsClose && mpgClose {
                if bestSuggestion == nil || delta < bestSuggestion!.delta {
                    bestSuggestion = (vid, delta)
                }
            }
        }

        return OutlierHint(
            fillUpId: fillUp.id,
            typicalGallons: typicalGallons,
            typicalMpg: typicalMpg,
            suggestedVehicleId: bestSuggestion?.vid
        )
    }

    /// Fill-ups that can be compared with `vehicleId`'s: those of vehicles with the same powertrain.
    public static func sameKind(all: [FillUp], vehicles: [Vehicle], vehicleId: Int64) -> [FillUp] {
        let electricIds = Set(vehicles.filter(\.isElectric).map(\.id))
        let isElectric = electricIds.contains(vehicleId)
        return all.filter { electricIds.contains($0.vehicleId) == isElectric }
    }

    /// Checks all fill-ups, keeping gas and electric vehicles separate.
    public static func checkAll(all: [FillUp], vehicles: [Vehicle], minHistory: Int = 5) -> [Int64: OutlierHint] {
        let electricIds = Set(vehicles.filter(\.isElectric).map(\.id))
        let electric = all.filter { electricIds.contains($0.vehicleId) }
        let gas = all.filter { !electricIds.contains($0.vehicleId) }
        var result = checkAll(all: gas, minHistory: minHistory)
        for (k, v) in checkAll(all: electric, minHistory: minHistory) {
            result[k] = v
        }
        return result
    }

    /// Hints for every fill-up that looks out of place, keyed by fill-up id.
    public static func checkAll(all: [FillUp], minHistory: Int = 5) -> [Int64: OutlierHint] {
        let map = Efficiency.mpgByFillUp(all)
        var out: [Int64: OutlierHint] = [:]
        for f in all {
            if let hint = check(f, all: all, minHistory: minHistory, mpgById: map) {
                out[f.id] = hint
            }
        }
        return out
    }
}
