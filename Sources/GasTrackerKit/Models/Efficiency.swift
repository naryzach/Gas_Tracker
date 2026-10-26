import Foundation

public struct Interval: Equatable, Sendable {
    public let fillUpId: Int64
    public let vehicleId: Int64
    public let date: String
    public let miles: Double
    public let gallons: Double
    public let cost: Double

    public init(fillUpId: Int64, vehicleId: Int64, date: String, miles: Double, gallons: Double, cost: Double) {
        self.fillUpId = fillUpId
        self.vehicleId = vehicleId
        self.date = date
        self.miles = miles
        self.gallons = gallons
        self.cost = cost
    }

    /// Canonical MPG (miles per US gallon, or miles per kWh for electric)
    public var mpg: Double {
        return gallons > 0 ? miles / gallons : 0
    }
}

public enum Efficiency {
    /// Efficiency intervals for any mix of vehicles. Each interval ends at a full-tank fill-up and
    /// includes every partial fill-up since the previous full one.
    /// A fill-up flagged as following a missed one starts a fresh chain.
    public static func intervals(for fillUps: [FillUp]) -> [Interval] {
        var result: [Interval] = []
        let grouped = Dictionary(grouping: fillUps, by: { $0.vehicleId })

        for (_, ofVehicle) in grouped {
            var miles = 0.0
            var gallons = 0.0
            var cost = 0.0

            let sorted = ofVehicle.sorted { (a, b) in
                if a.date != b.date { return a.date < b.date }
                return a.id < b.id
            }

            for e in sorted {
                if e.skippedPrevious {
                    miles = 0.0
                    gallons = 0.0
                    cost = 0.0
                    continue
                }
                miles += e.tripMiles
                gallons += e.gallons
                cost += e.cost

                if e.fullTank {
                    if miles > 0 && gallons > 0 {
                        result.append(Interval(fillUpId: e.id, vehicleId: e.vehicleId, date: e.date, miles: miles, gallons: gallons, cost: cost))
                    }
                    miles = 0.0
                    gallons = 0.0
                    cost = 0.0
                }
            }
        }

        return result.sorted { (a, b) in
            if a.date != b.date { return a.date < b.date }
            return a.fillUpId < b.fillUpId
        }
    }

    /// Efficiency for each full-tank fill-up that has one, keyed by fillUp id (canonical MPG)
    public static func mpgByFillUp(_ fillUps: [FillUp]) -> [Int64: Double] {
        var map: [Int64: Double] = [:]
        for item in intervals(for: fillUps) {
            map[item.fillUpId] = item.mpg
        }
        return map
    }
}

public struct Stats: Equatable, Sendable {
    public let fillUps: Int
    public let totalGallons: Double
    public let totalMiles: Double
    public let totalSpend: Double
    public let averageMpg: Double?
    public let bestMpg: Double?
    public let worstMpg: Double?
    public let costPerMile: Double?
    public let averagePricePerGallon: Double?
    public let lastDate: String?

    public static func compute(for fillUps: [FillUp]) -> Stats {
        let ints = Efficiency.intervals(for: fillUps)
        let intervalMiles = ints.reduce(0.0) { $0 + $1.miles }
        let intervalGallons = ints.reduce(0.0) { $0 + $1.gallons }
        let totalGallons = fillUps.reduce(0.0) { $0 + $1.gallons }
        let totalSpend = fillUps.reduce(0.0) { $0 + $1.cost }
        let totalMiles = fillUps.reduce(0.0) { $0 + $1.tripMiles }

        let mpgs = ints.map { $0.mpg }
        let avgMpg = intervalGallons > 0 ? (intervalMiles / intervalGallons) : nil
        let bestMpg = mpgs.max()
        let worstMpg = mpgs.min()
        let cpm = intervalMiles > 0 ? (ints.reduce(0.0) { $0 + $1.cost } / intervalMiles) : nil
        let avgPrice = totalGallons > 0 ? (totalSpend / totalGallons) : nil
        let lastDate = fillUps.map { $0.date }.filter { !$0.isEmpty }.max()

        return Stats(
            fillUps: fillUps.count,
            totalGallons: totalGallons,
            totalMiles: totalMiles,
            totalSpend: totalSpend,
            averageMpg: avgMpg,
            bestMpg: bestMpg,
            worstMpg: worstMpg,
            costPerMile: cpm,
            averagePricePerGallon: avgPrice,
            lastDate: lastDate
        )
    }
}
