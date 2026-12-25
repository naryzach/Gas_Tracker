import XCTest
@testable import GasTrackerKit

final class BackupFormatTests: XCTestCase {
    private func sampleBackupData() -> BackupData {
        let v1 = Vehicle(id: 1, name: "Honda Civic", type: .car, color: 0xFF3B82C4, make: "Honda", model: "Civic", year: 2022, tankGallons: 12.4, fuelType: "Gasoline", startOdometerMiles: 10000, powertrain: .gas)
        let v2 = Vehicle(id: 2, name: "Rivian R1S", type: .suv, color: 0xFF0F9D7A, make: "Rivian", model: "R1S", year: 2025, tankGallons: 135.0, powertrain: .electric)
        let f1 = FillUp(id: 1, vehicleId: 1, date: "2026-04-01", gallons: 10.5, pricePerGallon: 3.499, tripMiles: 345.0, odometerMiles: 10345, fullTank: true, skippedPrevious: false, station: "Shell", grade: "Regular", notes: "Commute", rating: "87")
        let f2 = FillUp(id: 2, vehicleId: 2, date: "2026-04-05", gallons: 62.0, pricePerGallon: 0.31, tripMiles: 180.0, fullTank: true, station: "Home", grade: "Home", rating: "11 kW")
        var choices = ChoiceLists()
        choices = choices.added(.gas, .grade, text: "E85")
        let prefs = AppPrefs(
            themeMode: .dark,
            palette: .ocean,
            wallpaperColors: false,
            units: UnitPreset.metric.settings,
            currency: CurrencySetting(code: "CAD"),
            openDetailsByDefault: true,
            odometerByDefault: true,
            choices: choices
        )
        return BackupData(createdAt: "2026-04-06T12:00:00Z", appVersion: "2.0.2", vehicles: [v1, v2], fillUps: [f1, f2], prefs: prefs)
    }

    func testEncodeDecodeRoundTripAndAndroidCompatibility() throws {
        let original = sampleBackupData()
        let json = try BackupFormat.encode(original)

        // Verify Android-compatible format metadata and enum names
        XCTAssertTrue(json.contains("\"format\" : \"gas-tracker-backup\""))
        XCTAssertTrue(json.contains("\"version\" : 2"))
        XCTAssertTrue(json.contains("\"palette\" : \"OCEAN\""))
        XCTAssertTrue(json.contains("\"themeMode\" : \"DARK\""))
        XCTAssertTrue(json.contains("\"efficiency\" : \"L_PER_100KM\""))
        XCTAssertTrue(json.contains("\"electricEfficiency\" : \"KWH_PER_100KM\""))

        let decoded = try BackupFormat.decode(json)
        XCTAssertEqual(decoded.vehicles.count, 2)
        XCTAssertEqual(decoded.vehicles[0].name, "Honda Civic")
        XCTAssertEqual(decoded.vehicles[1].powertrain, .electric)
        XCTAssertEqual(decoded.fillUps.count, 2)
        XCTAssertEqual(decoded.fillUps[0].rating, "87")
        XCTAssertEqual(decoded.fillUps[1].rating, "11 kW")
        XCTAssertEqual(decoded.prefs?.themeMode, .dark)
        XCTAssertEqual(decoded.prefs?.palette, .ocean)
        XCTAssertEqual(decoded.prefs?.units, UnitPreset.metric.settings)
        XCTAssertEqual(decoded.prefs?.currency.code, "CAD")
        XCTAssertTrue(decoded.prefs?.choices.of(.gas, .grade).contains("E85") == true)
    }

    func testContentHashIgnoresTimestampAndDetectsChanges() {
        let a = sampleBackupData()
        let b = BackupData(createdAt: "2026-12-31T23:59:59Z", appVersion: "9.9.9", vehicles: a.vehicles, fillUps: a.fillUps, prefs: a.prefs)
        XCTAssertEqual(BackupFormat.contentHash(a), BackupFormat.contentHash(b))

        var modifiedFillUps = a.fillUps
        modifiedFillUps[0].gallons += 0.5
        let c = BackupData(createdAt: a.createdAt, appVersion: a.appVersion, vehicles: a.vehicles, fillUps: modifiedFillUps, prefs: a.prefs)
        XCTAssertNotEqual(BackupFormat.contentHash(a), BackupFormat.contentHash(c))
    }

    func testBackupNamingAndPruning() {
        let names = [
            "gas-tracker-backup-2026-01-01-1000.json",
            "gas-tracker-backup-2026-01-02-1000.json",
            "gas-tracker-backup-2026-01-03-1000.json",
            "notes.txt",
            "other.json"
        ]
        XCTAssertTrue(BackupFormat.isBackupName(names[0]))
        XCTAssertFalse(BackupFormat.isBackupName("notes.txt"))
        XCTAssertNotNil(BackupFormat.timeOf(names[0]))

        let pruned = BackupFormat.namesToPrune(names, keep: 2)
        XCTAssertEqual(pruned, ["gas-tracker-backup-2026-01-01-1000.json"])
    }

    func testDecodeValidationErrors() {
        XCTAssertThrowsError(try BackupFormat.decode("not json"))
        XCTAssertThrowsError(try BackupFormat.decode("{\"format\":\"other\",\"version\":2}"))
        XCTAssertThrowsError(try BackupFormat.decode("{\"format\":\"gas-tracker-backup\",\"version\":99}"))
        // Fill-up referencing missing vehicle
        let orphan = """
        {"format":"gas-tracker-backup","version":2,"vehicles":[],"fillUps":[{"vehicleId":5,"date":"2026-01-01","gallons":10,"pricePerGallon":3,"tripMiles":100}]}
        """
        XCTAssertThrowsError(try BackupFormat.decode(orphan))
    }

