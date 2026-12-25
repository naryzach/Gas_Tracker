import SwiftUI
import UniformTypeIdentifiers
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var showCurrencySheet = false
    @State private var showImportCsv = false
    @State private var showExportSheet = false
    @State private var exportUrl: URL? = nil
    @State private var showDeleteAllAlert = false

    public init() {}

    private var backupSummary: String {
        switch state.backupHealth {
        case .notSetUp: return "Not set up"
        case .waiting: return "No backup yet"
        case .ok:
            if let ts = state.backupStatus.lastSuccessAt {
                return BackupText.whenText(millis: ts)
            }
            return "On"
        case .problem: return "Needs attention"
        case .overdue: return "Overdue"
        }
    }

    public var body: some View {
        let prefs = state.prefs
        let healthWarn = state.backupHealth == .problem || state.backupHealth == .overdue

        VStack(spacing: 0) {
            SettingsHeader("Settings") { state.pop() }

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Backup Health banner when attention is needed
                    if healthWarn {
                        Button {
                            state.push(.backup)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(c.warn)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(state.backupHealth == .problem ? "Backup needs attention" : "Backup overdue")
                                        .font(GasType.bodyStrongFont)
                                        .foregroundColor(c.warn)
                                    Text(state.backupStatus.lastError ?? "Tap to check your backup destinations.")
                                        .font(GasType.smallFont)
                                        .foregroundColor(c.ink)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundColor(c.warn)
                            }
                            .padding(14)
                            .background(c.warnBg)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .padding(.horizontal, ScreenPadding)
                            .padding(.bottom, 8)
                        }
                        .buttonStyle(.plain)
                    }

                    sectionLabel("Units and currency")
                    Hairline().padding(.leading, ScreenPadding + 4)
                    settingsRow(icon: "ruler", title: "Units", value: UnitPreset.matching(prefs.units)?.label ?? "Custom") {
                        state.push(.units)
                    }
                    settingsRow(icon: "dollarsign.circle", title: "Currency", value: "\(prefs.currency.code) · \(prefs.currency.symbol())") {
                        showCurrencySheet = true
                    }

                    sectionLabel("Appearance")
                    Hairline().padding(.leading, ScreenPadding + 4)
                    settingsRow(
                        icon: "paintpalette",
                        title: "Theme and colors",
                        value: "\(prefs.themeMode.label) · \(prefs.palette.label)"
                    ) {
                        state.push(.appearance)
                    }

                    sectionLabel("Adding fill-ups")
                    ToggleRow(
                        title: "Open \"More details\" by default",
                        subtitle: "For people who log the station and notes every time",
                        isOn: Binding(
                            get: { prefs.openDetailsByDefault },
                            set: { state.setOpenDetailsByDefault($0) }
                        )
                    )
                    ToggleRow(
                        title: "Enter odometer instead of trip",
                        subtitle: "The default way to enter distance",
                        isOn: Binding(
                            get: { prefs.odometerByDefault },
                            set: { state.setOdometerByDefault($0) }
                        )
                    )
                    Hairline().padding(.leading, ScreenPadding + 4).padding(.top, 6)
                    settingsRow(icon: "pencil", title: "Stations, grades and charging", value: "Edit choices") {
                        state.push(.choices)
                    }

                    sectionLabel("Your data")
                    Hairline().padding(.leading, ScreenPadding + 4)
                    settingsRow(
                        icon: "icloud.and.arrow.up",
                        title: "Backup",
                        value: backupSummary,
                        valueWarn: healthWarn
                    ) {
                        state.push(.backup)
                    }
                    settingsRow(icon: "square.and.arrow.down", title: "Import from CSV", value: nil) {
                        showImportCsv = true
                    }
                    settingsRow(icon: "square.and.arrow.up", title: "Export to CSV", value: "\(state.fillUps.count) fill-ups") {
                        prepareCsvExport()
                    }
                    settingsRow(icon: "trash", title: "Delete all fill-ups", value: nil, danger: true) {
                        showDeleteAllAlert = true
                    }

                    Spacer().frame(height: 36)
                }
            }
        }
        .background(c.bg)
        .sheet(isPresented: $showCurrencySheet) {
            CurrencyPickerSheet(selectedCode: prefs.currency.code) { code in
                state.setCurrency(code)
            }
            .environment(\.gasColors, c)
        }
        .sheet(isPresented: $showExportSheet) {
            if let url = exportUrl {
                ActivityShareView(activityItems: [url])
            }
        }
        .fileImporter(
            isPresented: $showImportCsv,
            allowedContentTypes: [.commaSeparatedText, .plainText],
            allowsMultipleSelection: false
        ) { result in
            handleCsvImport(result)
        }
        .alert("Delete all fill-ups?", isPresented: $showDeleteAllAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete all", role: .destructive) {
                state.deleteAllFillUps()
            }
        } message: {
            Text("Your vehicles stay, but every fill-up is removed. Export a CSV first if you want a copy.")
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        CapsLabel(text)
            .padding(.leading, ScreenPadding + 4)
            .padding(.trailing, ScreenPadding)
            .padding(.top, 22)
            .padding(.bottom, 8)
    }

    private func settingsRow(
        icon: String,
        title: String,
        value: String?,
        danger: Bool = false,
        valueWarn: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 14) {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(danger ? c.warn : c.ink)
                        .frame(width: 22)
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(danger ? c.warn : c.ink)
                    Spacer(minLength: 8)
                    if let value = value {
                        Text(value)
                            .font(GasType.bodyFont)
                            .foregroundColor(valueWarn ? c.warn : c.sub)
                            .lineLimit(1)
                    }
                    if !danger {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(c.sub)
                    }
                }
                .padding(.horizontal, ScreenPadding + 4)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Hairline().padding(.leading, ScreenPadding + 4)
        }
    }

    private func prepareCsvExport() {
        let csv = state.repository.exportCsv()
        let filename = "gas_tracker_\(AddForm.todayString()).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        exportUrl = url
        showExportSheet = true
    }

    private func handleCsvImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                let outcome = state.repository.importCsv(text)
                state.refresh()
                let suffix = outcome.skipped > 0 ? " (skipped \(outcome.skipped))" : ""
                state.showToast("Imported \(outcome.imported) fill-up" + (outcome.imported == 1 ? "" : "s") + suffix)
            } else {
                state.showToast("Couldn't read that file")
            }
        case .failure:
            state.showToast("Couldn't read that file")
        }
    }
}

