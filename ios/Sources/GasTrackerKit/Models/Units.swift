import Foundation

public enum DistanceUnit: String, Codable, CaseIterable, Sendable {
    case miles = "mi"
    case kilometers = "km"

    public var short: String { rawValue }
    public var long: String {
        switch self {
        case .miles: return "miles"
        case .kilometers: return "kilometers"
        }
    }

    public var perMile: Double {
        switch self {
        case .miles: return 1.0
        case .kilometers: return 1.609344
        }
    }

    public var backupName: String {
        switch self {
        case .miles: return "MILES"
        case .kilometers: return "KILOMETERS"
        }
    }

    public static func fromBackupName(_ name: String?) -> DistanceUnit {
        switch name?.uppercased() {
        case "KILOMETERS", "KM": return .kilometers
        default: return .miles
        }
    }
}

public enum VolumeUnit: String, Codable, CaseIterable, Sendable {
    case usGallon = "gal"
    case imperialGallon = "gal_imp"
    case liter = "L"

    public var short: String {
        switch self {
        case .usGallon, .imperialGallon: return "gal"
        case .liter: return "L"
        }
    }

    public var long: String {
        switch self {
        case .usGallon: return "gallons"
        case .imperialGallon: return "gallons (imperial)"
        case .liter: return "liters"
        }
    }

    public var liters: Double {
        switch self {
        case .usGallon: return 3.785411784
        case .imperialGallon: return 4.54609
        case .liter: return 1.0
        }
    }

    public var backupName: String {
        switch self {
        case .usGallon: return "US_GALLON"
        case .imperialGallon: return "IMPERIAL_GALLON"
        case .liter: return "LITER"
        }
    }

    public static func fromBackupName(_ name: String?) -> VolumeUnit {
        switch name?.uppercased() {
        case "IMPERIAL_GALLON", "GAL_IMP": return .imperialGallon
        case "LITER", "L": return .liter
        default: return .usGallon
        }
    }
}

public enum EfficiencyUnit: String, Codable, CaseIterable, Sendable {
    case mpgUs = "MPG"
    case mpgImperial = "MPG (imp)"
    case lPer100Km = "L/100 km"
    case kmPerL = "km/L"

    public var label: String { rawValue }
    public var higherIsBetter: Bool { self != .lPer100Km }

    public var backupName: String {
        switch self {
        case .mpgUs: return "MPG_US"
        case .mpgImperial: return "MPG_IMPERIAL"
        case .lPer100Km: return "L_PER_100KM"
        case .kmPerL: return "KM_PER_L"
        }
    }

    public static func fromBackupName(_ name: String?) -> EfficiencyUnit {
        switch name?.uppercased() {
        case "MPG_IMPERIAL", "MPG (IMP)": return .mpgImperial
        case "L_PER_100KM", "L/100 KM": return .lPer100Km
        case "KM_PER_L", "KM/L": return .kmPerL
        default: return .mpgUs
        }
    }
}

public enum ElectricEfficiencyUnit: String, Codable, CaseIterable, Sendable {
    case miPerKwh = "mi/kWh"
    case kmPerKwh = "km/kWh"
    case kwhPer100Mi = "kWh/100 mi"
    case kwhPer100Km = "kWh/100 km"

    public var label: String { rawValue }
    public var higherIsBetter: Bool { self == .miPerKwh || self == .kmPerKwh }

    public var backupName: String {
        switch self {
        case .miPerKwh: return "MI_PER_KWH"
        case .kmPerKwh: return "KM_PER_KWH"
        case .kwhPer100Mi: return "KWH_PER_100MI"
        case .kwhPer100Km: return "KWH_PER_100KM"
        }
    }

    public static func fromBackupName(_ name: String?, fallbackEfficiency: EfficiencyUnit = .mpgUs) -> ElectricEfficiencyUnit {
        switch name?.uppercased() {
        case "MI_PER_KWH", "MI/KWH": return .miPerKwh
        case "KM_PER_KWH", "KM/KWH": return .kmPerKwh
        case "KWH_PER_100MI", "KWH/100 MI": return .kwhPer100Mi
        case "KWH_PER_100KM", "KWH/100 KM": return .kwhPer100Km
        default: return defaultFor(fallbackEfficiency)
        }
    }

    public static func defaultFor(_ eff: EfficiencyUnit) -> ElectricEfficiencyUnit {
        switch eff {
        case .lPer100Km: return .kwhPer100Km
        case .kmPerL: return .kmPerKwh
        default: return .miPerKwh
        }
    }
}

public struct UnitSettings: Codable, Equatable, Sendable {
    public var distance: DistanceUnit
    public var volume: VolumeUnit
    public var efficiency: EfficiencyUnit
    public var electricEfficiency: ElectricEfficiencyUnit

