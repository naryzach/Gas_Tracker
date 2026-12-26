import XCTest
@testable import GasTrackerKit

/// Backups to a real WebDAV server on this computer.
final class ServerBackupTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private static var server: TestServer?

    override func setUpWithError() throws {
        if Self.server == nil { Self.server = try TestServer() }
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("server-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    override class func tearDown() {
        server?.stop()
        server = nil
    }

    private func server() throws -> TestServer { try XCTUnwrap(Self.server) }

    private func manager(network: @escaping BackupManager.NetworkCheck = { (isOnline: true, isExpensive: false) }) -> BackupManager {
        let repo = GasTrackerRepository(baseDirectory: folder)
        if repo.vehicles.isEmpty {
            let id = repo.addVehicle(Vehicle(name: "Civic"))
            repo.addFillUp(FillUp(vehicleId: id, date: "2026-04-01", gallons: 10, pricePerGallon: 3, tripMiles: 300))
        }
        return BackupManager(repository: repo, secrets: InMemorySecretStore(), network: network)
    }

    private func pin() async throws -> String {
        try await WebDavTls.fetchCertificate(host: "127.0.0.1", port: try server().port).sha256
    }

    private func message(of work: () async throws -> Void) async -> String {
        do {
            try await work()
            return ""
        } catch {
            return error.localizedDescription
        }
    }

    func testTheCertificateIsOnlyAcceptedWhenItWasApproved() async throws {
        let address = try server().address + "/pinned"
        let backups = manager()
        let refused = await message {
            _ = try await backups.testWebDav(url: address, username: TestServer.username, password: TestServer.password, pinnedSha256: nil)
        }
        XCTAssertTrue(refused.contains("certificate isn't trusted"), refused)

        let seen = try await backups.inspectCertificate(url: address)
        XCTAssertTrue(seen.selfSigned)
        let wrong = (seen.sha256.hasPrefix("AA") ? "BB" : "AA") + String(seen.sha256.dropFirst(2))
        let stillRefused = await message {
            _ = try await backups.testWebDav(url: address, username: TestServer.username, password: TestServer.password, pinnedSha256: wrong)
        }
        XCTAssertTrue(stillRefused.contains("certificate isn't trusted"), stillRefused)
        XCTAssertEqual(try server().files(in: "pinned"), [])

        let count = try await backups.testWebDav(url: address, username: TestServer.username, password: TestServer.password, pinnedSha256: seen.sha256)
        XCTAssertEqual(count, 0)
        XCTAssertEqual(try server().files(in: "pinned"), [], "The test file is gone again")
    }

    func testAWrongPasswordAndAFolderWithoutPermission() async throws {
        let pin = try await self.pin()
        let backups = manager()
        let address = try server().address
        let password = await message {
            _ = try await backups.testWebDav(url: address + "/a", username: TestServer.username, password: "no", pinnedSha256: pin)
        }
        XCTAssertTrue(password.contains("didn't accept that username and password"), password)
        let folder = await message {
            _ = try await backups.testWebDav(url: address + "/read-only", username: TestServer.username, password: TestServer.password, pinnedSha256: pin)
        }
        XCTAssertTrue(folder.contains("isn't allowed to use this folder"), folder)
    }

    func testABackupThereAndBackAgain() async throws {
        let pin = try await self.pin()
        let backups = manager()
        // Folders that aren't there yet, one of them with a space in its name.
        let address = try server().address + "/apps/Gas Tracker"
        try backups.saveWebDav(url: address, username: TestServer.username, password: TestServer.password, pinnedSha256: pin)
        let outcome = await backups.backupNow()
        XCTAssertTrue(outcome.ok, outcome.errorSummary ?? "")
        let name = try XCTUnwrap(outcome.fileName)
        XCTAssertEqual(try server().files(in: "apps/Gas Tracker"), [name])

        let before = backups.repository.snapshot()
        backups.repository.deleteAllFillUps()
        backups.repository.updateCurrency(CurrencySetting(code: "EUR"))
        let (found, problems) = await backups.listBackups()
        XCTAssertEqual(problems, [])
        let candidate = try XCTUnwrap(found.first)
        XCTAssertEqual(candidate.file.name, name)
        try backups.restore(try await backups.readCandidate(candidate))
        XCTAssertEqual(backups.repository.fillUps, before.fillUps)
        XCTAssertEqual(backups.repository.vehicles, before.vehicles)
        XCTAssertTrue(try backups.undoRestore())
        XCTAssertEqual(backups.repository.fillUps, [])
    }

    func testServersThatCanNotRenameOrTakeNoHiddenNames() async throws {
        let pin = try await self.pin()
        for folder in ["no-move", "no-hidden"] {
            let target = try WebDavTarget(
                folderUrl: try server().address + "/" + folder, username: TestServer.username, password: TestServer.password,
                pinnedSha256: pin, label: "server"
            )
            let name = BackupFormat.fileName()
            try await target.write(name: name, data: Data("{}".utf8))
            XCTAssertEqual(try server().files(in: folder), [name], folder)
            let read = try await target.read(name: name)
            XCTAssertEqual(read, Data("{}".utf8))
            try await target.delete(name: name)
            XCTAssertEqual(try server().files(in: folder), [], folder)
        }
    }

    func testOldCopiesGoAndOtherFilesStay() async throws {
        let place = try server().root.appendingPathComponent("full", isDirectory: true)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        for name in ["gas-tracker-backup-2025-01-01-0800.json", "gas-tracker-backup-2025-01-02-0800.json",
                     ".gas-tracker-backup-2025-01-03-0800.json.tmp", "holiday.json"] {
            try Data("{}".utf8).write(to: place.appendingPathComponent(name))
        }
        let backups = manager()
        backups.updateConfig { $0.keep = 2 }
        try backups.saveWebDav(
            url: try server().address + "/full", username: TestServer.username, password: TestServer.password, pinnedSha256: try await pin()
        )
        let outcome = await backups.backupNow()
        let name = try XCTUnwrap(outcome.fileName)
        XCTAssertEqual(try server().files(in: "full"), ["gas-tracker-backup-2025-01-02-0800.json", name, "holiday.json"])
    }

    func testABigBackup() async throws {
        let target = try WebDavTarget(
            folderUrl: try server().address + "/big", username: TestServer.username, password: TestServer.password,
            pinnedSha256: try await pin(), label: "server"
        )
        let data = Data(repeating: 65, count: 20_000_000)
        let name = BackupFormat.fileName()
        try await target.write(name: name, data: data)
        let back = try await target.read(name: name)
        XCTAssertEqual(back.count, data.count)
    }

    func testAutomaticBackupsWaitForTheirTime() async throws {
        let backups = manager()
        try backups.saveWebDav(
            url: try server().address + "/auto", username: TestServer.username, password: TestServer.password, pinnedSha256: try await pin()
        )
        await backups.runScheduledIfDue()
        XCTAssertEqual(try server().files(in: "auto"), [], "It is off")
        backups.updateConfig { $0.interval = .daily }
        await backups.runScheduledIfDue()
        XCTAssertEqual(try server().files(in: "auto").count, 1)
        XCTAssertFalse(backups.isDue())
        XCTAssertTrue(backups.isDue(nowMillis: BackupManager.nowMillis() + 25 * 3_600_000))
    }

    func testAutomaticBackupsDoNotUseMobileDataUnasked() async throws {
        let backups = manager(network: { (isOnline: true, isExpensive: true) })
        try backups.saveWebDav(
            url: try server().address + "/mobile", username: TestServer.username, password: TestServer.password, pinnedSha256: try await pin()
        )
        backups.updateConfig { $0.interval = .daily }
        await backups.runScheduledIfDue()
        XCTAssertEqual(try server().files(in: "mobile"), [])
        XCTAssertNil(backups.status.lastError)
        backups.updateConfig { $0.wifiOnly = false }
        await backups.runScheduledIfDue()
        XCTAssertEqual(try server().files(in: "mobile").count, 1)
    }

    func testTheSavedPasswordStaysWithItsServer() async throws {
        let backups = manager()
        try backups.saveWebDav(url: "nas.example.com/backups", username: "me", password: "secret", pinnedSha256: nil)
        XCTAssertEqual(backups.config.webdav?.url, "https://nas.example.com/backups/")
        XCTAssertTrue(backups.hasSavedPassword(url: "https://NAS.example.com/other", username: "me "))
        XCTAssertFalse(backups.hasSavedPassword(url: "https://nas.example.com:8443/backups", username: "me"))
        XCTAssertFalse(backups.hasSavedPassword(url: "https://other.example.com/backups", username: "me"))
        XCTAssertThrowsError(try backups.saveWebDav(url: "https://other.example.com", username: "me", password: nil, pinnedSha256: nil))
        backups.removeWebDav()
        XCTAssertNil(backups.config.webdav)
        XCTAssertFalse(backups.hasSavedPassword(url: "https://nas.example.com", username: "me"))
    }

    func testNobodyAnswers() async throws {
        let target = try WebDavTarget(folderUrl: "https://127.0.0.1:1/x", username: "a", password: "b", pinnedSha256: nil, label: "server")
        let text = await message { _ = try await target.list() }
        XCTAssertTrue(text.contains("Couldn't connect to 127.0.0.1"), text)
    }
}