private struct CurrencyPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.gasColors) private var c
    let selectedCode: String
    let onPick: (String) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(CurrencySetting.choices, id: \.self) { code in
                        let on = code == selectedCode
                        let label = "\(code) · \(CurrencySetting(code: code).symbol())"
                        Button {
                            onPick(code)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .stroke(on ? c.acc : c.line, lineWidth: on ? 6 : 2)
                                    .frame(width: 20, height: 20)
                                Text(label)
                                    .font(GasType.bodyStrongFont)
                                    .foregroundColor(c.ink)
                                Spacer()
                            }
                            .padding(.vertical, 14)
                            .padding(.horizontal, ScreenPadding)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Hairline().padding(.leading, ScreenPadding)
                    }
                }
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("Currency")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - UnitsView

public struct UnitsView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c
    @State private var customOpen: Bool = false

    public init() {}

    public var body: some View {
        let units = state.prefs.units
        VStack(spacing: 0) {
            SettingsHeader("Units") { state.pop() }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Everything you enter and see follows this. Your history is stored in gallons and miles, so you can switch any time.")
                        .font(GasType.bodyFont)
                        .foregroundColor(c.sub)

                    ForEach(UnitPreset.allCases) { preset in
                        let on = !customOpen && preset.settings == units
                        Button {
                            customOpen = false
                            state.setUnits(preset.settings)
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .stroke(on ? c.acc : c.line, lineWidth: on ? 7 : 2)
                                    .frame(width: 22, height: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.label)
                                        .font(GasType.itemTitleFont)
                                        .foregroundColor(c.ink)
                                    Text(preset.detail)
                                        .font(GasType.smallFont)
                                        .foregroundColor(c.sub)
                                }
                                Spacer()
                            }
                            .padding(14)
                            .background(on ? c.soft : c.card)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(on ? c.acc : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    DisclosureRow(title: "Mix and match", summary: "", expanded: customOpen, sidePadding: 4) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            customOpen.toggle()
                        }
                    }

                    if customOpen {
                        VStack(alignment: .leading, spacing: 14) {
                            CapsLabel("Distance")
                            GasSegmented(
                                options: DistanceUnit.allCases.map { $0.long.capitalized },
                                selected: DistanceUnit.allCases.firstIndex(of: units.distance) ?? 0
                            ) { idx in
                                var next = units
                                next.distance = DistanceUnit.allCases[idx]
                                state.setUnits(next)
                            }

                            CapsLabel("Fuel")
                            GasSegmented(
                                options: ["US gal", "Imp gal", "Liters"],
                                selected: VolumeUnit.allCases.firstIndex(of: units.volume) ?? 0
                            ) { idx in
                                var next = units
                                next.volume = VolumeUnit.allCases[idx]
                                state.setUnits(next)
                            }

                            CapsLabel("Efficiency")
                            let effAll = EfficiencyUnit.allCases
                            let effIdx = effAll.firstIndex(of: units.efficiency) ?? 0
                            GasSegmented(options: [effAll[0].label, effAll[1].label], selected: effIdx < 2 ? effIdx : -1) { idx in
                                var next = units
                                next.efficiency = effAll[idx]
                                state.setUnits(next)
                            }
                            GasSegmented(options: [effAll[2].label, effAll[3].label], selected: effIdx >= 2 ? effIdx - 2 : -1) { idx in
                                var next = units
                                next.efficiency = effAll[idx + 2]
                                state.setUnits(next)
                            }

                            CapsLabel("Electric efficiency")
                            let evAll = ElectricEfficiencyUnit.allCases
                            let evIdx = evAll.firstIndex(of: units.electricEfficiency) ?? 0
                            GasSegmented(options: [evAll[0].label, evAll[1].label], selected: evIdx < 2 ? evIdx : -1) { idx in
                                var next = units
                                next.electricEfficiency = evAll[idx]
                                state.setUnits(next)
                            }
                            GasSegmented(options: [evAll[2].label, evAll[3].label], selected: evIdx >= 2 ? evIdx - 2 : -1) { idx in
                                var next = units
                                next.electricEfficiency = evAll[idx + 2]
                                state.setUnits(next)
                            }
                        }
                    }

                    Spacer().frame(height: 32)
                }
                .padding(.horizontal, ScreenPadding)
            }
        }
        .background(c.bg)
        .onAppear {
            customOpen = UnitPreset.matching(state.prefs.units) == nil
        }
    }
}

