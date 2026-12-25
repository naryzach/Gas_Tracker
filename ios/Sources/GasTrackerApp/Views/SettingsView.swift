import SwiftUI
import UniformTypeIdentifiers
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct SettingsView: View {
    @EnvironmentObject var state: AppState

    @State private var showingExportSheet = false
    @State private var exportUrl: URL? = nil
    @State private var showingImportPicker = false
    @State private var importAlertMessage: String? = nil
    @State private var showingClearAlert = false

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                // Unit Preset Section
                Section(header: Text("Unit Presets")) {
                    let currentPreset = UnitPreset.matching(state.repository.unitSettings)
                    ForEach(UnitPreset.allCases) { preset in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.label)
                                    .font(.body)
                                Text(preset.detail)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if currentPreset == preset {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            state.repository.updateUnitSettings(preset.settings)
                            state.refresh()
                        }
                    }
                }

                // Currency Section
                Section(header: Text("Currency Symbol")) {
                    HStack {
                        Text("Current Symbol")
                        Spacer()
                        TextField("$", text: Binding(
                            get: { state.repository.currencySymbol },
                            set: {
                                state.repository.updateCurrencySymbol($0)
                                state.refresh()
                            }
                        ))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    }

                    HStack(spacing: 12) {
                        ForEach(["$", "€", "£", "¥", "CA$", "AU$"], id: \.self) { sym in
                            Button(sym) {
                                state.repository.updateCurrencySymbol(sym)
                                state.refresh()
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }

                // Backup & Export Section
                Section(header: Text("Data & CSV")) {
                    Button {
                        prepareExport()
                    } label: {
                        Label("Export Fill-ups (CSV)", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showingImportPicker = true
                    } label: {
                        Label("Import Fill-ups (CSV)", systemImage: "square.and.arrow.down")
                    }

                    Button(role: .destructive) {
                        showingClearAlert = true
                    } label: {
                        Label("Clear All Fill-ups", systemImage: "trash")
                    }
                }

                // About
                Section(header: Text("About")) {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0 (iOS)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Compatibility")
                        Spacer()
                        Text("Gas Tracker for Android CSV")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingExportSheet) {
                if let url = exportUrl {
                    ActivityShareView(activityItems: [url])
                }
            }
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result: result)
            }
            .alert("Import Results", isPresented: Binding(
                get: { importAlertMessage != nil },
                set: { if !$0 { importAlertMessage = nil } }
            )) {
                Button("OK") {}
            } message: {
                Text(importAlertMessage ?? "")
            }
            .alert("Clear All Fill-ups?", isPresented: $showingClearAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Delete All", role: .destructive) {
                    state.repository.deleteAllFillUps()
                    state.refresh()
                }
            } message: {
                Text("This will permanently delete all logged fill-ups and charges.")
            }
        }
    }

    private func prepareExport() {
        let csv = state.repository.exportCsv()
        let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent("GasTracker_Export.csv")
        try? csv.write(to: tempUrl, atomically: true, encoding: .utf8)
        self.exportUrl = tempUrl
        self.showingExportSheet = true
    }

    private func handleImport(result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            if url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    let outcome = state.repository.importCsv(text)
                    state.refresh()
                    importAlertMessage = "Imported \(outcome.imported) fill-ups (\(outcome.skipped) duplicates/invalid skipped)."
                }
            }
        case .failure(let err):
            importAlertMessage = "Failed to read file: \(err.localizedDescription)"
        }
    }
}

private struct ActivityShareView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
