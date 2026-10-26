import XCTest
@testable import GasTrackerKit

final class EfficiencyTests: XCTestCase {
    func testEfficiencyIntervals() {
        // Given three fill-ups: first full, second partial, third full
        let f1 = FillUp(id: 1, vehicleId: 1, date: "2026-01-01", gallons: 10.0, pricePerGallon: 3.50, tripMiles: 300.0, fullTank: true)
        let f2 = FillUp(id: 2, vehicleId: 1, date: "2026-01-08", gallons: 5.0, pricePerGallon: 3.60, tripMiles: 150.0, fullTank: false)
        let f3 = FillUp(id: 3, vehicleId: 1, date: "2026-01-15", gallons: 7.0, pricePerGallon: 3.55, tripMiles: 210.0, fullTank: true)

        let intervals = Efficiency.intervals(for: [f1, f2, f3])
        XCTAssertEqual(intervals.count, 2)

        // First interval is f1
        XCTAssertEqual(intervals[0].fillUpId, 1)
        XCTAssertEqual(intervals[0].mpg, 30.0, accuracy: 0.001)

        // Second interval combines f2 and f3: total miles 150 + 210 = 360, total gallons 5 + 7 = 12
        XCTAssertEqual(intervals[1].fillUpId, 3)
        XCTAssertEqual(intervals[1].miles, 360.0, accuracy: 0.001)
        XCTAssertEqual(intervals[1].gallons, 12.0, accuracy: 0.001)
        XCTAssertEqual(intervals[1].mpg, 30.0, accuracy: 0.001)
    }

    func testSkippedPreviousFillUpResetsChain() {
        let f1 = FillUp(id: 1, vehicleId: 1, date: "2026-01-01", gallons: 10.0, pricePerGallon: 3.50, tripMiles: 300.0, fullTank: true)
        let f2 = FillUp(id: 2, vehicleId: 1, date: "2026-01-08", gallons: 10.0, pricePerGallon: 3.50, tripMiles: 300.0, fullTank: true, skippedPrevious: true)

        let intervals = Efficiency.intervals(for: [f1, f2])
        // f2 skipped previous, so its distance covers unknown fuel and it is excluded from intervals
        XCTAssertEqual(intervals.count, 1)
        XCTAssertEqual(intervals[0].fillUpId, 1)
    }

    func testStatsComputation() {
        let f1 = FillUp(id: 1, vehicleId: 1, date: "2026-01-01", gallons: 10.0, pricePerGallon: 3.50, tripMiles: 300.0, fullTank: true)
        let f2 = FillUp(id: 2, vehicleId: 1, date: "2026-01-08", gallons: 10.0, pricePerGallon: 4.00, tripMiles: 350.0, fullTank: true)

        let stats = Stats.compute(for: [f1, f2])
        XCTAssertEqual(stats.fillUps, 2)
        XCTAssertEqual(stats.totalGallons, 20.0, accuracy: 0.001)
        XCTAssertEqual(stats.totalMiles, 650.0, accuracy: 0.001)
        XCTAssertEqual(stats.totalSpend, 75.0, accuracy: 0.001)
        XCTAssertEqual(stats.averageMpg!, 32.5, accuracy: 0.001)
        XCTAssertEqual(stats.bestMpg!, 35.0, accuracy: 0.001)
        XCTAssertEqual(stats.worstMpg!, 30.0, accuracy: 0.001)
    }
}
