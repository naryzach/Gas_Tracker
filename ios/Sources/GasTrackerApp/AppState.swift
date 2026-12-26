import Foundation
import SwiftUI
import Combine
import UIKit
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public enum AppDestination: Hashable, Sendable {
    case settings
    case units
    case appearance
    case choices
    case backup
    case backupServer
    case vehicleDetail(Int64)
    case vehicleEdit(Int64?) // nil = new vehicle
    case entryDetail(Int64)
    case entryEdit(Int64)

    var isEntryEdit: Bool {
        if case .entryEdit = self { return true }
        return false
    }

    /// Pages with something typed in, which a swipe must not throw away.
    var keepsInput: Bool {
        switch self {
        case .entryEdit, .vehicleEdit, .backupServer: return true
        default: return false
        }
    }
}

public enum WebDavTestUi: Equatable {
    case idle
    case testing
    case ok(backupsFound: Int)
    case failed(String)
    case askTrust(certificate: ServerCertificate, changed: Bool)
}

public struct WebDavFormState: Equatable {
    public var url: String = ""
    public var username: String = ""
    public var password: String = ""
    public var pinnedSha256: String? = nil
    public var hasSavedPassword: Bool = false
    public var enabled: Bool = true
    public var exists: Bool = false
}

public enum RestoreUiState {
    case loading
    case choose(candidates: [BackupCandidate], problems: [String])
    case confirm(data: BackupData, source: String, mode: RestoreMode, restoreSettings: Bool)
    case working(String)
    case failed(String)
}

@MainActor
public final class AppState: ObservableObject {
    public let repository: GasTrackerRepository
    public let backupManager: BackupManager

    @Published public var selectedRoute: MainRoute = .add
    @Published public var navPath: [AppDestination] = [] {
        didSet {
            // Also when the page was left with a swipe.
            if editing != nil, !navPath.contains(where: \.isEntryEdit) { cancelEdit() }
        }
    }

    @Published public var form: AddForm = AddForm()
    @Published public var showFormErrors: Bool = false
    /// Counts the attempts to save an incomplete form, so that the page can show what is missing.
    @Published public private(set) var failedSaves = 0
    /// The fill-up that is being changed.
    @Published public private(set) var editing: EditedFillUp? = nil
    @Published public var toast: ToastMessage? = nil
    /// The data could not be read or saved. Shown as an alert.
    @Published public var problem: DataFile.Problem? = nil

    // Backup UI state
    @Published public var backupBusy: Bool = false
    @Published public var canUndoRestore: Bool = false
    @Published public var webDavForm: WebDavFormState = WebDavFormState()
    @Published public var webDavTest: WebDavTestUi = .idle
    @Published public var restoreState: RestoreUiState? = nil

    private var toastTask: Task<Void, Never>? = nil
    private var webDavTask: Task<Void, Never>? = nil
    private var restoreTask: Task<Void, Never>? = nil
    /// What was typed on the Add page before a fill-up was opened for editing.
    private var addForm: AddForm? = nil
    private var dateWasChosen = false
    private var kept: Derived? = nil
    private var evaluated: Evaluated? = nil

    public init(
        repository: GasTrackerRepository = GasTrackerRepository(baseDirectory: GasTrackerRepository.defaultLocation(), saveDelay: 0.3),
        secrets: any SecretStore = KeychainSecretStore()
    ) {
        self.repository = repository
        self.backupManager = BackupManager(repository: repository, secrets: secrets)
        self.canUndoRestore = backupManager.hasUndoRestore()
        if let first = repository.selectedVehicleId ?? repository.vehicles.first?.id {
            self.form.vehicleId = first
        }
        repository.onProblem { [weak self] problem in self?.problem = problem }
    }

    // MARK: - App life cycle

    public func becameActive() {
        // The app can stay in memory for days.
        let today = AddForm.todayString()
        if !dateWasChosen {
            if editing == nil {
                if form.date != today { form.date = today }
            } else {
                addForm?.date = today
            }
        }
        refresh()
        backUpIfDue()
    }

    public func leftScreen() {
        repository.flush()
    }

    private func backUpIfDue() {
        guard !backupBusy, backupManager.isDue() else { return }
        Task {
            await keepingAwake("Backup") { [backupManager] in await backupManager.runScheduledIfDue() }
            refresh()
        }
    }

