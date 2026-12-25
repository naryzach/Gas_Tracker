import XCTest
@testable import GasTrackerKit

final class AnalyticsOutliersTests: XCTestCase {
    func testOutlierDetectionAndVehicleSuggestion() {
        let truck = Vehicle(id: 1, name: "F-150", type: .truck, powertrain: .gas)
        let moto = Vehicle(id: 2, name: "MT-07", type: .motorcycle, powertrain: .gas)

        var fillUps: [FillUp] = []
        // 6 normal truck fills: ~20 gal, ~18 MPG (360 mi)
        for i in 1...6 {
            fillUps.append(FillUp(id: Int64(i), vehicleId: 1, date: String(format: "2026-01-%02d", i), gallons: 20.0, pricePerGallon: 3.50, tripMiles: 360.0))
        }
        // 6 normal motorcycle fills: ~3 gal, ~55 MPG (165 mi)
        for i in 1...6 {
            fillUps.append(FillUp(id: Int64(10 + i), vehicleId: 2, date: String(format: "2026-01-%02d", i), gallons: 3.0, pricePerGallon: 3.80, tripMiles: 165.0))
        }
        // Mislogged motorcycle fill placed on the truck: 3.1 gal, 170 mi (~54.8 MPG)
        let mislogged = FillUp(id: 99, vehicleId: 1, date: "2026-01-20", gallons: 3.1, pricePerGallon: 3.80, tripMiles: 170.0)
        fillUps.append(mislogged)

        // Normal partial fill on truck (5 gal, 90 mi = 18 MPG) should NOT be flagged
        let normalSmall = FillUp(id: 100, vehicleId: 1, date: "2026-01-25", gallons: 5.0, pricePerGallon: 3.50, tripMiles: 90.0)
        fillUps.append(normalSmall)

        let hints = Outliers.checkAll(all: fillUps, vehicles: [truck, moto])
        let hint = try! XCTUnwrap(hints[99])
        XCTAssertEqual(hint.fillUpId, 99)
        XCTAssertEqual(hint.suggestedVehicleId, 2)
        XCTAssertNil(hints[100], "Small fill with normal efficiency should not be flagged as outlier")
    }

    func testOutliersKeepGasAndElectricSeparate() {
        let car = Vehicle(id: 1, name: "Civic", powertrain: .gas)
        let ev = Vehicle(id: 2, name: "Bolt", powertrain: .electric)

        var fillUps: [FillUp] = []
        for i in 1...6 {
            fillUps.append(FillUp(id: Int64(i), vehicleId: 1, date: String(format: "2026-02-%02d", i), gallons: 12.0, pricePerGallon: 3.50, tripMiles: 360.0))
            fillUps.append(FillUp(id: Int64(20 + i), vehicleId: 2, date: String(format: "2026-02-%02d", i), gallons: 40.0, pricePerGallon: 0.25, tripMiles: 160.0))
        }
        // Small EV charge with weird efficiency: should NOT suggest the gas Civic
        fillUps.append(FillUp(id: 50, vehicleId: 2, date: "2026-02-20", gallons: 12.0, pricePerGallon: 0.25, tripMiles: 360.0))

        let hints = Outliers.checkAll(all: fillUps, vehicles: [car, ev])
        let evHint = try! XCTUnwrap(hints[50])
        XCTAssertNil(evHint.suggestedVehicleId, "Gas vehicle must never be suggested for an electric vehicle")
    }

    func testAnalyticsMonthlySpendPriceAndPercentChange() {
        let months = AnalyticsEngine.lastMonths(count: 3, end: YearMonth(year: 2026, month: 4))
        XCTAssertEqual(months.map(\.formatted), ["2026-02", "2026-03", "2026-04"])

        let fillUps = [
            FillUp(id: 1, vehicleId: 1, date: "2026-02-10", gallons: 10, pricePerGallon: 3.00, tripMiles: 300),
            FillUp(id: 2, vehicleId: 1, date: "2026-04-05", gallons: 10, pricePerGallon: 4.00, tripMiles: 300),
            FillUp(id: 3, vehicleId: 2, date: "2026-04-12", gallons: 5, pricePerGallon: 4.00, tripMiles: 150)
        ]

        let spend = AnalyticsEngine.monthlySpendByVehicle(fillUps: fillUps, months: months)
        XCTAssertEqual(spend[1], [30.0, 0.0, 40.0])
        XCTAssertEqual(spend[2], [0.0, 0.0, 20.0])

        let avgPrices = AnalyticsEngine.monthlyAveragePrice(fillUps: fillUps, months: months)
        XCTAssertEqual(avgPrices[0]!, 3.00, accuracy: 0.001)
        XCTAssertNil(avgPrices[1])
        XCTAssertEqual(avgPrices[2]!, 4.00, accuracy: 0.001)

        XCTAssertEqual(AnalyticsEngine.percentChange(current: 120, previous: 100)!, 20.0, accuracy: 0.001)
        XCTAssertNil(AnalyticsEngine.percentChange(current: 120, previous: 0))
    }

    func testHistorySearchAndFilters() {
        let ev = Vehicle(id: 2, name: "Ioniq 5", type: .suv, powertrain: .electric)
        let fill = FillUp(id: 7, vehicleId: 2, date: "2026-05-14", gallons: 42.5, pricePerGallon: 0.35, tripMiles: 170, fullTank: false, station: "Electrify America", grade: "DC fast", notes: "Road trip", rating: "150 kW")
        let fmt = GasFormatter(units: UnitPreset.us.settings, currency: CurrencySetting(code: "USD"), locale: Locale(identifier: "en_US"))

        XCTAssertTrue(HistorySearch.matches(fillUp: fill, vehicle: ev, query: "ioniq electrify partial electric 150", formatter: fmt, locale: Locale(identifier: "en_US")))
        XCTAssertFalse(HistorySearch.matches(fillUp: fill, vehicle: ev, query: "shell", formatter: fmt, locale: Locale(identifier: "en_US")))

        var filter = HistoryFilter(station: "Electrify America", grade: "DC fast", fromDate: "2026-05-01", toDate: "2026-05-31", outliersOnly: true, powertrain: .electric)
        XCTAssertTrue(HistorySearch.matchesFilter(fillUp: fill, vehicle: ev, filter: filter, outlierIds: [7]))
        XCTAssertFalse(HistorySearch.matchesFilter(fillUp: fill, vehicle: ev, filter: filter, outlierIds: []))

        filter.powertrain = .gas
        XCTAssertFalse(HistorySearch.matchesFilter(fillUp: fill, vehicle: ev, filter: filter, outlierIds: [7]))
    }

    func testRepositoryDoesNotResurrectDemoFillUps() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("GasRepoTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let repo1 = GasTrackerRepository(baseDirectory: dir)
        XCTAssertTrue(repo1.vehicles.isEmpty)
        XCTAssertTrue(repo1.fillUps.isEmpty)

        let vId = repo1.addVehicle(Vehicle(name: "Accord"))
        _ = repo1.addFillUp(FillUp(vehicleId: vId, date: "2026-03-01", gallons: 10, pricePerGallon: 3.5, tripMiles: 320))
        XCTAssertEqual(repo1.fillUps.count, 1)

        repo1.deleteAllFillUps()
        XCTAssertTrue(repo1.fillUps.isEmpty)

        // Reloading from disk must keep fill-ups empty and never resurrect demo data
        let repo2 = GasTrackerRepository(baseDirectory: dir)
        XCTAssertEqual(repo2.vehicles.count, 1)
        XCTAssertTrue(repo2.fillUps.isEmpty)
    }
}
