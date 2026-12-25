import SwiftUI
import UniformTypeIdentifiers
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

private let keepChoices = [5, 10, 20, 50]

public struct BackupView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var showFolderPicker = false
    @State private var showRestoreFilePicker = false
    @State private var confirmRemoveFolder = false
    @State private var confirmRemoveServer = false

    public init() {}

    public var body: some View {
        let config = state.backupConfig
        let status = state.backupStatus
        let health = state.backupHealth

        VStack(spacing: 0) {
            SettingsHeader("Backup") { state.pop() }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        statusCard(health: health, status: status)

                        PrimaryButton(
                            text: state.backupBusy ? "Backing up…" : "Back up now",
                            icon: "arrow.up.circle.fill",
                            enabled: config.hasDestination && !state.backupBusy
                        ) {
                            state.backupNow()
                        }

                        CapsLabel("Where to back up")
                            .padding(.top, 10)

                        destinationCard(
                            icon: "folder.fill",
                            setUpTitle: "A folder",
                            setUpBody: "On this iPhone, or in iCloud Drive, Google Drive, OneDrive or Dropbox",
                            name: config.folder?.label,
                            enabled: config.folder?.enabled == true,
                            changeLabel: "Choose another folder",
                            onToggle: { state.setFolderBackupEnabled($0) },
                            onSetUp: { showFolderPicker = true },
                            onChange: { showFolderPicker = true },
                            onRemove: { confirmRemoveFolder = true }
                        )

                        destinationCard(
                            icon: "server.rack",
                            setUpTitle: "A NAS or home server",
                            setUpBody: "Synology, QNAP, Nextcloud and others, using WebDAV",
                            name: config.webdav?.displayName,
                            enabled: config.webdav?.enabled == true,
                            changeLabel: "Edit",
                            onToggle: { state.setWebDavEnabled($0) },
                            onSetUp: { state.push(.backupServer) },
                            onChange: { state.push(.backupServer) },
                            onRemove: { confirmRemoveServer = true }
                        )

                        CapsLabel("Automatic backups")
                            .padding(.top, 10)

                        GasSegmented(
                            options: BackupInterval.allCases.map(\.label),
                            selected: BackupInterval.allCases.firstIndex(of: config.interval) ?? 0
                        ) { idx in
                            state.setBackupInterval(BackupInterval.allCases[idx])
                        }

                        Text(scheduleDescription(config: config))
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)

                        ToggleRow(
                            title: "Only on Wi-Fi",
                            subtitle: "Skip automatic backups on cellular data",
                            isOn: Binding(
                                get: { config.wifiOnly },
                                set: { state.setBackupWifiOnly($0) }
                            ),
                            flush: true
                        )

                        CapsLabel("Copies to keep at each place")
                            .padding(.top, 10)

                        GasSegmented(
                            options: keepChoices.map(String.init),
                            selected: keepChoices.firstIndex(of: config.keep) ?? 1
                        ) { idx in
                            state.setBackupKeep(keepChoices[idx])
                        }

                        Text("Older backups made by this app are deleted automatically. Other files in the folder are never touched.")
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                    }
                    .padding(.horizontal, ScreenPadding)

                    // Restore section
                    CapsLabel("Restore")
                        .padding(.leading, ScreenPadding + 4)
                        .padding(.top, 24)
                        .padding(.bottom, 8)
                    Hairline().padding(.leading, ScreenPadding + 4)

                    restoreActionRow(icon: "arrow.counterclockwise", title: "Restore from a backup") {
                        state.startRestoreFromDestinations()
                    }
                    restoreActionRow(icon: "doc.badge.arrow.up", title: "Restore from a file") {
                        showRestoreFilePicker = true
                    }
                    if state.canUndoRestore {
                        restoreActionRow(icon: "arrow.uturn.backward", title: "Undo the last restore") {
                            state.undoLastRestore()
                        }
                    }

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 15))
                            .foregroundColor(c.sub)
                            .padding(.top, 2)
                        Text("Backups are plain JSON files that anyone who can open that folder can read. Your server password is kept in Apple Keychain and is never included in a backup.")
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                    }
                    .padding(.horizontal, ScreenPadding + 4)
                    .padding(.top, 22)
                    .padding(.bottom, 36)
                }
            }
        }
        .background(c.bg)
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                state.chooseBackupFolder(url: url)
            }
        }
        .fileImporter(
            isPresented: $showRestoreFilePicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                state.pickRestoreFile(url: url)
            }
        }
        .alert("Stop backing up to this folder?", isPresented: $confirmRemoveFolder) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { state.removeFolderBackup() }
        } message: {
            Text("Backups already in the folder stay there. You can pick a folder again any time.")
        }
        .alert("Stop backing up to this server?", isPresented: $confirmRemoveServer) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { state.removeWebDavServer() }
        } message: {
            Text("Backups already on the server stay there, and the saved password is deleted from Keychain.")
        }
        .sheet(
            isPresented: Binding(
                get: { state.restoreState != nil },
                set: { if !$0 { state.restoreState = nil } }
            )
        ) {
            RestoreSheetView()
                .environmentObject(state)
                .environment(\.gasColors, c)
        }
    }

    private func scheduleDescription(config: BackupConfig) -> String {
        if config.interval == .off {
            return "Backups happen only when you tap Back up now."
        }
        if !config.hasDestination {
            return "Choose a place above and this will start."
        }
        let cadence = config.interval == .daily ? "day" : "week"
        return "About once a \(cadence) when you open the app. Nothing is uploaded if nothing changed."
    }

    private func statusCard(health: BackupHealth, status: BackupStatus) -> some View {
        let lastText = status.lastSuccessAt.map { BackupText.whenText(millis: $0) } ?? "None yet"
        return GasCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        CapsLabel("Last backup")
                        Text(lastText)
                            .font(GasType.headingFont)
                            .foregroundColor(c.ink)
                    }
                    Spacer()
                    switch health {
                    case .ok: GasPill("All good")
                    case .problem: GasPill("Needs attention", warn: true)
                    case .overdue: GasPill("Overdue", warn: true)
                    case .waiting: GasPill("Not yet", neutral: true)
                    case .notSetUp: GasPill("Not set up", neutral: true)
                    }
                }

                if let detail = healthDetail(health: health, status: status) {
                    Text(detail)
                        .font(GasType.smallFont)
                        .foregroundColor(c.sub)
                }

                if let err = status.lastError {
                    Text(err)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(c.warn)
                }
            }
        }
    }

    private func healthDetail(health: BackupHealth, status: BackupStatus) -> String? {
        switch health {
        case .notSetUp:
            return "Choose a folder or a server below, then tap Back up now."
        case .waiting:
            return "Tap Back up now to make the first one."
        case .ok:
            var parts: [String] = []
            if let dest = status.lastDestinations {
                parts.append("Saved to \(dest).")
            }
            if let checked = status.lastCheckedAt, let success = status.lastSuccessAt, checked > success + 60_000 {
                parts.append("Checked \(BackupText.whenText(millis: checked)); nothing new to save.")
            }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        case .problem:
            return status.lastAttemptAt.map { "Last attempt: \(BackupText.whenText(millis: $0))." }
        case .overdue:
            return "Automatic backups haven't run for a while. Back up now works any time."
        }
    }

    @ViewBuilder
    private func destinationCard(
        icon: String,
        setUpTitle: String,
        setUpBody: String,
        name: String?,
        enabled: Bool,
        changeLabel: String,
        onToggle: @escaping (Bool) -> Void,
        onSetUp: @escaping () -> Void,
        onChange: @escaping () -> Void,
        onRemove: @escaping () -> Void
    ) -> some View {
        if let name = name {
            GasCard(padding: EdgeInsets(top: 14, leading: 14, bottom: 10, trailing: 14)) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        iconBadge(icon)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name)
                                .font(GasType.itemTitleFont)
                                .foregroundColor(c.ink)
                                .lineLimit(2)
                            Text(enabled ? "Backing up here" : "Paused")
                                .font(GasType.smallFont)
                                .foregroundColor(c.sub)
                        }
                        Spacer(minLength: 8)
                        GasSwitch(
                            isOn: Binding(get: { enabled }, set: { onToggle($0) }),
                            label: "Back up to \(name)"
                        )
                    }
                    HStack(spacing: 14) {
                        Button(changeLabel, action: onChange)
                            .font(GasType.bodyStrongFont)
                            .foregroundColor(c.accText)
                            .buttonStyle(.plain)
                        Button("Remove", action: onRemove)
                            .font(GasType.bodyStrongFont)
                            .foregroundColor(c.warn)
                            .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
            }
        } else {
            Button(action: onSetUp) {
                HStack(spacing: 12) {
                    iconBadge(icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(setUpTitle)
                            .font(GasType.itemTitleFont)
                            .foregroundColor(c.ink)
                        Text(setUpBody)
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(c.sub)
                }
                .padding(14)
                .background(c.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func iconBadge(_ systemName: String) -> some View {
        ZStack {
            Circle()
                .fill(c.soft)
                .frame(width: 42, height: 42)
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(c.accText)
        }
    }

    private func restoreActionRow(icon: String, title: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(c.ink)
                        .frame(width: 22)
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(c.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(c.sub)
                }
                .padding(.horizontal, ScreenPadding + 4)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Hairline().padding(.leading, ScreenPadding + 4)
        }
    }
}

// MARK: - BackupServerView (WebDAV + Self-Signed TLS Cert Inspection & Pinning)

public struct BackupServerView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var confirmRemove = false

    public init() {}

    private var urlError: String? {
        let trimmed = state.webDavForm.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.lowercased().hasPrefix("https://") ? nil : "Must start with https://"
    }

    private var isReady: Bool {
        let f = state.webDavForm
        return !f.url.trimmingCharacters(in: .whitespaces).isEmpty &&
               !f.username.trimmingCharacters(in: .whitespaces).isEmpty &&
               (!f.password.isEmpty || f.hasSavedPassword)
    }

    public var body: some View {
        VStack(spacing: 0) {
            SettingsHeader("NAS or home server") { state.pop() }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Backups are saved with WebDAV, which most NAS boxes can turn on (Synology: WebDAV Server; QNAP: WebDAV in Network & File Services) and Nextcloud has built in.")
                        .font(GasType.bodyFont)
                        .foregroundColor(c.sub)

                    GasTextField(
                        value: Binding(
                            get: { state.webDavForm.url },
                            set: { state.webDavForm.url = $0; state.webDavTest = .idle }
                        ),
                        label: "Folder address",
                        placeholder: "https://nas.local:5006/GasTracker",
                        keyboardType: .URL,
                        error: urlError,
                        plain: true
                    )

                    GasTextField(
                        value: Binding(
                            get: { state.webDavForm.username },
                            set: { state.webDavForm.username = $0; state.webDavTest = .idle }
                        ),
                        label: "Username",
                        plain: true
                    )

                    GasTextField(
                        value: Binding(
                            get: { state.webDavForm.password },
                            set: { state.webDavForm.password = $0; state.webDavTest = .idle }
                        ),
                        label: "Password",
                        placeholder: state.webDavForm.hasSavedPassword ? "Saved in Keychain. Leave blank to keep it." : "",
                        secret: true
                    )

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 15))
                            .foregroundColor(c.sub)
                            .padding(.top, 2)
                        Text("Only secure (https) addresses are accepted, so your password is never sent in the open. If the folder doesn't exist yet it will be created.")
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                    }

                    if let pinned = state.webDavForm.pinnedSha256 {
                        GasCard {
                            VStack(alignment: .leading, spacing: 8) {
                                CapsLabel("Certificate you chose to trust")
                                Text(BackupText.fingerprintLines(pinned).joined(separator: "\n"))
                                    .font(GasType.monoFont)
                                    .foregroundColor(c.ink)
                                    .textSelection(.enabled)
                                Button("Stop trusting it") {
                                    state.forgetPinnedCertificate()
                                }
                                .font(GasType.bodyStrongFont)
                                .foregroundColor(c.warn)
                                .buttonStyle(.plain)
                                .padding(.top, 2)
                            }
                        }
                    }

                    GhostButton(
                        text: state.webDavTest == .testing ? "Checking…" : "Test connection",
                        fullWidth: true
                    ) {
                        if state.webDavTest != .testing {
                            state.testWebDavConnection()
                        }
                    }

                    switch state.webDavTest {
                    case .ok(let found):
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(c.accText)
                            let suffix = found == 0 ? "" : (found == 1 ? " 1 earlier backup is in that folder." : " \(found) earlier backups are in that folder.")
                            Text("Connected.\(suffix)")
                                .font(GasType.bodyStrongFont)
                                .foregroundColor(c.accText)
                        }
                    case .failed(let msg):
                        Text(msg)
                            .font(GasType.bodyStrongFont)
                            .foregroundColor(c.warn)
                    default:
                        EmptyView()
                    }

                    PrimaryButton(text: "Save server", icon: "checkmark", enabled: isReady) {
                        state.saveWebDavServer {
                            state.pop()
                        }
                    }

                    if state.webDavForm.exists {
                        GhostButton(text: "Remove this server", danger: true, fullWidth: true) {
                            confirmRemove = true
                        }
                    }

                    Spacer().frame(height: 32)
                }
                .padding(.horizontal, ScreenPadding)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(c.bg)
        .onAppear {
            state.loadWebDavForm()
        }
        .alert("Remove this server?", isPresented: $confirmRemove) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                state.removeWebDavServer { state.pop() }
            }
        } message: {
            Text("Backups already on the server stay there, and the saved password is deleted from Keychain.")
        }
        .sheet(
            isPresented: Binding(
                get: {
                    if case .askTrust = state.webDavTest { return true }
                    return false
                },
                set: { if !$0 { state.webDavTest = .idle } }
            )
        ) {
            if case .askTrust(let cert, let changed) = state.webDavTest {
                CertificateTrustSheet(
                    certificate: cert,
                    changed: changed,
                    onTrust: { state.trustInspectedCertificate(cert) },
                    onCancel: { state.webDavTest = .idle }
                )
                .environment(\.gasColors, c)
            }
        }
    }
}