    /// Goes on for a while when the app is left before the work is done.
    private func keepingAwake<T>(_ name: String, _ work: @escaping @Sendable () async -> T) async -> T {
        let task = Task.detached(priority: .userInitiated) { await work() }
        let more = UIApplication.shared.beginBackgroundTask(withName: name) { task.cancel() }
        defer { if more != .invalid { UIApplication.shared.endBackgroundTask(more) } }
        return await task.value
    }

    // MARK: - Derived Data

    public var vehicles: [Vehicle] { repository.vehicles }
    public var fillUps: [FillUp] { repository.fillUps }
    public var prefs: AppPrefs { repository.prefs }
    public var backupConfig: BackupConfig { backupManager.config }
    public var backupStatus: BackupStatus { backupManager.status }

    public var formatter: GasFormatter {
        GasFormatter(units: prefs.units, currency: prefs.currency, locale: .current)
    }

    public var backupHealth: BackupHealth {
        BackupHealth.of(
            config: backupConfig,
            status: backupStatus,
            nowMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
    }

    /// What the lists show for all fill-ups. It is worked out once after each change, not for every row.
    public struct Derived {
        let revision: Int
        public let vehicleById: [Int64: Vehicle]
        public let electricIds: Set<Int64>
        public let mpg: [Int64: Double]
        public let outliers: [Int64: OutlierHint]
        /// Newest first.
        public let newest: [FillUp]
        public let stats: [Int64: Stats]
        public let latestOdometer: [Int64: Double]
        /// What the search looks through.
        public let searchText: [Int64: String]
    }

    public var derived: Derived {
        let revision = repository.revision
        if let kept, kept.revision == revision { return kept }
        let now = repository.snapshot()
        let formatter = GasFormatter(units: now.prefs.units, currency: now.prefs.currency, locale: .current)
        let vehicleById = Dictionary(now.vehicles.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let byVehicle = Dictionary(grouping: now.fillUps, by: \.vehicleId)
        var latestOdometer: [Int64: Double] = [:]
        for vehicle in now.vehicles {
            let last = AddFormLogic.previousOdometer(vehicle: vehicle, fillUps: byVehicle[vehicle.id] ?? [], date: "9999-12-31")
            if let last { latestOdometer[vehicle.id] = last }
        }
        let new = Derived(
            revision: revision,
            vehicleById: vehicleById,
            electricIds: Set(now.vehicles.filter(\.isElectric).map(\.id)),
            mpg: Efficiency.mpgByFillUp(now.fillUps),
            outliers: Outliers.checkAll(all: now.fillUps, vehicles: now.vehicles),
            newest: now.fillUps.sorted { a, b in a.date != b.date ? a.date > b.date : a.id > b.id },
            stats: byVehicle.mapValues { Stats.compute(for: $0) },
            latestOdometer: latestOdometer,
            searchText: Dictionary(
                now.fillUps.map { ($0.id, HistorySearch.haystack(fillUp: $0, vehicle: vehicleById[$0.vehicleId], formatter: formatter)) },
                uniquingKeysWith: { first, _ in first }
            )
        )
        kept = new
        return new
    }

    public func refresh() {
        canUndoRestore = backupManager.hasUndoRestore()
        objectWillChange.send()
    }

    // MARK: - Navigation

    public func goTop(_ route: MainRoute) {
        navPath.removeAll()
        selectedRoute = route
    }

    public func push(_ destination: AppDestination) {
        navPath.append(destination)
    }

    public func pop() {
        if !navPath.isEmpty {
            navPath.removeLast()
        }
    }

    /// Leaves a page, but only while it is still the one on top.
    public func pop(_ destination: AppDestination) {
        if navPath.last == destination { navPath.removeLast() }
    }

    // MARK: - Add / Edit Form

    public func effectiveVehicle() -> Vehicle? {
        if let v = vehicles.first(where: { $0.id == form.vehicleId }) { return v }
        if let v = vehicles.first(where: { $0.id == prefs.lastVehicleId }) { return v }
        if let latest = fillUps.max(by: { a, b in a.date != b.date ? a.date < b.date : a.id < b.id }),
           let v = vehicles.first(where: { $0.id == latest.vehicleId }) {
            return v
        }
        return vehicles.first
    }

    public func defaultDistanceMode() -> DistanceMode {
        prefs.odometerByDefault ? .odometer : .trip
    }

    public func selectFormVehicle(id: Int64) {
        let before = effectiveVehicle()?.powertrain
        let after = vehicles.first(where: { $0.id == id })?.powertrain
        let sameKind = (before == nil || after == nil || before == after)
        form.vehicleId = id
        if !sameKind {
            form.grade = nil
            form.rating = nil
            form.station = ""
        }
        if editing == nil { repository.selectVehicle(id: id) }
        refresh()
    }

    public func fillUpsExcludingEditing() -> [FillUp] {
        guard let id = editing?.fillUp.id else { return fillUps }
        return fillUps.filter { $0.id != id }
    }

    private struct Evaluated {
        let revision: Int
        let form: AddForm
        let editing: EditedFillUp?
        let result: FormEvaluation
    }

    public func evaluateForm() -> FormEvaluation {
        let revision = repository.revision
        if let evaluated, evaluated.revision == revision, evaluated.form == form, evaluated.editing == editing {
            return evaluated.result
        }
        let result = AddFormLogic.evaluate(
            form: form,
            vehicle: effectiveVehicle(),
            fillUps: fillUpsExcludingEditing(),
            units: prefs.units,
            defaultMode: defaultDistanceMode(),
            original: editing
        )
        evaluated = Evaluated(revision: revision, form: form, editing: editing, result: result)
        return result
    }

    public func chooseDate(_ date: Date) {
        form.date = CalendarDay.text(from: date)
        if editing == nil { dateWasChosen = form.date != AddForm.todayString() }
    }

    public func startEdit(fillUpId: Int64) {
        guard editing == nil, let f = fillUps.first(where: { $0.id == fillUpId }) else { return }
        let opened = EditedFillUp(
            fillUp: f,
            electric: vehicles.first(where: { $0.id == f.vehicleId })?.isElectric == true,
            units: prefs.units
        )
        addForm = form
        editing = opened
        form = opened.form
        showFormErrors = false
        push(.entryEdit(fillUpId))
    }

    /// Whether leaving the edit page would throw something away.
    public var hasUnsavedEdit: Bool {
        guard let opened = editing?.form else { return false }
        var now = form
        now.detailsOpen = opened.detailsOpen
        return now != opened
    }

    public func cancelEdit() {
        guard editing != nil else { return }
        editing = nil
        form = addForm ?? AddForm(vehicleId: vehicles.first?.id ?? 0)
        addForm = nil
        showFormErrors = false
    }

    public func saveFillUp() {
        let vehicle = effectiveVehicle()
        let eval = evaluateForm()
        guard let readyFillUp = eval.fillUp else {
            showFormErrors = true
            failedSaves += 1
            return
        }
        closeKeyboard()

        if let opened = editing {
            var updated = readyFillUp
            updated.id = opened.fillUp.id
            repository.updateFillUp(updated)
            cancelEdit()
            pop(.entryEdit(updated.id))
            showToast("Saved changes")
            refresh()
            return
        }

        let fmt = formatter
        let newId = repository.addFillUp(readyFillUp)
        var parts = [fmt.money(readyFillUp.cost)]
        if let mpg = eval.mpg {
            parts.append(fmt.efficiencyFull(canonical: mpg, powertrain: vehicle?.powertrain ?? .gas))
        }
        showToast("Saved · " + parts.joined(separator: " · "), undo: .deleteAddedFillUp(newId))
        form = AddForm(
            vehicleId: readyFillUp.vehicleId,
            distanceMode: form.distanceMode,
            detailsOpen: form.detailsOpen
        )
        dateWasChosen = false
        showFormErrors = false
        refresh()
    }

    public func closeKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: - Toast & Undo

    public func showToast(_ message: String, undo: ToastMessage.UndoKind? = nil) {
        toastTask?.cancel()
        let next = ToastMessage(message, undo: undo)
        toast = next
        UIAccessibility.post(notification: .announcement, argument: message)
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            if self?.toast?.id == next.id {
                self?.toast = nil
            }
        }
    }

    public func performUndo() {
        guard let action = toast?.undoAction else { return }
        dismissToast()
        switch action {
        case .deleteAddedFillUp(let id):
            repository.deleteFillUp(id: id)
        case .restoreDeletedFillUp(let fillUp):
            repository.restoreFillUp(fillUp)
        }
        refresh()
    }

    public func dismissToast() {
        toastTask?.cancel()
        toast = nil
    }

    // MARK: - Vehicle & Fill-Up CRUD

    @discardableResult
    public func saveVehicle(_ vehicle: Vehicle) -> Int64 {
        let id: Int64
        if vehicle.id == 0 {
            id = repository.addVehicle(vehicle)
            selectFormVehicle(id: id)
        } else {
            repository.updateVehicle(vehicle)
            id = vehicle.id
        }
        refresh()
        return id
    }

    public func deleteVehicle(id: Int64) {
        repository.deleteVehicle(id: id)
        if form.vehicleId == id {
            form.vehicleId = vehicles.first?.id ?? 0
        }
        refresh()
    }

    public func updateFillUp(_ fillUp: FillUp) {
        repository.updateFillUp(fillUp)
        refresh()
    }

    /// Reads a CSV file, also one that an older spreadsheet program has written.
    public func importCsv(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .windowsCP1252)
        else {
            showToast("Couldn't read that file")
            return
        }
        let outcome = repository.importCsv(text)
        refresh()
        switch (outcome.imported, outcome.skipped) {
        case (0, 0):
            showToast("No fill-ups were found in that file. Its dates have to look like 2026-03-01.")
        case (0, let skipped):
            showToast("Nothing new was imported. \(skipped) row" + (skipped == 1 ? " is" : "s are") + " here already or can't be read.")
        case (let imported, let skipped):
            let suffix = skipped > 0 ? " (skipped \(skipped))" : ""
            showToast("Imported \(imported) fill-up" + (imported == 1 ? "" : "s") + suffix)
        }
    }

