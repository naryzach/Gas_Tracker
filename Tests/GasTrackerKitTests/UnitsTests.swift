import XCTest
@testable import GasTrackerKit

final class UnitsTests: XCTestCase {
    func testDistanceConversions() {
        let miles = 100.0
        let km = UnitsConverter.distanceOf(miles: miles, unit: .kilometers)
        XCTAssertEqual(km, 160.9344, accuracy: 0.0001)

        let convertedBack = UnitsConverter.milesOf(distance: km, unit: .kilometers)
        XCTAssertEqual(convertedBack, 100.0, accuracy: 0.0001)
    }

    func testVolumeConversions() {
        let gallons = 10.0
        let liters = UnitsConverter.volumeOf(gallons: gallons, unit: .liter)
        XCTAssertEqual(liters, 37.85411784, accuracy: 0.0001)

        let convertedBack = UnitsConverter.gallonsOf(volume: liters, unit: .liter)
        XCTAssertEqual(convertedBack, 10.0, accuracy: 0.0001)
    }

    func testFuelEfficiencyConversions() {
        let mpgUs = UnitsConverter.efficiency(miles: 300, gallons: 10, unit: .mpgUs)!
        XCTAssertEqual(mpgUs, 30.0, accuracy: 0.001)

        let lPer100 = UnitsConverter.efficiency(miles: 300, gallons: 10, unit: .lPer100Km)!
        // 30 MPG US ≈ 7.84 L/100km
        XCTAssertEqual(lPer100, 7.84048, accuracy: 0.01)
    }
}