    public init(
        distance: DistanceUnit = .miles,
        volume: VolumeUnit = .usGallon,
        efficiency: EfficiencyUnit = .mpgUs,
        electricEfficiency: ElectricEfficiencyUnit? = nil
    ) {
        self.distance = distance
        self.volume = volume
        self.efficiency = efficiency
        self.electricEfficiency = electricEfficiency ?? ElectricEfficiencyUnit.defaultFor(efficiency)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            distance: c.value(.distance) ?? .miles,
            volume: c.value(.volume) ?? .usGallon,
            efficiency: c.value(.efficiency) ?? .mpgUs,
            electricEfficiency: c.value(.electricEfficiency)
        )
    }
}

public enum UnitPreset: String, CaseIterable, Identifiable, Sendable {
    case us = "US"
    case uk = "UK"
    case metric = "Metric"
    case metricKmL = "Metric, km per liter"

    public var id: String { rawValue }
    public var label: String { rawValue }

    public var detail: String {
        switch self {
        case .us: return "miles · gallons · MPG"
        case .uk: return "miles · liters · MPG (imperial)"
        case .metric: return "kilometers · liters · L/100 km"
        case .metricKmL: return "kilometers · liters · km/L"
        }
    }

    public var settings: UnitSettings {
        switch self {
        case .us:
            return UnitSettings(distance: .miles, volume: .usGallon, efficiency: .mpgUs, electricEfficiency: .miPerKwh)
        case .uk:
            return UnitSettings(distance: .miles, volume: .liter, efficiency: .mpgImperial, electricEfficiency: .miPerKwh)
        case .metric:
            return UnitSettings(distance: .kilometers, volume: .liter, efficiency: .lPer100Km, electricEfficiency: .kwhPer100Km)
        case .metricKmL:
            return UnitSettings(distance: .kilometers, volume: .liter, efficiency: .kmPerL, electricEfficiency: .kmPerKwh)
        }
    }

    public static func matching(_ settings: UnitSettings) -> UnitPreset? {
        allCases.first { $0.settings == settings }
    }
}

public struct CurrencySetting: Codable, Equatable, Hashable, Sendable {
    public var code: String

    public init(code: String = "USD") {
        self.code = code
    }

    public static let choices: [String] = ["USD", "EUR", "GBP", "CAD", "AUD", "JPY", "CHF", "MXN", "INR"]

    /// How many decimals an amount has. There is no hundredth of a yen.
    public var decimals: Int { ["JPY", "KRW", "VND", "CLP", "ISK"].contains(code.uppercased()) ? 0 : 2 }

    public func symbol(locale: Locale = .current) -> String {
        switch code.uppercased() {
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "CAD": return "CA$"
        case "AUD": return "AU$"
        case "JPY": return "¥"
        case "CHF": return "CHF "
        case "MXN": return "MX$"
        case "INR": return "₹"
        default:
            let fmt = NumberFormatter()
            fmt.numberStyle = .currency
            fmt.currencyCode = code
            fmt.locale = locale
            if let sym = fmt.currencySymbol, !sym.isEmpty {
                return sym
            }
            return code
        }
    }

    public static func fromSymbol(_ symbol: String) -> CurrencySetting {
        switch symbol {
        case "$": return CurrencySetting(code: "USD")
        case "€": return CurrencySetting(code: "EUR")
        case "£": return CurrencySetting(code: "GBP")
        case "¥": return CurrencySetting(code: "JPY")
        case "CA$": return CurrencySetting(code: "CAD")
        case "AU$": return CurrencySetting(code: "AUD")
        case "₹": return CurrencySetting(code: "INR")
        default:
            if choices.contains(symbol.uppercased()) {
                return CurrencySetting(code: symbol.uppercased())
            }
            return CurrencySetting(code: "USD")
        }
    }
}

public enum UnitsConverter {
    public static let litersPerUsGallon = 3.785411784
    public static let kmPerMile = 1.609344
    /// EPA figure: energy in a gallon of gasoline (33.705 kWh), used to compare electric and gas efficiency.
    public static let kwhPerGallonEquivalent = 33.705

    public static func distanceOf(miles: Double, unit: DistanceUnit) -> Double {
        miles * unit.perMile
    }

    public static func milesOf(distance: Double, unit: DistanceUnit) -> Double {
        distance / unit.perMile
    }

    public static func volumeOf(gallons: Double, unit: VolumeUnit) -> Double {
        gallons * litersPerUsGallon / unit.liters
    }

    public static func gallonsOf(volume: Double, unit: VolumeUnit) -> Double {
        volume * unit.liters / litersPerUsGallon
    }

    public static func priceOf(pricePerGallon: Double, unit: VolumeUnit) -> Double {
        pricePerGallon * unit.liters / litersPerUsGallon
    }