    public func exportCsv() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gas_tracker_\(AddForm.todayString()).csv")
        try Data(repository.exportCsv().utf8).write(to: url, options: .atomic)
        return url
    }

    public func deleteFillUp(id: Int64) {
        let deleted = fillUps.first(where: { $0.id == id })
        repository.deleteFillUp(id: id)
        if let deleted = deleted {
            showToast("Deleted fill-up", undo: .restoreDeletedFillUp(deleted))
        }
        refresh()
    }

    public func deleteAllFillUps() {
        repository.deleteAllFillUps()
        showToast("All fill-ups deleted")
        refresh()
    }

    // MARK: - Preferences & Choices

    public func setThemeMode(_ mode: ThemeMode) {
        repository.updatePrefs { $0.themeMode = mode }
        refresh()
    }

    public func setPalette(_ palette: PaletteId) {
        repository.updatePrefs { $0.palette = palette; $0.wallpaperColors = false }
        refresh()
    }

    public func setUnits(_ units: UnitSettings) {
        repository.updateUnitSettings(units)
        refresh()
    }

    public func setCurrency(_ code: String) {
        repository.updateCurrency(CurrencySetting(code: code))
        refresh()
    }

    public func setOpenDetailsByDefault(_ on: Bool) {
        repository.updatePrefs { $0.openDetailsByDefault = on }
        refresh()
    }

    public func setOdometerByDefault(_ on: Bool) {
        repository.updatePrefs { $0.odometerByDefault = on }
        refresh()
    }

    public func addChoice(power: Powertrain, kind: OptionKind, text: String, selectInForm: Bool = false) {
        guard let cleaned = ChoiceLists.clean(text) else { return }
        let before = prefs.choices.of(power, kind).count
        repository.updatePrefs { $0.choices = $0.choices.added(power, kind, text: cleaned) }
        if selectInForm {
            let shown = prefs.choices.of(power, kind).first { $0.caseInsensitiveCompare(cleaned) == .orderedSame } ?? cleaned
            switch kind {
            case .grade: form.grade = shown
            case .rating: form.rating = shown
            case .station: form.station = shown
            }
        } else if prefs.choices.of(power, kind).count == before {
            showToast(before >= ChoiceLists.maxItems ? "This list is full. Remove something first." : "\(cleaned) is already in the list.")
        }
        refresh()
    }

    public func removeChoice(power: Powertrain, kind: OptionKind, item: String) {
        repository.updatePrefs { $0.choices = $0.choices.removed(power, kind, item: item) }
        refresh()
    }

    public func resetChoices(power: Powertrain, kind: OptionKind) {
        repository.updatePrefs { $0.choices = $0.choices.reset(power, kind) }
        refresh()
    }

    // MARK: - Backup Actions

    public func backupNow() {
        guard !backupBusy else { return }
        backupBusy = true
        Task {
            let outcome = await keepingAwake("Backup") { [backupManager] in await backupManager.backupNow(auto: false) }
            backupBusy = false
            refresh()
            if !outcome.attempted {
                showToast("Choose where to back up first.")
            } else if outcome.ok {
                showToast("Backed up to " + outcome.results.map(\.label).joined(separator: " and "))
            } else {
                showToast("Backup problem: " + (outcome.errorSummary ?? "unknown error"))
            }
        }
    }

    public func setBackupInterval(_ interval: BackupInterval) {
        backupManager.updateConfig { $0.interval = interval }
        refresh()
    }

    public func setBackupKeep(_ keep: Int) {
        backupManager.updateConfig { $0.keep = keep }
        refresh()
    }

    public func setBackupWifiOnly(_ on: Bool) {
        backupManager.updateConfig { $0.wifiOnly = on }
        refresh()
    }

    public func chooseBackupFolder(url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            showToast("That folder can't be used. Choose another one.")
            return
        }
        let label = url.lastPathComponent.isEmpty ? "Backup folder" : url.lastPathComponent
        backupManager.updateConfig {
            $0.folder = FolderDestination(path: url.path, label: label, bookmarkData: bookmark, enabled: true)
        }
        refresh()
    }

    public func setFolderBackupEnabled(_ on: Bool) {
        backupManager.updateConfig { $0.folder?.enabled = on }
        refresh()
    }

    public func removeFolderBackup() {
        backupManager.updateConfig { $0.folder = nil }
        refresh()
    }

    public func setWebDavEnabled(_ on: Bool) {
        backupManager.updateConfig { $0.webdav?.enabled = on }
        refresh()
    }

    public func loadWebDavForm() {
        if let saved = backupConfig.webdav {
            webDavForm = WebDavFormState(
                url: saved.url,
                username: saved.username,
                password: "",
                pinnedSha256: saved.pinnedSha256,
                hasSavedPassword: backupManager.hasSavedPassword(url: saved.url, username: saved.username),
                enabled: saved.enabled,
                exists: true
            )
        } else {
            webDavForm = WebDavFormState()
        }
        stopWebDavTest()
    }

    /// For every change of the server page: what was tested before doesn't count any more.
    public func changeWebDavForm(_ transform: (inout WebDavFormState) -> Void) {
        let before = webDavForm
        transform(&webDavForm)
        guard webDavForm != before else { return }
        if webDavForm.url != before.url || webDavForm.username != before.username {
            // The saved password is for that server and user only.
            webDavForm.hasSavedPassword = backupManager.hasSavedPassword(url: webDavForm.url, username: webDavForm.username)
        }
        stopWebDavTest()
    }

    public func stopWebDavTest() {
        webDavTask?.cancel()
        webDavTask = nil
        webDavTest = .idle
    }

    private func webDavProblem() -> String? {
        do {
            _ = try WebDavTarget.parse(webDavForm.url)
        } catch {
            return error.localizedDescription
        }
        if webDavForm.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter the username."
        }
        return nil
    }

    public func testWebDavConnection() {
        closeKeyboard()
        webDavTask?.cancel()
        if let problem = webDavProblem() {
            webDavTest = .failed(problem)
            return
        }
        webDavTest = .testing
        let f = webDavForm
        webDavTask = Task {
            let result = await Self.test(f, with: backupManager)
            // Something was changed in the meantime, or the page was left.
            guard !Task.isCancelled else { return }
            webDavTest = result
        }
    }

    private static func test(_ f: WebDavFormState, with manager: BackupManager) async -> WebDavTestUi {
        do {
            let found = try await manager.testWebDav(
                url: f.url,
                username: f.username,
                password: f.password.isEmpty ? nil : f.password,
                pinnedSha256: f.pinnedSha256
            )
            return .ok(backupsFound: found)
        } catch let error as BackupError where error.isCertificateNotTrusted {
            do {
                let certificate = try await manager.inspectCertificate(url: f.url)
                return .askTrust(certificate: certificate, changed: f.pinnedSha256 != nil)
            } catch {
                return .failed(error.localizedDescription)
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    public func trustInspectedCertificate(_ cert: ServerCertificate) {
        webDavForm.pinnedSha256 = cert.sha256
        testWebDavConnection()
    }

    public func forgetPinnedCertificate() {
        changeWebDavForm { $0.pinnedSha256 = nil }
    }

    public func saveWebDavServer(onSaved: () -> Void) {
        closeKeyboard()
        if let problem = webDavProblem() {
            webDavTest = .failed(problem)
            return
        }
        do {
            try backupManager.saveWebDav(
                url: webDavForm.url,
                username: webDavForm.username,
                password: webDavForm.password.isEmpty ? nil : webDavForm.password,
                pinnedSha256: webDavForm.pinnedSha256,
                enabled: webDavForm.enabled
            )
        } catch {
            webDavTest = .failed(error.localizedDescription)
            return
        }
        stopWebDavTest()
        webDavForm.password = ""
        refresh()
        onSaved()
        showToast("Server saved")
    }

    public func removeWebDavServer(onDone: () -> Void = {}) {
        backupManager.removeWebDav()
        refresh()
        onDone()
    }

    // MARK: - Restore Flow

    public func closeRestore() {
        restoreTask?.cancel()
        restoreTask = nil
        restoreState = nil
    }

    public func startRestoreFromDestinations() {
        restoreTask?.cancel()
        restoreState = .loading
        restoreTask = Task {
            let (candidates, problems) = await backupManager.listBackups()
            guard !Task.isCancelled else { return }
            restoreState = .choose(candidates: candidates, problems: problems)
        }
    }

    public func pickRestoreCandidate(_ candidate: BackupCandidate) {
        let source = "\(BackupText.fileTitle(candidate.file.name)) · \(candidate.target.label)"
        readBackup(source) { [backupManager] in try await backupManager.readCandidate(candidate) }
    }

    public func pickRestoreFile(url: URL) {
        readBackup(url.lastPathComponent) {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            return try BackupManager.decode(try Data(contentsOf: url))
        }
    }

    private func readBackup(_ source: String, _ read: @escaping @Sendable () async throws -> BackupData) {
        restoreTask?.cancel()
        restoreState = .working("Reading the backup…")
        restoreTask = Task {
            let next: RestoreUiState
            do {
                let data = try await Task.detached(priority: .userInitiated) { try await read() }.value
                next = .confirm(data: data, source: source, mode: .replace, restoreSettings: true)
            } catch {
                next = .failed(error.localizedDescription)
            }
            guard !Task.isCancelled else { return }
            restoreState = next
        }
    }

    public func confirmRestore() {
        guard case .confirm(let data, _, let mode, let restoreSettings) = restoreState else { return }
        restoreState = .working("Restoring…")
        do {
            try backupManager.restore(data, mode: mode, restoreSettings: restoreSettings)
            restoreState = nil
            forgetFormVehicle()
            let verb = mode == .replace ? "Restored" : "Merged"
            showToast("\(verb) \(Self.count(data.fillUps.count, "fill-up")) and \(Self.count(data.vehicles.count, "vehicle"))")
        } catch {
            restoreState = .failed("The restore didn't complete: \(error.localizedDescription)")
        }
    }

    nonisolated public static func count(_ n: Int, _ thing: String) -> String { "\(n) \(thing)" + (n == 1 ? "" : "s") }

    /// After a restore the numbers of the vehicles mean other vehicles.
    private func forgetFormVehicle() {
        form.vehicleId = repository.selectedVehicleId ?? vehicles.first?.id ?? 0
        form.grade = nil
        form.rating = nil
        refresh()
    }

    public func undoLastRestore() {
        do {
            let ok = try backupManager.undoRestore()
            forgetFormVehicle()
            showToast(ok ? "Put back what was here before the restore" : "Nothing to undo")
        } catch {
            showToast("Couldn't undo restore: \(error.localizedDescription)")
        }
    }
}