    func testBackupEngineSkipsUnchangedAndPrunes() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BackupEngineTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let target = LocalFolderTarget(directoryUrl: dir, label: "TestFolder")
        let data = sampleBackupData()
        let baseDate = Date(timeIntervalSince1970: 1_775_000_000)

        let engine1 = BackupEngine(now: { baseDate })
        let out1 = await engine1.run(data: data, targets: [target], keep: 2, force: false, lastHash: nil)
        XCTAssertTrue(out1.ok)
        XCTAssertFalse(out1.skippedUnchanged)

        // Second auto run with same hash skips upload
        let out2 = await engine1.run(data: data, targets: [target], keep: 2, force: false, lastHash: out1.hash)
        XCTAssertTrue(out2.skippedUnchanged)
        XCTAssertFalse(out2.attempted)

        // Two more forced runs at later timestamps -> pruned down to keep = 2
        let engine2 = BackupEngine(now: { baseDate.addingTimeInterval(120) })
        _ = await engine2.run(data: data, targets: [target], keep: 2, force: true, lastHash: out1.hash)
        let engine3 = BackupEngine(now: { baseDate.addingTimeInterval(240) })
        _ = await engine3.run(data: data, targets: [target], keep: 2, force: true, lastHash: out1.hash)

        let remaining = try await target.list()
        XCTAssertEqual(remaining.count, 2)
    }

    func testBackupManagerMergeReplaceAndUndoRestore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BackupMgrTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let repo = GasTrackerRepository(baseDirectory: dir)
        let mgr = BackupManager(repository: repo, secrets: InMemorySecretStore())

        let existingV = repo.addVehicle(Vehicle(name: "Existing Car"))
        _ = repo.addFillUp(FillUp(vehicleId: existingV, date: "2026-01-01", gallons: 8, pricePerGallon: 3.0, tripMiles: 240))

        let backup = sampleBackupData()

        // Merge keeps existing vehicle & fill-up and adds backup's 2 vehicles & 2 fill-ups
        try mgr.restore(backup, mode: .merge, restoreSettings: false)
        XCTAssertEqual(repo.vehicles.count, 3)
        XCTAssertEqual(repo.fillUps.count, 3)
        XCTAssertTrue(mgr.hasUndoRestore())

        // Undo puts back exactly the 1 vehicle & 1 fill-up
        XCTAssertTrue(try mgr.undoRestore())
        XCTAssertEqual(repo.vehicles.count, 1)
        XCTAssertEqual(repo.fillUps.count, 1)

        // Replace replaces everything and applies settings
        try mgr.restore(backup, mode: .replace, restoreSettings: true)
        XCTAssertEqual(repo.vehicles.count, 2)
        XCTAssertEqual(repo.fillUps.count, 2)
        XCTAssertEqual(repo.prefs.palette, .ocean)
    }

    func testBackupHealthStates() {
        let now: Int64 = 1_775_000_000_000
        XCTAssertEqual(BackupHealth.of(config: BackupConfig(), status: BackupStatus(), nowMillis: now), .notSetUp)

        let cfg = BackupConfig(interval: .daily, folder: FolderDestination(path: "/tmp", label: "Tmp", enabled: true))
        XCTAssertEqual(BackupHealth.of(config: cfg, status: BackupStatus(), nowMillis: now), .waiting)
        XCTAssertEqual(BackupHealth.of(config: cfg, status: BackupStatus(lastError: "Offline"), nowMillis: now), .problem)
        XCTAssertEqual(BackupHealth.of(config: cfg, status: BackupStatus(lastSuccessAt: now - 1000), nowMillis: now), .ok)

        // Daily interval = 24h; threshold is (24*2 + 24) = 72h
        let old = now - (75 * 3_600_000)
        XCTAssertEqual(BackupHealth.of(config: cfg, status: BackupStatus(lastSuccessAt: old), nowMillis: now), .overdue)
    }

    func testWebDavXmlParsing() throws {
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <d:multistatus xmlns:d="DAV:">
          <d:response>
            <d:href>/remote.php/dav/files/user/GasTracker/</d:href>
            <d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop></d:propstat>
          </d:response>
          <d:response>
            <d:href>/remote.php/dav/files/user/GasTracker/gas-tracker-backup-2026-04-01-0930.json</d:href>
            <d:propstat><d:prop>
              <d:getcontentlength>4096</d:getcontentlength>
              <d:getlastmodified>Wed, 01 Apr 2026 09:30:00 GMT</d:getlastmodified>
              <d:resourcetype/>
            </d:prop></d:propstat>
          </d:response>
        </d:multistatus>
        """
        let entries = try WebDavXml.parse(xml)
        XCTAssertEqual(entries.count, 2)
        XCTAssertTrue(entries[0].isFolder)
        XCTAssertFalse(entries[1].isFolder)
        XCTAssertEqual(entries[1].name, "gas-tracker-backup-2026-04-01-0930.json")
        XCTAssertEqual(entries[1].size, 4096)
        XCTAssertNotNil(entries[1].modifiedMillis)
    }
}
