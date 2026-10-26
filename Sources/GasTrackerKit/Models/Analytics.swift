import Foundation

public struct MonthlySpend: Identifiable, Sendable {
    public var id: String { month } // "2026-03"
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

    public init(vehicle: Vehicle, stats: Stats) {
        self.vehicle = vehicle
        self.stats = stats
    }
}

public enum AnalyticsEngine {
    public static func monthlySpending(for fillUps: [FillUp]) -> [MonthlySpend] {
        var months: [String: (spend: Double, gallons: Double, miles: Double, count: Int)] = [:]

        for f in fillUps {
            guard f.date.count >= 7 else { continue }
            let month = String(f.date.prefix(7)) // "YYYY-MM"
            let prev = months[month] ?? (0.0, 0.0, 0.0, 0)
            months[month] = (prev.spend + f.cost, prev.gallons + f.gallons, prev.miles + f.tripMiles, prev.count + 1)
        }

        return months.keys.sorted().map { m in
            let data = months[m]!
            return MonthlySpend(month: m, totalSpend: data.spend, totalGallons: data.gallons, totalMiles: data.miles, count: data.count)
        }
    }

    public static func efficiencyTrend(for fillUps: [FillUp]) -> [EfficiencyPoint] {
        let ints = Efficiency.intervals(for: fillUps)
        return ints.map {
            EfficiencyPoint(fillUpId: $0.fillUpId, vehicleId: $0.vehicleId, date: $0.date, value: $0.mpg)
        }
    }

    public static func priceTrend(for fillUps: [FillUp]) -> [PricePoint] {
        let sorted = fillUps.sorted { $0.date < $1.date }
        return sorted.map {
            PricePoint(fillUpId: $0.id, date: $0.date, price: $0.pricePerGallon, station: $0.station)
        }
    }

    public static func comparisons(vehicles: [Vehicle], fillUps: [FillUp]) -> [VehicleComparison] {
        return vehicles.map { v in
            let vFillUps = fillUps.filter { $0.vehicleId == v.id }
            let stats = Stats.compute(for: vFillUps)
            return VehicleComparison(vehicle: v, stats: stats)
        }
    }
}