// MARK: - AppearanceView (ThemeMode + 6 Palettes + Preview)

public struct AppearanceView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    public init() {}

    public var body: some View {
        let prefs = state.prefs
        VStack(spacing: 0) {
            SettingsHeader("Appearance") { state.pop() }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        CapsLabel("Theme")
                        GasSegmented(
                            options: ThemeMode.allCases.map(\.label),
                            selected: ThemeMode.allCases.firstIndex(of: prefs.themeMode) ?? 0
                        ) { idx in
                            state.setThemeMode(ThemeMode.allCases[idx])
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        CapsLabel("Color palette")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                            ForEach(GasPalette.all) { p in
                                let on = prefs.palette == p.id
                                Button {
                                    state.setPalette(p.id)
                                } label: {
                                    VStack(spacing: 8) {
                                        HStack(spacing: 0) {
                                            p.acc
                                            p.accDark
                                        }
                                        .frame(width: 46, height: 46)
                                        .clipShape(Circle())
                                        .overlay(Circle().stroke(c.line, lineWidth: 1))

                                        Text(p.id.label)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(c.ink)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 6)
                                    .background(on ? c.bg : c.card)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(on ? c.ink : Color.clear, lineWidth: 1.5)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        CapsLabel("Preview")
                        HStack(spacing: 10) {
                            Text("Honda")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(c.bg)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(c.ink)
                                .clipShape(Capsule())
                            GasPill("+2.1 MPG")
                            Spacer()
                            Text("31.7")
                                .font(.system(size: 24, weight: .heavy, design: .rounded).monospacedDigit())
                                .foregroundColor(c.acc)
                            ZStack {
                                Circle()
                                    .fill(c.acc)
                                    .frame(width: 40, height: 40)
                                Image(systemName: "checkmark")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(c.accInk)
                            }
                        }
                        .padding(14)
                        .background(c.card)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(.horizontal, ScreenPadding)
                .padding(.bottom, 32)
            }
        }
        .background(c.bg)
    }
}

public struct ActivityShareView: UIViewControllerRepresentable {
    let activityItems: [Any]

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
