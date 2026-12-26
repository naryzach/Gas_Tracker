import Foundation
import Network

/// Manages backup settings, status, execution, certificate inspection, restore (Merge/Replace), and undo-restore.
public final class BackupManager: @unchecked Sendable {
    /// Whether there is a connection, and whether using it costs money.
    public typealias NetworkCheck = @Sendable () async -> (isOnline: Bool, isExpensive: Bool)

    public let repository: GasTrackerRepository
    public let secrets: any SecretStore
    private let settings: DataFile
    private let safetyDir: URL
    private let engine = BackupEngine()
    private let network: NetworkCheck
    private let lock = NSLock()
    private var state = PersistedState(config: BackupConfig(), status: BackupStatus())
    private var isRunning = false

    /// After a failure the automatic backup waits this long before it tries again.
    private static let pauseAfterFailure: Int64 = 15 * 60_000

    public var config: BackupConfig { locked { $0.config } }
    public var status: BackupStatus { locked { $0.status } }

    private struct PersistedState: Codable, Equatable {
        var config: BackupConfig
        var status: BackupStatus

        init(config: BackupConfig, status: BackupStatus) {
            self.config = config
            self.status = status
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            config = c.value(.config) ?? BackupConfig()
            status = c.value(.status) ?? BackupStatus()
        }
    }

    public init(
        repository: GasTrackerRepository,
        secrets: any SecretStore = KeychainSecretStore(),
        network: @escaping NetworkCheck = BackupManager.currentNetwork
    ) {
        self.repository = repository
        self.secrets = secrets
        self.network = network
        self.settings = DataFile(url: repository.baseDirectory.appendingPathComponent("backup_settings.json"))
        self.safetyDir = repository.baseDirectory.appendingPathComponent("before-restore", isDirectory: true)
        if let stored = settings.load({ try JSONDecoder().decode(PersistedState.self, from: $0) }) { state = stored }
    }

    private func locked<T>(_ body: (inout PersistedState) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        let before = state
        let result = body(&state)
        if state != before {
            let new = state
            settings.save {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                return try encoder.encode(new)
            }
        }
        return result
    }

    public func updateConfig(_ transform: (inout BackupConfig) -> Void) {
        locked { state in
            let before = state.config
            transform(&state.config)
            if state.config.folder != before.folder || state.config.webdav != before.webdav {
                // The new place has nothing yet, and what went wrong with the old one doesn't matter any more.
                state.status.hashes = nil
                state.status.lastHash = nil
                state.status.lastError = nil
            }
        }
    }

    public func recordOutcome(_ outcome: BackupEngine.Outcome, nowMillis: Int64 = BackupManager.nowMillis()) {
        locked { state in
            state.status.lastAttemptAt = nowMillis
            if outcome.skippedUnchanged {
                state.status.lastCheckedAt = nowMillis
                state.status.lastError = nil
                return
            }
            var hashes = state.status.hashes ?? [:]
            for result in outcome.results where result.error == nil { hashes[result.label] = outcome.hash }
            state.status.hashes = hashes
            if outcome.ok {
                state.status.lastSuccessAt = nowMillis
                state.status.lastCheckedAt = nowMillis
                state.status.lastError = nil
                state.status.lastHash = outcome.hash
                state.status.lastDestinations = outcome.results.map(\.label).joined(separator: " and ")
            } else if let error = outcome.errorSummary {
                state.status.lastError = error
            }
        }
    }

    public static func nowMillis() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    public static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"

    public func snapshot(appVersion: String = BackupManager.appVersion) -> BackupData {
        let now = repository.snapshot()
        return BackupData(
            createdAt: ISO8601DateFormatter().string(from: Date()),
            appVersion: appVersion,
            vehicles: now.vehicles,
            fillUps: now.fillUps,
            prefs: now.prefs
        )
    }