private struct CertificateTrustSheet: View {
    @Environment(\.gasColors) private var c
    let certificate: ServerCertificate
    let changed: Bool
    let onTrust: () -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(changed ? "This server's certificate changed" : "Trust this server?")
                        .font(GasType.headingFont)
                        .foregroundColor(c.ink)

                    Text(
                        changed
                        ? "The certificate no longer matches the one you trusted. That can be normal if the server renewed it, but it can also mean someone is intercepting the connection. Only continue if you know why it changed."
                        : "Your device doesn't recognize who vouches for this server's security certificate. That's normal for a NAS at home. Check that the SHA-256 fingerprint below matches the one your server shows before trusting it."
                    )
                    .font(GasType.bodyFont)
                    .foregroundColor(changed ? c.warn : c.sub)

                    GasCard {
                        VStack(alignment: .leading, spacing: 10) {
                            CapsLabel("Server")
                            Text(certificate.host)
                                .font(GasType.bodyStrongFont)
                                .foregroundColor(c.ink)

                            CapsLabel("SHA-256 fingerprint")
                            Text(BackupText.fingerprintLines(certificate.sha256).joined(separator: "\n"))
                                .font(GasType.monoFont)
                                .foregroundColor(c.ink)
                                .textSelection(.enabled)

                            CapsLabel("Issued to")
                            Text(certificate.subject)
                                .font(GasType.smallFont)
                                .foregroundColor(c.ink)

                            CapsLabel("Issued by")
                            Text(certificate.selfSigned ? "The server itself (self-signed)" : certificate.issuer)
                                .font(GasType.smallFont)
                                .foregroundColor(c.ink)
                        }
                    }

