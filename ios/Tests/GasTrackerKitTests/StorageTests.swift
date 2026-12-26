import XCTest
@testable import GasTrackerKit

final class StorageTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var file: URL { folder.appendingPathComponent("gas_tracker.json") }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("storage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func fillUp(_ vehicle: Int64, _ date: String, gallons: Double = 10, price: Double = 3) -> FillUp {
        FillUp(vehicleId: vehicle, date: date, gallons: gallons, pricePerGallon: price, tripMiles: 300)
    }

    func testEverythingIsThereAfterAStart() {
        let repo = GasTrackerRepository(baseDirectory: folder)
        let id = repo.addVehicle(Vehicle(name: "Civic"))
        repo.addFillUp(fillUp(id, "2026-04-01"))
        repo.updateCurrency(CurrencySetting(code: "EUR"))
        let again = GasTrackerRepository(baseDirectory: folder)
        XCTAssertEqual(again.snapshot(), repo.snapshot())
        XCTAssertNil(again.problem)
    }

    func testADamagedFileIsKeptAndTheCopyIsUsed() throws {
        let repo = GasTrackerRepository(baseDirectory: folder)
        repo.addVehicle(Vehicle(name: "Civic"))
        _ = GasTrackerRepository(baseDirectory: folder)
        try Data("{ \"vehicles\": [".utf8).write(to: file)
        let again = GasTrackerRepository(baseDirectory: folder)
        XCTAssertEqual(again.vehicles.map(\.name), ["Civic"])
        guard case .restoredFromCopy(let name)? = again.problem else { return XCTFail("\(String(describing: again.problem))") }
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path))
    }

    func testOneUnknownWordDoesNotLoseTheRest() throws {
        let json = """
        {"vehicles":[{"id":1,"name":"Civic","type":"HOVERCRAFT","color":1,"powertrain":"STEAM"}],
         "fillUps":[{"id":1,"vehicleId":1,"date":"2026-04-01","gallons":10,"pricePerGallon":3}],
         "prefs":{"palette":"PLAID","themeMode":7}}
        """
        try Data(json.utf8).write(to: file)
        let repo = GasTrackerRepository(baseDirectory: folder)
        XCTAssertEqual(repo.vehicles.map(\.name), ["Civic"])
        XCTAssertEqual(repo.fillUps.count, 1)
        XCTAssertNil(repo.problem)
    }

    func testTheRevisionFollowsTheData() {
        let repo = GasTrackerRepository(baseDirectory: folder)
        let id = repo.addVehicle(Vehicle(name: "Civic"))
        let before = repo.revision
        repo.deleteFillUp(id: 99)
        XCTAssertEqual(repo.revision, before)
        repo.addFillUp(fillUp(id, "2026-04-01"))
        XCTAssertGreaterThan(repo.revision, before)
    }

    func testMergingTwiceAddsNothingTheSecondTime() {
        let repo = GasTrackerRepository(baseDirectory: folder)
        let mine = repo.addVehicle(Vehicle(name: "Leaf", powertrain: .gas))
        repo.addFillUp(fillUp(mine, "2026-04-01"))
        // The same name, but an electric one: it stays a vehicle of its own.
        let backup = [Vehicle(id: 7, name: "leaf", powertrain: .electric), Vehicle(id: 8, name: "LEAF", powertrain: .gas)]
        let fillUps = [fillUp(7, "2026-04-01"), fillUp(8, "2026-04-01"), fillUp(8, "2026-04-02"), fillUp(99, "2026-04-03")]
        let first = repo.mergeAll(vehicles: backup, fillUps: fillUps)
        XCTAssertEqual(first.addedVehicles, 1)
        XCTAssertEqual(first.addedFillUps, 2)
        XCTAssertEqual(first.skippedFillUps, 2)
        let second = repo.mergeAll(vehicles: backup, fillUps: fillUps)
        XCTAssertEqual(second.addedVehicles, 0)
        XCTAssertEqual(second.addedFillUps, 0)
        XCTAssertEqual(Set(repo.fillUps.map(\.id)).count, 3)
    }

    func testDeletingAndUndoing() {
        let repo = GasTrackerRepository(baseDirectory: folder)
        let id = repo.addVehicle(Vehicle(name: "Civic"))
        let first = repo.addFillUp(fillUp(id, "2026-04-01"))
        repo.addFillUp(fillUp(id, "2026-04-02"))
        let all = Set(repo.fillUps)
        let gone = repo.fillUps.first { $0.id == first }
        repo.deleteFillUp(id: first)
        if let gone { repo.restoreFillUp(gone) }
        XCTAssertEqual(Set(repo.fillUps), all)
    }

    // MARK: - CSV

    func testACsvFileWithEverythingComesBackTheSame() {
        let repo = GasTrackerRepository(baseDirectory: folder)
        let gas = repo.addVehicle(Vehicle(name: "Civic, \"the blue one\""))
        let electric = repo.addVehicle(Vehicle(name: "R1S", powertrain: .electric))
        repo.addFillUp(FillUp(
            vehicleId: gas, date: "2026-04-01", gallons: 10.123456, pricePerGallon: 3.456789, tripMiles: 300.5, odometerMiles: 10_300.25,
            fullTank: false, skippedPrevious: true, station: "Joe's; Gas, Inc.", grade: "Regular", notes: "said \"hi\"", rating: "87"
        ))
        repo.addFillUp(FillUp(vehicleId: electric, date: "2026-04-02", gallons: 61.5, pricePerGallon: 0.31, tripMiles: 180, rating: "11 kW"))

        let other = GasTrackerRepository(baseDirectory: folder.appendingPathComponent("other", isDirectory: true))
        let result = other.importCsv(repo.exportCsv())
        XCTAssertEqual(result.imported, 2)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertEqual(other.fillUps, repo.fillUps)
        XCTAssertEqual(other.vehicles.map(\.name), repo.vehicles.map(\.name))
        XCTAssertEqual(other.vehicles.map(\.powertrain), [.gas, .electric])
        // A second time everything is there already.
        XCTAssertEqual(other.importCsv(repo.exportCsv()).imported, 0)
    }

    func testAFileFromASpreadsheet() {
        let text = "\u{FEFF}Date;Vehicle;Gallons;Miles;Price;Notes\r\n2026-4-1;Civic;10,5;345;3,499;\"two\r\nlines\"\r\n;;;;;\r\nnonsense;Civic;1;1;1;\r\n"
        let file = CsvFormat.read(text)
        XCTAssertEqual(file.rows.count, 1)
        XCTAssertEqual(file.invalid, 1)
        XCTAssertEqual(file.rows.first?.date, "2026-04-01")
        XCTAssertEqual(file.rows.first?.gallons, 10.5)
        XCTAssertEqual(file.rows.first?.price, 3.499)
        XCTAssertEqual(file.rows.first?.notes, "two\r\nlines")
    }

    func testAQuoteThatNeverEndsDoesNotSwallowTheFile() {
        let text = "date,vehicle,gallons,miles,price,notes\n2026-04-01,Civic,10,300,3,\"broken\n2026-04-02,Civic,11,310,3,fine\n"
        XCTAssertEqual(CsvFormat.read(text).rows.count, 2)
    }

    func testALargeFileIsQuick() {
        let rows = (0..<5000).map { index in
            "2\(String(format: "%03d", index / 336))-\(String(format: "%02d", index / 28 % 12 + 1))-\(String(format: "%02d", index % 28 + 1)),Civic,10,300,3"
        }
        let repo = GasTrackerRepository(baseDirectory: folder)
        let started = Date()
        let result = repo.importCsv("date,vehicle,gallons,miles,price\n" + rows.joined(separator: "\n"))
        XCTAssertEqual(result.imported, 5000)
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }
}
