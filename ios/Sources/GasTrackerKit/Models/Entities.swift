import Foundation

public enum Powertrain: String, Codable, CaseIterable, Sendable {
    case gas = "gas"
    case electric = "electric"

    public var label: String {
        switch self {
        case .gas: return "Gas"
        case .electric: return "Electric"
        }
    }

    public var stationLabel: String {
        switch self {
        case .gas: return "Station"
        case .electric: return "Charger"
        }
    }

    public var gradeLabel: String {
        switch self {
        case .gas: return "Fuel grade"
        case .electric: return "Charge type"
        }
    }

    public var ratingLabel: String {
        switch self {
        case .gas: return "Octane"
        case .electric: return "Charging speed"
        }
    }

    public var defaultGrades: [String] {
        switch self {
        case .gas: return ["Regular", "Midgrade", "Premium", "Diesel"]
        case .electric: return ["Home", "Level 2", "DC fast"]
        }
    }

    public var defaultRatings: [String] {
        switch self {
        case .gas: return ["87", "89", "91", "93"]
        case .electric: return ["7 kW", "11 kW", "22 kW", "50 kW", "150 kW", "250 kW"]
        }
    }

    public static func fromKey(_ key: String?) -> Powertrain {
        guard let key = key else { return .gas }
        return Powertrain(rawValue: key.lowercased()) ?? .gas
    }
}

public enum VehicleType: String, Codable, CaseIterable, Sendable {
    case car = "car"
    case suv = "suv"
    case truck = "truck"
    case van = "van"
    case motorcycle = "motorcycle"
    case scooter = "scooter"

    public var label: String {
        switch self {
        case .car: return "Car"
        case .suv: return "SUV"
        case .truck: return "Truck"
        case .van: return "Van"
        case .motorcycle: return "Motorcycle"
        case .scooter: return "Scooter"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .car: return "car.fill"
        case .suv: return "car.side.fill"
        case .truck: return "box.truck.fill"
        case .van: return "van.fill"
        case .motorcycle: return "bicycle"
        case .scooter: return "scooter"
        }
    }

    public static func fromKey(_ key: String?) -> VehicleType {
        guard let key = key else { return .car }
        return VehicleType(rawValue: key.lowercased()) ?? .car
    }

    public static func inferFromAverageGallons(_ avgGallons: Double) -> VehicleType {
        if avgGallons <= 0.0 { return .car }
        if avgGallons < 2.0 { return .scooter }
        if avgGallons < 6.0 { return .motorcycle }
        return .car
    }
}

public struct VehicleColors {
    public static let choices: [Int64] = [
        0xFF3B82C4, // blue
        0xFFF2A33A, // amber
        0xFF33B24A, // green
        0xFFD9453B, // red
        0xFF7C5CC4, // purple
        0xFF0F9D7A, // teal
        0xFF6B7480, // gray
        0xFF2A2F36  // black
    ]

    public static func forIndex(_ index: Int) -> Int64 {
        let count = choices.count
        let idx = ((index % count) + count) % count
        return choices[idx]
    }
}

public struct Vehicle: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: Int64
    public var name: String
    public var type: VehicleType
    public var color: Int64
    public var make: String?
    public var model: String?
    public var year: Int?
    public var tankGallons: Double?
    public var fuelType: String?
    public var startOdometerMiles: Double?
    public var powertrain: Powertrain

    public init(
        id: Int64 = 0,
        name: String,
        type: VehicleType = .car,
        color: Int64 = VehicleColors.choices[0],
        make: String? = nil,
        model: String? = nil,
        year: Int? = nil,
        tankGallons: Double? = nil,
        fuelType: String? = nil,
        startOdometerMiles: Double? = nil,
        powertrain: Powertrain = .gas
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.color = color
        self.make = make
        self.model = model
        self.year = year
        self.tankGallons = tankGallons
        self.fuelType = fuelType
        self.startOdometerMiles = startOdometerMiles
        self.powertrain = powertrain
    }

    public var isElectric: Bool { powertrain == .electric }

    public var description: String {
        let parts = [year.map { "\($0)" }, make, model].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.joined(separator: " ")
    }

    public var typeLabel: String {
        if isElectric {
            return type == .suv ? "Electric SUV" : "Electric \(type.label.lowercased())"
        }
        return type.label
    }

    /// Only the id and the name are needed. Everything else falls back to its usual value.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        type = c.value(.type) ?? .car
        color = c.value(.color) ?? VehicleColors.choices[0]
        make = c.value(.make)
        model = c.value(.model)
        year = c.value(.year)
        tankGallons = c.value(.tankGallons)
        fuelType = c.value(.fuelType)
        startOdometerMiles = c.value(.startOdometerMiles)
        powertrain = c.value(.powertrain) ?? .gas
    }
}

public struct FillUp: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: Int64
    public var vehicleId: Int64
    public var date: String // yyyy-MM-dd
    public var gallons: Double
    public var pricePerGallon: Double
    public var tripMiles: Double
    public var odometerMiles: Double?
    public var fullTank: Bool
    public var skippedPrevious: Bool
    public var station: String?
    public var grade: String?
    public var notes: String?
    public var rating: String?

    public init(
        id: Int64 = 0,
        vehicleId: Int64,
        date: String,
        gallons: Double,
        pricePerGallon: Double,
        tripMiles: Double,
        odometerMiles: Double? = nil,
        fullTank: Bool = true,
        skippedPrevious: Bool = false,
        station: String? = nil,
        grade: String? = nil,
        notes: String? = nil,
        rating: String? = nil
    ) {
        self.id = id
        self.vehicleId = vehicleId
        self.date = date
        self.gallons = gallons
        self.pricePerGallon = pricePerGallon
        self.tripMiles = tripMiles
        self.odometerMiles = odometerMiles
        self.fullTank = fullTank
        self.skippedPrevious = skippedPrevious
        self.station = station
        self.grade = grade
        self.notes = notes
        self.rating = rating
    }

    public var cost: Double {
        return gallons * pricePerGallon
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int64.self, forKey: .id)
        vehicleId = try c.decode(Int64.self, forKey: .vehicleId)
        date = try c.decode(String.self, forKey: .date)
        gallons = try c.decode(Double.self, forKey: .gallons)
        pricePerGallon = try c.decode(Double.self, forKey: .pricePerGallon)
        tripMiles = c.value(.tripMiles) ?? 0
        odometerMiles = c.value(.odometerMiles)
        fullTank = c.value(.fullTank) ?? true
        skippedPrevious = c.value(.skippedPrevious) ?? false
        station = c.value(.station)
        grade = c.value(.grade)
        notes = c.value(.notes)
        rating = c.value(.rating)
    }
}
