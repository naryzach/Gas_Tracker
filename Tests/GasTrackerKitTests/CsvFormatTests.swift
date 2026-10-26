import XCTest
@testable import GasTrackerKit

final class CsvFormatTests: XCTestCase {
    func testExportAndParseCycle() {
        let v1 = Vehicle(id: 1, name: "Civic", type: .car, color: 0xFF3B82C4, powertrain: .gas)
        let f1 = FillUp(id: 1, vehicleId: 1, date: "2026-03-01", gallons: 11.2, pricePerGallon: 3.499, tripMiles: 340.5, odometerMiles: 45000, fullTank: true, station: "Shell", grade: "Regular", notes: "Highway drive")

        let csv = CsvFormat.export(fillUps: [f1], vehicles: [v1])
        XCTAssertTrue(csv.contains("date,vehicle,gallons,miles,price"))
        XCTAssertTrue(csv.contains("Civic"))
        XCTAssertTrue(csv.contains("Shell"))

        let parsed = CsvFormat.parse(csv)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].vehicle, "Civic")
        XCTAssertEqual(parsed[0].date, "2026-03-01")
        XCTAssertEqual(parsed[0].gallons, 11.2, accuracy: 0.001)
        XCTAssertEqual(parsed[0].miles, 340.5, accuracy: 0.001)
        XCTAssertEqual(parsed[0].station, "Shell")
    }

    func testLegacyFormatImport() {
        let legacyCsv = """
        vehicle,gallons,miles,price,date
        Civic,10.0,300.0,3.50,2026-02-01
        """
        let parsed = CsvFormat.parse(legacyCsv)
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].vehicle, "Civic")
        XCTAssertEqual(parsed[0].gallons, 10.0, accuracy: 0.001)
        XCTAssertEqual(parsed[0].miles, 300.0, accuracy: 0.001)
    }
}
