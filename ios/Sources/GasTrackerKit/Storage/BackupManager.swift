import Foundation

/// Local or iCloud Drive folder backup target using security-scoped bookmarks when available.
public final class LocalFolderTarget: BackupTarget, @unchecked Sendable {
    public let label: String
    private let folderUrl: URL
    private let bookmarkData: Data?

    public init(destination: FolderDestination) {
        self.label = "folder “\(destination.label)”"
        self.folderUrl = URL(fileURLWithPath: destination.path, isDirectory: true)
        self.bookmarkData = destination.bookmarkData
    }

    public init(directoryUrl: URL, label: String) {
        self.label = label
        self.folderUrl = directoryUrl
        self.bookmarkData = nil
    }

    private func withResolvedFolder<T>(_ work: (URL) throws -> T) throws -> T {
        var resolved = folderUrl
        if let data = bookmarkData {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                resolved = url
            }
        }
        let accessing = resolved.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                resolved.stopAccessingSecurityScopedResource()
            }
        }
        return try work(resolved)
    }

    public func list() async throws -> [RemoteBackup] {
        try withResolvedFolder { dir in
            let fm = FileManager.default
            guard fm.fileExists(atPath: dir.path) else { return [] }
            let urls = try fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            return urls.compactMap { url in
                let name = url.lastPathComponent
                guard BackupFormat.isBackupName(name) else { return nil }
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
                if values?.isDirectory == true { return nil }
                let size = values?.fileSize.map(Int64.init)
                let modified = values?.contentModificationDate.map { Int64($0.timeIntervalSince1970 * 1000) }
                return RemoteBackup(name: name, sizeBytes: size, modifiedMillis: modified)
            }
        }
    }

    public func write(name: String, data: Data) async throws {
        try withResolvedFolder { dir in
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(name)
            try data.write(to: dest, options: .atomic)
        }
    }

    public func read(name: String) async throws -> Data {
        try withResolvedFolder { dir in
            let src = dir.appendingPathComponent(name)
            return try Data(contentsOf: src)
        }
    }

    public func delete(name: String) async throws {
        guard BackupFormat.isBackupName(name) else { return }
        try withResolvedFolder { dir in
            let target = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
        }
    }
}

/// Manages backup settings, status, execution, certificate inspection, restore (Merge/Replace), and undo-restore.
public final class BackupManager: @unchecked Sendable {
    public let repository: GasTrackerRepository
    public let secrets: any SecretStore
    private let settingsFile: URL
    private let safetyDir: URL
    private let engine = BackupEngine()
    private let lock = NSLock()

    public private(set) var config: BackupConfig = BackupConfig()
    public private(set) var status: BackupStatus = BackupStatus()

    private struct PersistedState: Codable {
        var config: BackupConfig
        var status: BackupStatus
    }

    public init(
        repository: GasTrackerRepository,
        secrets: any SecretStore = KeychainSecretStore()
    ) {
        self.repository = repository
        self.secrets = secrets
        self.settingsFile = repository.baseDirectory.appendingPathComponent("backup_settings.json")
        self.safetyDir = repository.baseDirectory.appendingPathComponent("before-restore", isDirectory: true)
        try? FileManager.default.createDirectory(at: safetyDir, withIntermediateDirectories: true)
        loadSettings()
    }