                    PrimaryButton(text: "Trust this certificate", icon: "checkmark.shield.fill") {
                        onTrust()
                    }
                    GhostButton(text: "Don't trust", fullWidth: true) {
                        onCancel()
                    }
                }
                .padding(ScreenPadding)
            }
            .background(c.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Restore Sheet (supports Merge or Replace)

private struct RestoreSheetView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch state.restoreState {
                    case .loading:
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for backups…")
                                .font(GasType.bodyFont)
                                .foregroundColor(c.sub)
                        }
                        .padding(.top, 20)

                    case .working(let msg):
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(msg)
                                .font(GasType.bodyFont)
                                .foregroundColor(c.sub)
                        }
                        .padding(.top, 20)

                    case .failed(let msg):
                        Text(msg)
                            .font(GasType.bodyFont)
                            .foregroundColor(c.warn)
                        GhostButton(text: "Close", fullWidth: true) {
                            state.restoreState = nil
                        }

                    case .choose(let candidates, let problems):
                        if candidates.isEmpty {
                            Text("No backups were found in the places you've set up.")
                                .font(GasType.bodyFont)
                                .foregroundColor(c.sub)
                        } else {
                            ForEach(candidates) { cand in
                                Button {
                                    state.pickRestoreCandidate(cand)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(BackupText.fileTitle(cand.file.name))
                                                .font(GasType.bodyStrongFont)
                                                .foregroundColor(c.ink)
                                            let meta = [cand.target.label, BackupText.size(cand.file.sizeBytes)].compactMap { $0 }.joined(separator: " · ")
                                            Text(meta)
                                                .font(GasType.tinyFont)
                                                .foregroundColor(c.sub)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundColor(c.sub)
                                    }
                                    .padding(12)
                                    .background(c.card)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        ForEach(problems, id: \.self) { p in
                            Text(p)
                                .font(GasType.smallFont)
                                .foregroundColor(c.warn)
                        }

                    case .confirm(let data, let source, let mode, let restoreSettings):
                        CapsLabel("Backup")
                        Text(source)
                            .font(GasType.bodyStrongFont)
                            .foregroundColor(c.ink)
                        Text("It holds \(data.fillUps.count) fill-ups and \(data.vehicles.count) vehicles.")
                            .font(GasType.bodyFont)
                            .foregroundColor(c.ink)

                        CapsLabel("Restore mode")
                            .padding(.top, 4)
                        GasSegmented(
                            options: RestoreMode.allCases.map(\.label),
                            selected: RestoreMode.allCases.firstIndex(of: mode) ?? 0
                        ) { idx in
                            state.restoreState = .confirm(
                                data: data,
                                source: source,
                                mode: RestoreMode.allCases[idx],
                                restoreSettings: restoreSettings
                            )
                        }

                        Text(
                            mode == .replace
                            ? "This device has \(state.fillUps.count) fill-ups and \(state.vehicles.count) vehicles now. They will be replaced. A copy is kept so you can undo from the Backup screen."
                            : "New vehicles and non-duplicate fill-ups from this backup will be merged with your existing \(state.fillUps.count) fill-ups."
                        )
                        .font(GasType.bodyFont)
                        .foregroundColor(c.sub)

                        if data.prefs != nil {
                            ToggleRow(
                                title: "Also restore my settings (units, theme)",
                                subtitle: nil,
                                isOn: Binding(
                                    get: { restoreSettings },
                                    set: {
                                        state.restoreState = .confirm(
                                            data: data,
                                            source: source,
                                            mode: mode,
                                            restoreSettings: $0
                                        )
                                    }
                                ),
                                flush: true
                            )
                        }

                        PrimaryButton(text: mode == .replace ? "Restore & Replace" : "Merge Backup", icon: "checkmark") {
                            state.confirmRestore()
                        }
                        .padding(.top, 6)

                    case .none:
                        EmptyView()
                    }
                }
                .padding(ScreenPadding)
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("Restore from a backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { state.restoreState = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
