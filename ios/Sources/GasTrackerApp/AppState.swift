import Foundation
import SwiftUI
import Combine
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
    @Published public var navPath: [AppDestination] = []

    @Published public var form: AddForm = AddForm()
    @Published public var showFormErrors: Bool = false
    @Published public var editingFillUpId: Int64? = nil
    @Published public var toast: ToastMessage? = nil

    // Backup UI state
    @Published public var backupBusy: Bool = false
    @Published public var canUndoRestore: Bool = false
    @Published public var webDavForm: WebDavFormState = WebDavFormState()
    @Published public var webDavTest: WebDavTestUi = .idle
    @Published public var restoreState: RestoreUiState? = nil

    private var toastTask: Task<Void, Never>? = nil

    public init(
        repository: GasTrackerRepository = GasTrackerRepository(baseDirectory: GasTrackerRepository.defaultLocation()),
        secrets: any SecretStore = KeychainSecretStore()
    ) {
        self.repository = repository
        self.backupManager = BackupManager(repository: repository, secrets: secrets)
        self.canUndoRestore = backupManager.hasUndoRestore()
        if let first = repository.selectedVehicleId ?? repository.vehicles.first?.id {
            self.form.vehicleId = first
        }
        Task { [weak self] in
            await self?.backupManager.runScheduledIfDue()
            self?.refresh()
        }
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
        repository.selectVehicle(id: id)
        refresh()
    }

    public func fillUpsExcludingEditing() -> [FillUp] {
        guard let eid = editingFillUpId else { return fillUps }
        return fillUps.filter { $0.id != eid }
    }

    public func evaluateForm() -> FormEvaluation {
        AddFormLogic.evaluate(
            form: form,
            vehicle: effectiveVehicle(),
            fillUps: fillUpsExcludingEditing(),
            units: prefs.units,
            defaultMode: defaultDistanceMode()
        )
    }

    public func startEdit(fillUpId: Int64) {
        guard let f = fillUps.first(where: { $0.id == fillUpId }) else { return }
        let units = prefs.units
        let electric = vehicles.first(where: { $0.id == f.vehicleId })?.isElectric == true
        editingFillUpId = f.id
        form = AddForm(
            vehicleId: f.vehicleId,
            date: f.date,
            volume: GasFormatter.inputString(electric ? f.gallons : UnitsConverter.volumeOf(gallons: f.gallons, unit: units.volume), decimals: 3),
            price: GasFormatter.inputString(electric ? f.pricePerGallon : UnitsConverter.priceOf(pricePerGallon: f.pricePerGallon, unit: units.volume), decimals: 3),
            distanceMode: f.odometerMiles != nil ? .odometer : .trip,
            trip: GasFormatter.inputString(UnitsConverter.distanceOf(miles: f.tripMiles, unit: units.distance), decimals: 1),
            odometer: f.odometerMiles.map { GasFormatter.inputString(UnitsConverter.distanceOf(miles: $0, unit: units.distance), decimals: 1) } ?? "",
            fullTank: f.fullTank,
            missedPrevious: f.skippedPrevious,
            station: f.station ?? "",
            grade: f.grade,
            rating: f.rating,
            notes: f.notes ?? "",
            detailsOpen: f.station != nil || f.grade != nil || f.rating != nil || f.notes != nil || f.skippedPrevious
        )
        showFormErrors = false
        push(.entryEdit(fillUpId))
    }

    public func cancelEdit() {
        guard editingFillUpId != nil else { return }
        editingFillUpId = nil
        form = AddForm(vehicleId: effectiveVehicle()?.id ?? 0)
        showFormErrors = false
    }

    public func saveFillUp(onEditDone: (() -> Void)? = nil) {
        let vehicle = effectiveVehicle()
        let eval = AddFormLogic.evaluate(
            form: form,
            vehicle: vehicle,
            fillUps: fillUpsExcludingEditing(),
            units: prefs.units,
            defaultMode: defaultDistanceMode()
        )
        guard let readyFillUp = eval.fillUp else {
            showFormErrors = true
            return
        }

        let fmt = formatter
        if let editingId = editingFillUpId {
            var updated = readyFillUp
            updated.id = editingId
            repository.updateFillUp(updated)
            editingFillUpId = nil
            form = AddForm(vehicleId: updated.vehicleId)
            showFormErrors = false
            showToast("Saved changes")
            refresh()
            onEditDone?()
            return
        }

        let newId = repository.addFillUp(readyFillUp)
        // Auto-remember typed station in saved stations if user uses custom stations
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
        showFormErrors = false
        refresh()
    }

    // MARK: - Toast & Undo

    public func showToast(_ message: String, undo: ToastMessage.UndoKind? = nil) {
        toastTask?.cancel()
        let next = ToastMessage(message, undo: undo)
        toast = next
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
        toastTask?.cancel()
        toast = nil
        switch action {
        case .deleteAddedFillUp(let id):
            repository.deleteFillUp(id: id)
        case .restoreDeletedFillUp(let fillUp):
            _ = repository.restoreFillUp(fillUp)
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
        repository.updatePrefs { $0.choices = $0.choices.added(power, kind, text: cleaned) }
        if selectInForm {
            let shown = prefs.choices.of(power, kind).first { $0.caseInsensitiveCompare(cleaned) == .orderedSame } ?? cleaned
            switch kind {
            case .grade: form.grade = shown
            case .rating: form.rating = shown
            case .station: form.station = shown
            }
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
            let outcome = await backupManager.backupNow(auto: false)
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
        let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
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
                hasSavedPassword: backupManager.hasSavedPassword(),
                enabled: saved.enabled,
                exists: true
            )
        } else {
            webDavForm = WebDavFormState()
        }
        webDavTest = .idle
    }

    private func webDavAddressProblem() -> String? {
        let trimmed = webDavForm.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Enter the server's folder address." }
        if !trimmed.lowercased().hasPrefix("https://") {
            return "The address must start with https:// so your password is protected."
        }
        if webDavForm.username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter the username."
        }
        return nil
    }

    public func testWebDavConnection() {
        if let problem = webDavAddressProblem() {
            webDavTest = .failed(problem)
            return
        }
        webDavTest = .testing
        let f = webDavForm
        Task {
            do {
                let found = try await backupManager.testWebDav(
                    url: f.url,
                    username: f.username,
                    password: f.password.isEmpty ? nil : f.password,
                    pinnedSha256: f.pinnedSha256
                )
                webDavTest = .ok(backupsFound: found)
            } catch let err as BackupError where err.isCertificateNotTrusted {
                do {
                    let cert = try await backupManager.inspectCertificate(url: f.url)
                    webDavTest = .askTrust(certificate: cert, changed: f.pinnedSha256 != nil)
                } catch {
                    webDavTest = .failed(error.localizedDescription)
                }
            } catch {
                webDavTest = .failed(error.localizedDescription)
            }
        }
    }

    public func trustInspectedCertificate(_ cert: ServerCertificate) {
        webDavForm.pinnedSha256 = cert.sha256
        testWebDavConnection()
    }

    public func forgetPinnedCertificate() {
        webDavForm.pinnedSha256 = nil
        webDavTest = .idle
    }

    public func saveWebDavServer(onSaved: () -> Void) {
        if let problem = webDavAddressProblem() {
            webDavTest = .failed(problem)
            return
        }
        backupManager.saveWebDav(
            url: webDavForm.url,
            username: webDavForm.username,
            password: webDavForm.password.isEmpty ? nil : webDavForm.password,
            pinnedSha256: webDavForm.pinnedSha256,
            enabled: true
        )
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

    public func startRestoreFromDestinations() {
        restoreState = .loading
        Task {
            let (candidates, problems) = await backupManager.listBackups()
            restoreState = .choose(candidates: candidates, problems: problems)
        }
    }

    public func pickRestoreCandidate(_ candidate: BackupCandidate) {
        restoreState = .working("Reading the backup…")
        Task {
            do {
                let data = try await backupManager.readCandidate(candidate)
                let src = "\(BackupText.fileTitle(candidate.file.name)) · \(candidate.target.label)"
                restoreState = .confirm(data: data, source: src, mode: .replace, restoreSettings: true)
            } catch {
                restoreState = .failed(error.localizedDescription)
            }
        }
    }

    public func pickRestoreFile(url: URL) {
        restoreState = .working("Reading the backup…")
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let data = try BackupFormat.decode(text)
            restoreState = .confirm(data: data, source: url.lastPathComponent, mode: .replace, restoreSettings: true)
        } catch {
            restoreState = .failed(error.localizedDescription)
        }
    }

    public func confirmRestore() {
        guard case .confirm(let data, _, let mode, let restoreSettings) = restoreState else { return }
        restoreState = .working("Restoring…")
        do {
            try backupManager.restore(data, mode: mode, restoreSettings: restoreSettings)
            restoreState = nil
            refresh()
            let verb = mode == .replace ? "Restored" : "Merged"
            showToast("\(verb) \(data.fillUps.count) fill-ups and \(data.vehicles.count) vehicles")
        } catch {
            restoreState = .failed("The restore didn't complete: \(error.localizedDescription)")
        }
    }

    public func undoLastRestore() {
        do {
            let ok = try backupManager.undoRestore()
            refresh()
            showToast(ok ? "Put back what was here before the restore" : "Nothing to undo")
        } catch {
            showToast("Couldn't undo restore: \(error.localizedDescription)")
        }
    }
}