    /// The places to back up to, and what is wrong with the others.
    public func targets(onlyEnabled: Bool = true) -> ([any BackupTarget], [BackupEngine.TargetResult]) {
        let config = self.config
        var list: [any BackupTarget] = []
        var problems: [BackupEngine.TargetResult] = []

        if let folder = config.folder, folder.enabled || !onlyEnabled {
            list.append(LocalFolderTarget(destination: folder))
        }
        if let webdav = config.webdav, webdav.enabled || !onlyEnabled {
            do {
                guard let password = secrets.get(SecretKeys.webDavPassword) else {
                    throw BackupError.message("The password is missing. Enter it again in the server settings.")
                }
                list.append(try WebDavTarget(
                    folderUrl: webdav.url,
                    username: webdav.username,
                    password: password,
                    pinnedSha256: webdav.pinnedSha256,
                    label: webdav.host
                ))
            } catch {
                problems.append(.init(label: webdav.host, error: error.localizedDescription))
            }
        }
        return (list, problems)
    }

    public func backupNow(auto: Bool = false) async -> BackupEngine.Outcome {
        guard begin() else {
            return BackupEngine.Outcome(
                hash: "",
                skippedUnchanged: false,
                fileName: nil,
                results: [.init(label: "Backup", error: "Another backup is still running.")]
            )
        }
        defer { end() }

        let (targets, problems) = self.targets(onlyEnabled: true)
        let status = self.status
        let ran = await engine.run(
            data: snapshot(),
            targets: targets,
            keep: config.keep,
            force: !auto,
            lastHash: problems.isEmpty ? status.lastHash : nil,
            hashes: status.hashes ?? [:]
        )
        let outcome = problems.isEmpty ? ran : BackupEngine.Outcome(
            hash: ran.hash,
            skippedUnchanged: false,
            fileName: ran.fileName,
            results: ran.results + problems
        )
        recordOutcome(outcome)
        return outcome
    }

