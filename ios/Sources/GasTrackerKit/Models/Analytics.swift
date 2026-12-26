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
        InputRules.dateParts(dateString).map { YearMonth(year: $0.year, month: $0.month) }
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
        let names = DateNames.of(locale)
        let idx = max(0, min(11, month - 1))
        switch style {
        case .full: return names.months[idx]
        case .short: return names.shortMonths[idx]
        case .narrow: return names.narrowMonths[idx]
        }
    }

    public static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        return lhs.month < rhs.month
    }
}

/// The names of months and weekdays in one language. Reading them from a new `DateFormatter` each time is slow.
struct DateNames: Sendable {
    let months: [String]
    let shortMonths: [String]
    let narrowMonths: [String]
    /// Sunday is the first one.
    let weekdays: [String]

    private static let lock = NSLock()
    private static var known: [String: DateNames] = [:]

    static func of(_ locale: Locale) -> DateNames {
        lock.lock()
        defer { lock.unlock() }
        if let names = known[locale.identifier] { return names }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        let names = DateNames(
            months: formatter.standaloneMonthSymbols ?? formatter.monthSymbols,
            shortMonths: formatter.shortStandaloneMonthSymbols ?? formatter.shortMonthSymbols,
            narrowMonths: formatter.veryShortStandaloneMonthSymbols ?? formatter.veryShortMonthSymbols,
            weekdays: formatter.standaloneWeekdaySymbols ?? formatter.weekdaySymbols
        )
        known[locale.identifier] = names
        return names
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
    /// Parses `yyyy-MM-dd` into a UTC Date at midnight, or nil if invalid.
    public static func parseDate(_ date: String) -> Date? {
        epochDay(date).map { Date(timeIntervalSince1970: Double($0) * 86_400) }
    }

    /// Days since 1970-01-01. Plain arithmetic, because the charts and lists ask for thousands of them.
    public static func epochDay(_ dateString: String) -> Int? {
        guard let parts = InputRules.dateParts(dateString) else { return nil }
        // The year starts in March here, so that the leap day is its last one.
        let year = parts.month <= 2 ? parts.year - 1 : parts.year
        let era = (year >= 0 ? year : year - 399) / 400
        let yearOfEra = year - era * 400
        let dayOfYear = (153 * (parts.month + (parts.month > 2 ? -3 : 9)) + 2) / 5 + parts.day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// 0 is a Sunday.
    static func weekday(epochDay: Int) -> Int { ((epochDay + 4) % 7 + 7) % 7 }

    /// The `count` calendar months ending at `end`, oldest first.
    public static func lastMonths(count: Int, end: YearMonth = .now()) -> [YearMonth] {
        guard count > 0 else { return [] }
        return (0..<count).reversed().map { end.minusMonths($0) }
    }

    /// Months spanned by the data, oldest first, capped to the most recent `limit`.
    public static func monthsCovering(fillUps: [FillUp], end: YearMonth = .now(), limit: Int = 240) -> [YearMonth] {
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
            out[f.vehicleId, default: Array(repeating: 0.0, count: months.count)][idx] += f.cost
        }
        return out
    }

    /// Weighted average price per gallon (or per kWh) in each month; nil when nothing was bought.
    public static func monthlyAveragePrice(fillUps: [FillUp], months: [YearMonth]) -> [Double?] {
        var sums: [YearMonth: (cost: Double, gallons: Double)] = [:]
        for f in fillUps {
            guard let month = YearMonth.from(dateString: f.date) else { continue }
            let before = sums[month] ?? (0, 0)
            sums[month] = (before.cost + f.cost, before.gallons + f.gallons)
        }
        return months.map { month in
            guard let sum = sums[month], sum.gallons > 0 else { return nil }
            return sum.cost / sum.gallons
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
        let byVehicle = Dictionary(grouping: fillUps, by: \.vehicleId)
        return vehicles.map { v in
            let vFillUps = byVehicle[v.id] ?? []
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
    /// Sorted values that can tell their median also with one of them left out, without sorting again.
    private struct SortedValues {
        let values: [Double]

        init(_ values: [Double]) { self.values = values.sorted() }

        func median(without value: Double? = nil) -> Double? {
            var skipped = Int.max
            if let value {
                var low = 0
                var high = values.count
                while low < high {
                    let middle = (low + high) / 2
                    if values[middle] < value { low = middle + 1 } else { high = middle }
                }
                skipped = low
            }
            let count = values.count - (value == nil ? 0 : 1)
            guard count > 0 else { return nil }
            func at(_ index: Int) -> Double { values[index < skipped ? index : index + 1] }
            return count % 2 == 1 ? at(count / 2) : (at(count / 2 - 1) + at(count / 2)) / 2
        }
    }

    /// What is usual for one vehicle.
    private struct Profile {
        let count: Int
        let gallons: SortedValues
        let mpg: SortedValues

        init(_ fillUps: [FillUp], mpgById: [Int64: Double]) {
            count = fillUps.count
            gallons = SortedValues(fillUps.map(\.gallons))
            mpg = SortedValues(fillUps.compactMap { mpgById[$0.id] })
        }
    }

    private static func profiles(_ all: [FillUp], mpgById: [Int64: Double]) -> [(vehicleId: Int64, profile: Profile)] {
        Dictionary(grouping: all, by: \.vehicleId)
            .map { (vehicleId: $0.key, profile: Profile($0.value, mpgById: mpgById)) }
            .sorted { $0.vehicleId < $1.vehicleId }
    }

    /// - Parameter isIncluded: whether the profile of its own vehicle has this fill-up in it, so that it is left out.
    private static func hint(
        for fillUp: FillUp,
        mpg mine: Double,
        profiles: [(vehicleId: Int64, profile: Profile)],
        isIncluded: Bool,
        minHistory: Int
    ) -> OutlierHint? {
        guard let own = profiles.first(where: { $0.vehicleId == fillUp.vehicleId })?.profile,
              own.count - (isIncluded ? 1 : 0) >= minHistory,
              let typicalGallons = own.gallons.median(without: isIncluded ? fillUp.gallons : nil),
              let typicalMpg = own.mpg.median(without: isIncluded ? mine : nil)
        else { return nil }

        let smallFill = fillUp.gallons < typicalGallons * 0.5
        let oddEfficiency = typicalMpg > 0 && abs(mine / typicalMpg - 1.0) > 0.30
        guard smallFill && oddEfficiency else { return nil }

        // Find another vehicle whose fill-ups look like this one.
        var best: (vehicleId: Int64, delta: Double)?
        for (vehicleId, other) in profiles where vehicleId != fillUp.vehicleId && other.count >= minHistory {
            guard let g = other.gallons.median(), let m = other.mpg.median(), m > 0 else { continue }
            let gallonsClose = fillUp.gallons >= g * 0.5 && fillUp.gallons <= g * 2.0
            let delta = abs(mine / m - 1.0)
            if gallonsClose, delta <= 0.20, delta < (best?.delta ?? .infinity) { best = (vehicleId, delta) }
        }
        return OutlierHint(fillUpId: fillUp.id, typicalGallons: typicalGallons, typicalMpg: typicalMpg, suggestedVehicleId: best?.vehicleId)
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
        let others = profiles(all.filter { $0.id != fillUp.id }, mpgById: map)
        return hint(for: fillUp, mpg: mine, profiles: others, isIncluded: false, minHistory: minHistory)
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
        let known = profiles(all, mpgById: map)
        var out: [Int64: OutlierHint] = [:]
        for f in all {
            guard let mine = map[f.id] else { continue }
            out[f.id] = hint(for: f, mpg: mine, profiles: known, isIncluded: true, minHistory: minHistory)
        }
        return out
    }
}