    public static func pricePerGallonOf(pricePerUnit: Double, unit: VolumeUnit) -> Double {
        pricePerUnit * litersPerUsGallon / unit.liters
    }

    public static func costPerDistance(costPerMile: Double, unit: DistanceUnit) -> Double {
        costPerMile / unit.perMile
    }

    public static func efficiency(miles: Double, gallons: Double, unit: EfficiencyUnit) -> Double? {
        guard miles > 0 && gallons > 0 else { return nil }
        let liters = gallons * litersPerUsGallon
        let km = miles * kmPerMile
        switch unit {
        case .mpgUs:
            return miles / gallons
        case .mpgImperial:
            return miles / (liters / VolumeUnit.imperialGallon.liters)
        case .lPer100Km:
            return (liters / km) * 100.0
        case .kmPerL:
            return km / liters
        }
    }

    public static func electricEfficiency(miles: Double, kwh: Double, unit: ElectricEfficiencyUnit) -> Double? {
        guard miles > 0 && kwh > 0 else { return nil }
        let km = miles * kmPerMile
        switch unit {
        case .miPerKwh:
            return miles / kwh
        case .kmPerKwh:
            return km / kwh
        case .kwhPer100Mi:
            return (kwh / miles) * 100.0
        case .kwhPer100Km:
            return (kwh / km) * 100.0
        }
    }

    /// Miles per gallon-equivalent (MPGe) for an electric vehicle's miles per kWh.
    public static func mpgEquivalent(milesPerKwh: Double) -> Double {
        milesPerKwh * kwhPerGallonEquivalent
    }
}

/// Making a formatter is slow, and a long history needs thousands of numbers, so each kind is made once.
private enum NumberFormatters {
    private static let lock = NSLock()
    private static var known: [String: NumberFormatter] = [:]

    static func text(_ value: Double, locale: Locale, minDecimals: Int, maxDecimals: Int) -> String {
        let key = "\(locale.identifier)|\(minDecimals)|\(maxDecimals)"
        lock.lock()
        defer { lock.unlock() }
        let formatter: NumberFormatter
        if let one = known[key] {
            formatter = one
        } else {
            formatter = NumberFormatter()
            formatter.locale = locale
            formatter.numberStyle = .decimal
            formatter.minimumFractionDigits = minDecimals
            formatter.maximumFractionDigits = maxDecimals
            known[key] = formatter
        }
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.*f", minDecimals, value)
    }
}

/// Turns stored canonical values (US gallons, miles, kWh) into formatted text using user's units & currency.
public struct GasFormatter: Sendable {
    public static let dash = "—"

    public let units: UnitSettings
    public let currency: CurrencySetting
    public let locale: Locale
    public let symbol: String

    public init(
        units: UnitSettings = UnitSettings(),
        currency: CurrencySetting = CurrencySetting(),
        locale: Locale = Locale(identifier: "en_US")
    ) {
        self.units = units
        self.currency = currency
        self.locale = locale
        self.symbol = currency.symbol(locale: locale)
    }

    private func number(_ value: Double, minDecimals: Int, maxDecimals: Int) -> String {
        NumberFormatters.text(value, locale: locale, minDecimals: minDecimals, maxDecimals: maxDecimals)
    }

    public func money(_ amount: Double) -> String {
        symbol + number(amount, minDecimals: currency.decimals, maxDecimals: currency.decimals)
    }

    public func axisAmount(_ amount: Double, decimals: Int = 0) -> String {
        symbol + number(amount, minDecimals: decimals, maxDecimals: decimals)
    }

    /// An amount for the side of a chart, where there is room for about six characters.
    public func axisLabel(_ amount: Double, decimals: Int = 0) -> String {
        let sign = symbol.count == 1 ? symbol : ""
        let size = abs(amount)
        if size >= 1_000_000 { return sign + number(amount / 1_000_000, minDecimals: 0, maxDecimals: 1) + "M" }
        if size >= 10_000 { return sign + number(amount / 1_000, minDecimals: 0, maxDecimals: 1) + "k" }
        return sign + number(amount, minDecimals: decimals, maxDecimals: decimals)
    }

    public func priceValue(_ pricePerGallon: Double) -> Double {
        UnitsConverter.priceOf(pricePerGallon: pricePerGallon, unit: units.volume)
    }

    public func price(_ pricePerGallon: Double) -> String {
        let v = UnitsConverter.priceOf(pricePerGallon: pricePerGallon, unit: units.volume)
        return symbol + number(v, minDecimals: currency.decimals, maxDecimals: 3)
    }

    public func costPerDistance(_ costPerMile: Double) -> String {
        symbol + number(UnitsConverter.costPerDistance(costPerMile: costPerMile, unit: units.distance), minDecimals: 3, maxDecimals: 3)
    }