    private func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if isRunning { return false }
        isRunning = true
        return true
    }

    private func end() {
        lock.lock()
        defer { lock.unlock() }
        isRunning = false
    }

    public func isDue(nowMillis: Int64 = BackupManager.nowMillis()) -> Bool {
        let (config, status) = locked { ($0.config, $0.status) }
        guard config.hasDestination, let hours = config.interval.hours else { return false }
        if status.lastError != nil, let last = status.lastAttemptAt, (0..<Self.pauseAfterFailure).contains(nowMillis - last) { return false }
        let last = [status.lastCheckedAt, status.lastSuccessAt].compactMap { $0 }.max() ?? 0
        // A clock that was set back must not stop the backups.
        return nowMillis - last >= hours * 3_600_000 || nowMillis < last - 3_600_000
    }

    /// Runs an automatic backup if scheduled and due (called on app launch / foreground).
    public func runScheduledIfDue() async {
        guard isDue() else { return }
        if config.webdav?.enabled == true {
            let connection = await self.network()
            guard connection.isOnline, !config.wifiOnly || !connection.isExpensive else { return }
        }
        _ = await backupNow(auto: true)
    }

    public static let currentNetwork: NetworkCheck = {
        await withCheckedContinuation { done in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                monitor.pathUpdateHandler = nil
                monitor.cancel()
                done.resume(returning: (isOnline: path.status == .satisfied, isExpensive: path.isExpensive))
            }
            monitor.start(queue: DispatchQueue(label: "GasTracker.network"))
        }
    }

    // MARK: - WebDAV setup

    /// Whether the stored password belongs to this server and user. It must never be sent to another one.
    public func hasSavedPassword(url: String, username: String) -> Bool {
        guard let saved = config.webdav, secrets.get(SecretKeys.webDavPassword) != nil,
              let old = try? WebDavTarget.parse(saved.url), let new = try? WebDavTarget.parse(url)
        else { return false }
        return old.host?.lowercased() == new.host?.lowercased() && old.port == new.port
            && saved.username == username.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func password(typed: String?, url: String, username: String) throws -> String {
        if let typed, !typed.isEmpty { return typed }
        guard hasSavedPassword(url: url, username: username), let saved = secrets.get(SecretKeys.webDavPassword) else {
            throw BackupError.message("Enter the password for this server.")
        }
        return saved
    }

    public func saveWebDav(url: String, username: String, password: String?, pinnedSha256: String?, enabled: Bool = true) throws {
        let address = try WebDavTarget.parse(url).absoluteString
        let secret = try self.password(typed: password, url: url, username: username)
        guard secrets.put(SecretKeys.webDavPassword, value: secret) else {
            throw BackupError.message("The password couldn't be stored on this phone. Unlock it and try again.")
        }
        updateConfig { config in
            config.webdav = WebDavDestination(
                url: address,
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                pinnedSha256: pinnedSha256,
                enabled: enabled
            )
        }
    }

    public func removeWebDav() {
        secrets.put(SecretKeys.webDavPassword, value: nil)
        updateConfig { $0.webdav = nil }
    }

    public func testWebDav(url: String, username: String, password: String?, pinnedSha256: String?) async throws -> Int {
        let target = try WebDavTarget(
            folderUrl: url,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: try self.password(typed: password, url: url, username: username),
            pinnedSha256: pinnedSha256,
            label: "server"
        )
        return try await target.test()
    }

    public func inspectCertificate(url: String) async throws -> ServerCertificate {
        let address = try WebDavTarget.parse(url)
        return try await WebDavTls.fetchCertificate(host: address.host ?? "", port: address.port ?? 443)
    }

    // MARK: - Restore & Undo

    public func listBackups() async -> (candidates: [BackupCandidate], problems: [String]) {
        let (targets, setup) = self.targets(onlyEnabled: false)
        var found: [BackupCandidate] = []
        var problems = setup.map { "\($0.label): \($0.error ?? "")" }
        for target in targets {
            do {
                found += try await target.list().map { BackupCandidate(target: target, file: $0) }
            } catch {
                problems.append("\(target.label): \(error.localizedDescription)")
            }
        }
        found.sort { $0.file.name > $1.file.name }
        return (found, problems)
    }

    public func readCandidate(_ candidate: BackupCandidate) async throws -> BackupData {
        try Self.decode(try await candidate.target.read(name: candidate.file.name))
    }

    public static func decode(_ data: Data) throws -> BackupData {
        guard let text = String(data: data, encoding: .utf8) else {
            throw BackupFormatError.invalid("That backup file couldn't be read as text.")
        }
        return try BackupFormat.decode(text)
    }

    private func safetyCopies() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: safetyDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    public func hasUndoRestore() -> Bool { !safetyCopies().isEmpty }

    /// Restores a backup using Replace or Merge, saving a safety snapshot first for Undo.
    public func restore(_ data: BackupData, mode: RestoreMode = .replace, restoreSettings: Bool = true) throws {
        guard !data.vehicles.isEmpty else { throw BackupError.message("There is nothing in this backup.") }
        // Save pre-restore safety snapshot (keep last 3)
        try FileManager.default.createDirectory(at: safetyDir, withIntermediateDirectories: true)
        let copy = safetyDir.appendingPathComponent("before-restore-\(Self.nowMillis()).json")
        try Data(BackupFormat.encode(snapshot()).utf8).write(to: copy, options: .atomic)
        for old in safetyCopies().dropFirst(3) { try? FileManager.default.removeItem(at: old) }

        switch mode {
        case .replace:
            repository.replaceAll(vehicles: data.vehicles, fillUps: data.fillUps)
        case .merge:
            repository.mergeAll(vehicles: data.vehicles, fillUps: data.fillUps)
        }
        if restoreSettings, let prefs = data.prefs { repository.applyBackupPrefs(prefs) }
        repository.flush()
    }

    public func undoRestore() throws -> Bool {
        guard let latest = safetyCopies().first else { return false }
        let data = try Self.decode(Data(contentsOf: latest))
        repository.replaceAll(vehicles: data.vehicles, fillUps: data.fillUps)
        if let prefs = data.prefs { repository.applyBackupPrefs(prefs) }
        repository.flush()
        try? FileManager.default.removeItem(at: latest)
        return true
    }
}
