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
}

public enum EfficiencyUnit: String, Codable, CaseIterable, Sendable {
    case mpgUs = "MPG"
    case mpgImperial = "MPG (imp)"
    case lPer100Km = "L/100 km"
    case kmPerL = "km/L"

    public var label: String { rawValue }
    public var higherIsBetter: Bool { self != .lPer100Km }
}

public enum ElectricEfficiencyUnit: String, Codable, CaseIterable, Sendable {
    case miPerKwh = "mi/kWh"
    case kmPerKwh = "km/kWh"
    case kwhPer100Mi = "kWh/100 mi"
    case kwhPer100Km = "kWh/100 km"

    public var label: String { rawValue }
    public var higherIsBetter: Bool { self == .miPerKwh || self == .kmPerKwh }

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
        electricEfficiency: ElectricEfficiencyUnit = .miPerKwh
    ) {
        self.distance = distance
        self.volume = volume
        self.efficiency = efficiency
        self.electricEfficiency = electricEfficiency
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
        case .uk: return "miles · liters · MPG (imp)"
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
        for preset in allCases {
            if preset.settings.distance == settings.distance &&
               preset.settings.volume == settings.volume &&
               preset.settings.efficiency == settings.efficiency {
                return preset
            }
        }
        return nil
    }
}

public enum UnitsConverter {
    public static let litersPerUsGallon = 3.785411784
    public static let kmPerMile = 1.609344
    public static let kwhPerGallonEquivalent = 33.705

    public static func distanceOf(miles: Double, unit: DistanceUnit) -> Double {
        return miles * unit.perMile
    }

    public static func milesOf(distance: Double, unit: DistanceUnit) -> Double {
        return distance / unit.perMile
    }

    public static func volumeOf(gallons: Double, unit: VolumeUnit) -> Double {
        return gallons * litersPerUsGallon / unit.liters
    }

    public static func gallonsOf(volume: Double, unit: VolumeUnit) -> Double {
        return volume * unit.liters / litersPerUsGallon
    }

    public static func priceOf(pricePerGallon: Double, unit: VolumeUnit) -> Double {
        return pricePerGallon * unit.liters / litersPerUsGallon
    }

    public static func pricePerGallonOf(pricePerUnit: Double, unit: VolumeUnit) -> Double {
        return pricePerUnit * litersPerUsGallon / unit.liters
    }

    public static func costPerDistance(costPerMile: Double, unit: DistanceUnit) -> Double {
        return costPerMile / unit.perMile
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
}