    public func volume(_ gallons: Double) -> String {
        number(UnitsConverter.volumeOf(gallons: gallons, unit: units.volume), minDecimals: 0, maxDecimals: 3)
    }

    public func volumeWithUnit(_ gallons: Double) -> String {
        volume(gallons) + " " + units.volume.short
    }

    public func distance(_ miles: Double, decimals: Int = 1) -> String {
        number(UnitsConverter.distanceOf(miles: miles, unit: units.distance), minDecimals: 0, maxDecimals: decimals)
    }

    public func distanceWithUnit(_ miles: Double, decimals: Int = 1) -> String {
        distance(miles, decimals: decimals) + " " + units.distance.short
    }

    public func efficiency(miles: Double, gallons: Double) -> String {
        guard let v = UnitsConverter.efficiency(miles: miles, gallons: gallons, unit: units.efficiency) else {
            return Self.dash
        }
        return number(v, minDecimals: 1, maxDecimals: 1)
    }

    public func efficiencyWithUnit(miles: Double, gallons: Double) -> String {
        guard let v = UnitsConverter.efficiency(miles: miles, gallons: gallons, unit: units.efficiency) else {
            return Self.dash
        }
        return number(v, minDecimals: 1, maxDecimals: 1) + " " + units.efficiency.label
    }

    public func efficiencyValue(_ value: Double?) -> String {
        guard let value = value else { return Self.dash }
        return number(value, minDecimals: 1, maxDecimals: 1)
    }

    // MARK: - Powertrain-aware formatting

    public func amount(_ amount: Double, powertrain: Powertrain) -> String {
        powertrain == .electric ? number(amount, minDecimals: 0, maxDecimals: 3) : volume(amount)
    }

    public func amountWithUnit(_ amount: Double, powertrain: Powertrain) -> String {
        self.amount(amount, powertrain: powertrain) + " " + energyUnit(powertrain)
    }

    public func energyUnit(_ powertrain: Powertrain) -> String {
        powertrain == .electric ? "kWh" : units.volume.short
    }

    public func unitPrice(_ price: Double, powertrain: Powertrain) -> String {
        powertrain == .electric ? symbol + number(price, minDecimals: currency.decimals, maxDecimals: 3) : self.price(price)
    }

    public func unitPriceValue(_ price: Double, powertrain: Powertrain) -> Double {
        powertrain == .electric ? price : priceValue(price)
    }

    public func efficiencyOf(canonical: Double?, powertrain: Powertrain) -> Double? {
        guard let canonical = canonical, canonical > 0 else { return nil }
        if powertrain == .electric {
            return UnitsConverter.electricEfficiency(miles: canonical, kwh: 1.0, unit: units.electricEfficiency)
        } else {
            return UnitsConverter.efficiency(miles: canonical, gallons: 1.0, unit: units.efficiency)
        }
    }

    public func efficiencyLabel(_ powertrain: Powertrain) -> String {
        powertrain == .electric ? units.electricEfficiency.label : units.efficiency.label
    }

    public func efficiencyHigherIsBetter(_ powertrain: Powertrain) -> Bool {
        powertrain == .electric ? units.electricEfficiency.higherIsBetter : units.efficiency.higherIsBetter
    }

    public func efficiencyNumber(canonical: Double?, powertrain: Powertrain) -> String {
        efficiencyValue(efficiencyOf(canonical: canonical, powertrain: powertrain))
    }

    public func efficiencyFull(canonical: Double?, powertrain: Powertrain) -> String {
        guard let v = efficiencyOf(canonical: canonical, powertrain: powertrain) else { return Self.dash }
        return number(v, minDecimals: 1, maxDecimals: 1) + " " + efficiencyLabel(powertrain)
    }

    public func efficiencyEquivalentOf(canonical: Double?, powertrain: Powertrain) -> Double? {
        guard let canonical = canonical, canonical > 0 else { return nil }
        let mpg = powertrain == .electric ? UnitsConverter.mpgEquivalent(milesPerKwh: canonical) : canonical
        return UnitsConverter.efficiency(miles: mpg, gallons: 1.0, unit: units.efficiency)
    }

    /// Plain unformatted numeric input string trimmed of trailing zeros (used when loading into edit forms).
    public static func inputString(_ value: Double, decimals: Int) -> String {
        let factor = pow(10.0, Double(decimals))
        let rounded = (value * factor).rounded() / factor
        let formatted = String(format: "%.*f", decimals, rounded)
        guard formatted.contains(".") else { return formatted }
        var s = formatted
        while s.last == "0" { s.removeLast() }
        if s.last == "." { s.removeLast() }
        return s
    }
}