    private func loadSettings() {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: settingsFile),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data)
        else { return }
        self.config = state.config
        self.status = state.status
    }

    private func saveSettingsLocked() {
        let state = PersistedState(config: config, status: status)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(state) {
            try? data.write(to: settingsFile, options: .atomic)
        }
    }

    private func currentState() -> (BackupConfig, BackupStatus) {
        lock.withLock { (config, status) }
    }

    public func updateConfig(_ transform: (inout BackupConfig) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        transform(&config)
        saveSettingsLocked()
    }

    public func recordOutcome(_ outcome: BackupEngine.Outcome, nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        lock.lock()
        defer { lock.unlock() }
        status.lastAttemptAt = nowMillis
        if outcome.skippedUnchanged {
            status.lastCheckedAt = nowMillis
            status.lastError = nil
        } else if outcome.ok {
            status.lastSuccessAt = nowMillis
            status.lastCheckedAt = nowMillis
            status.lastError = nil
            status.lastHash = outcome.hash
            status.lastDestinations = outcome.results.map(\.label).joined(separator: " and ")
        } else if let err = outcome.errorSummary {
            status.lastError = err
        }
        saveSettingsLocked()
    }

    public func snapshot(appVersion: String = "2.0.2") -> BackupData {
        let iso = ISO8601DateFormatter().string(from: Date())
        return BackupData(
            createdAt: iso,
            appVersion: appVersion,
            vehicles: repository.vehicles,
            fillUps: repository.fillUps,
            prefs: repository.prefs
        )
    }

    public func targets(onlyEnabled: Bool = true) -> ([any BackupTarget], [String]) {
        lock.lock()
        let cfg = config
        lock.unlock()

        var list: [any BackupTarget] = []
        var errors: [String] = []

        if let folder = cfg.folder, folder.enabled || !onlyEnabled {
            list.append(LocalFolderTarget(destination: folder))
        }
        if let webdav = cfg.webdav, webdav.enabled || !onlyEnabled {
            let pw = secrets.get(SecretKeys.webDavPassword) ?? ""
            do {
                let target = try WebDavTarget(
                    folderUrl: webdav.url,
                    username: webdav.username,
                    password: pw,
                    pinnedSha256: webdav.pinnedSha256,
                    label: webdav.host
                )
                list.append(target)
            } catch {
                errors.append("\(webdav.host): \(error.localizedDescription)")
            }
        }
        return (list, errors)
    }

    public func backupNow(auto: Bool = false) async -> BackupEngine.Outcome {
        let (cfg, st) = currentState()

        let (activeTargets, targetErrors) = targets(onlyEnabled: true)
        if !targetErrors.isEmpty && activeTargets.isEmpty {
            let errOutcome = BackupEngine.Outcome(
                hash: "",
                skippedUnchanged: false,
                fileName: nil,
                results: targetErrors.map { BackupEngine.TargetResult(label: "Backup", error: $0) }
            )
            recordOutcome(errOutcome)
            return errOutcome
        }

        let outcome = await engine.run(
            data: snapshot(),
            targets: activeTargets,
            keep: cfg.keep,
            force: !auto,
            lastHash: st.lastHash
        )
        recordOutcome(outcome)
        return outcome
    }

    /// Runs an automatic backup if scheduled and due (called on app launch / foreground).
    public func runScheduledIfDue() async {
        let (cfg, st) = currentState()

        guard cfg.hasDestination, let hours = cfg.interval.hours else { return }
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)
        let last = [st.lastCheckedAt, st.lastSuccessAt].compactMap { $0 }.max() ?? 0
        if nowMillis - last >= hours * 3_600_000 {
            _ = await backupNow(auto: true)
        }
    }

    // MARK: - WebDAV setup

    public func hasSavedPassword() -> Bool {
        secrets.get(SecretKeys.webDavPassword) != nil
    }

    public func saveWebDav(url: String, username: String, password: String?, pinnedSha256: String?, enabled: Bool = true) {
        if let password = password, !password.isEmpty {
            secrets.put(SecretKeys.webDavPassword, value: password)
        }
        updateConfig { cfg in
            cfg.webdav = WebDavDestination(
                url: url.trimmingCharacters(in: .whitespacesAndNewlines),
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                pinnedSha256: pinnedSha256,
                enabled: enabled
            )
        }
    }

    public func removeWebDav() {
        secrets.put(SecretKeys.webDavPassword, value: nil)
        updateConfig { cfg in cfg.webdav = nil }
    }

    public func testWebDav(url: String, username: String, password: String?, pinnedSha256: String?) async throws -> Int {
        let pw = (password?.isEmpty == false ? password : nil) ?? secrets.get(SecretKeys.webDavPassword) ?? ""
        let target = try WebDavTarget(
            folderUrl: url.trimmingCharacters(in: .whitespacesAndNewlines),
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: pw,
            pinnedSha256: pinnedSha256,
            label: "server"
        )
        return try await target.test()
    }

    public func inspectCertificate(url: String) async throws -> ServerCertificate {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: trimmed), let host = parsed.host, !host.isEmpty else {
            throw BackupError.message("That isn't a valid address.")
        }
        let port = parsed.port ?? 443
        return try await WebDavTls.fetchCertificate(host: host, port: port)
    }

    // MARK: - Restore & Undo

    public func listBackups() async -> (candidates: [BackupCandidate], problems: [String]) {
        let (allTargets, setupErrors) = targets(onlyEnabled: false)
        var found: [BackupCandidate] = []
        var problems = setupErrors
        for target in allTargets {
            do {
                let items = try await target.list()
                for f in items {
                    found.append(BackupCandidate(target: target, file: f))
                }
            } catch {
                problems.append("\(target.label): \(error.localizedDescription)")
            }
        }
        found.sort { $0.file.name > $1.file.name }
        return (found, problems)
    }

    public func readCandidate(_ candidate: BackupCandidate) async throws -> BackupData {
        let data = try await candidate.target.read(name: candidate.file.name)
        guard let text = String(data: data, encoding: .utf8) else {
            throw BackupFormatError.invalid("That backup file couldn't be read as text.")
        }
        return try BackupFormat.decode(text)
    }

    public func hasUndoRestore() -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(at: safetyDir, includingPropertiesForKeys: nil)) ?? []
        return files.contains { $0.pathExtension == "json" }
    }

    /// Restores a backup using Replace or Merge, saving a safety snapshot first for Undo.
    public func restore(_ data: BackupData, mode: RestoreMode = .replace, restoreSettings: Bool = true) throws {
        // Save pre-restore safety snapshot (keep last 3)
        try FileManager.default.createDirectory(at: safetyDir, withIntermediateDirectories: true)
        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        let safetyFile = safetyDir.appendingPathComponent("before-restore-\(stamp).json")
        let snapText = try BackupFormat.encode(snapshot())
        try Data(snapText.utf8).write(to: safetyFile, options: .atomic)
        let existingSnaps = ((try? FileManager.default.contentsOfDirectory(at: safetyDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in existingSnaps.dropFirst(3) {
            try? FileManager.default.removeItem(at: old)
        }

        switch mode {
        case .replace:
            repository.replaceAll(vehicles: data.vehicles, fillUps: data.fillUps)
        case .merge:
            _ = repository.mergeAll(vehicles: data.vehicles, fillUps: data.fillUps)
        }

        if restoreSettings, let p = data.prefs {
            repository.applyBackupPrefs(p)
        }
    }

    public func undoRestore() throws -> Bool {
        let snaps = ((try? FileManager.default.contentsOfDirectory(at: safetyDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        guard let latest = snaps.first else { return false }
        let text = try String(contentsOf: latest, encoding: .utf8)
        let data = try BackupFormat.decode(text)
        repository.replaceAll(vehicles: data.vehicles, fillUps: data.fillUps)
        if let p = data.prefs {
            repository.applyBackupPrefs(p)
        }
        try? FileManager.default.removeItem(at: latest)
        return true
    }
}
