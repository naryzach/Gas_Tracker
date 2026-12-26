import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct AddFillUpView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    public let editing: Bool

    @State private var showDateSheet = false
    @State private var showAddChoice = false
    @State private var choiceKind: OptionKind = .grade
    @State private var newChoiceText: String = ""
    @State private var confirmClose = false
    @FocusState private var focus: InputField?

    public init(editing: Bool = false) {
        self.editing = editing
    }

    private var vehicle: Vehicle? { state.effectiveVehicle() }
    private var power: Powertrain { vehicle?.powertrain ?? .gas }
    private var electric: Bool { power == .electric }
    private var units: UnitSettings { state.prefs.units }
    private var fmt: GasFormatter { state.formatter }
    private var eval: FormEvaluation { state.evaluateForm() }
    private var mode: DistanceMode { state.form.distanceMode ?? state.defaultDistanceMode() }
    private var detailsOpen: Bool { state.form.detailsOpen ?? state.prefs.openDetailsByDefault }

    private var others: [FillUp] { state.fillUpsExcludingEditing() }
    private var lastFillUp: FillUp? {
        vehicle.flatMap { AddFormLogic.lastFillUp(vehicleId: $0.id, fillUps: others) }
    }
    private var typicalTrip: (Double, Double)? {
        vehicle.flatMap { AddFormLogic.typicalTrip(vehicleId: $0.id, fillUps: others) }
    }

    private func errorFor(_ field: FormField) -> String? {
        state.showFormErrors ? eval.errors[field] : nil
    }

    private var formDate: Date { CalendarDay.date(from: state.form.date) ?? Date() }

    private var fields: [InputField] {
        [.volume, .price, .distance] + (detailsOpen ? [.station, .notes] : [])
    }

    private func close() {
        focus = nil
        state.pop()
    }

    private func save() {
        focus = nil
        state.saveFillUp()
    }

    private func addChoice(_ kind: OptionKind) {
        focus = nil
        choiceKind = kind
        newChoiceText = ""
        showAddChoice = true
    }

    private var screenTitle: String {
        if editing {
            return electric ? "Edit charge" : "Edit fill-up"
        }
        return electric ? "Charge up" : "Fill up"
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                screenTitle,
                subtitle: {
                    Button {
                        focus = nil
                        showDateSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Text(CalendarDay.headerText(state.form.date))
                                .font(GasType.bodyStrongFont)
                                .foregroundColor(c.ink)
                            Image(systemName: "chevron.down")
                                .font(.gas(12, .bold))
                                .foregroundColor(c.ink)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, -6)
                    .accessibilityLabel("Date")
                    .accessibilityValue(CalendarDay.longText(state.form.date))
                },
                trailing: {
                    if editing {
                        SquareIconButton(systemName: "xmark", label: "Close") {
                            if state.hasUnsavedEdit { confirmClose = true } else { close() }
                        }
                    } else {
                        SettingsButton { state.push(.settings) }
                    }
                }
            )

            if state.vehicles.isEmpty {
                Spacer()
                EmptyStateView(
                    title: "Add your first vehicle",
                    bodyText: "Pick a type and a color, then log a fill-up in a few seconds."
                ) {
                    PrimaryButton(text: "Add a vehicle", icon: "plus") {
                        state.push(.vehicleEdit(nil))
                    }
                }
                Spacer()
            } else {
                VehicleTabs(
                    vehicles: state.vehicles,
                    selectedId: vehicle?.id,
                    onSelect: { state.selectFormVehicle(id: $0) },
                    onAdd: { state.push(.vehicleEdit(nil)) }
                )

                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            amountRows
                            distanceRows
                            summaryRows
                            if detailsOpen { detailRows }
                            Spacer().frame(height: editing ? 20 : 40)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: state.failedSaves) { _ in
                        let errors = eval.errors
                        let first: InputField = errors[.volume] != nil ? .volume : (errors[.price] != nil ? .price : .distance)
                        withAnimation { proxy.scrollTo(first, anchor: .center) }
                    }
                }

                // The keyboard's bar has a button for this too.
                if editing, focus == nil {
                    PrimaryButton(text: "Save changes", icon: "checkmark", action: save)
                        .padding(.horizontal, ScreenPadding)
                        .padding(.vertical, 12)
                }
            }
        }
        .background(c.bg)
        .keyboardBar($focus, fields: fields, save: save)
        .confirmationDialog("Leave without saving?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive, action: close)
            Button("Keep editing", role: .cancel) {}
        }
        .sheet(isPresented: $showDateSheet) {
            NavigationStack {
                ScrollView {
                    DatePicker(
                        "Date",
                        selection: Binding(get: { formDate }, set: { state.chooseDate($0) }),
                        in: ...max(Date(), formDate),
                        displayedComponents: [.date]
                    )
                    .datePickerStyle(.graphical)
                    .padding(.horizontal)
                }
                .navigationTitle("Pick a date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showDateSheet = false }
                    }
                }
            }
            .presentationDetents([.height(460), .large])
        }
        .alert(choiceAlertTitle, isPresented: $showAddChoice) {
            TextField(choicePlaceholder, text: $newChoiceText)
            Button("Cancel", role: .cancel) {}
            Button("Add") { state.addChoice(power: power, kind: choiceKind, text: newChoiceText, selectInForm: true) }
        }
    }

    @ViewBuilder
    private var amountRows: some View {
        // Volume / kWh
        ValueRow(
            label: electric ? "kWh added" : units.volume.long.capitalized,
            value: $state.form.volume,
            hint: lastFillUp.map { "Last: \(fmt.amountWithUnit($0.gallons, powertrain: power))" },
            error: errorFor(.volume),
            placeholder: "0.0",
            focus: $focus,
            field: .volume
        )

        // Price per unit
        ValueRow(
            label: "Price per \(fmt.energyUnit(power))",
            value: $state.form.price,
            hint: lastFillUp.map { "Last: \(fmt.unitPrice($0.pricePerGallon, powertrain: power))" },
            error: errorFor(.price),
            placeholder: "0.00",
            focus: $focus,
            field: .price
        )
    }

    @ViewBuilder
    private var distanceRows: some View {
        // Distance mode toggle
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Distance")
                    .font(.gas(12, .semibold))
                    .foregroundColor(c.sub)
                Text("How you track it")
                    .font(.gas(11, .medium))
                    .foregroundColor(c.sub)
            }
            Spacer()
            GasSegmented(
                options: ["Trip", "Odometer"],
                selected: mode == .trip ? 0 : 1
            ) { idx in
                state.form.distanceMode = (idx == 0) ? .trip : .odometer
            }
            .frame(width: 188)
        }
        .padding(.horizontal, ScreenPadding)
        .padding(.vertical, 10)
        Hairline()

        if mode == .trip {
            let distWord = units.distance.long.capitalized
            let tripHint: String? = typicalTrip.map { lo, hi in
                let a = (UnitsConverter.distanceOf(miles: lo, unit: units.distance) / 10.0).wholeNumber * 10
                let b = (UnitsConverter.distanceOf(miles: hi, unit: units.distance) / 10.0).wholeNumber * 10
                return "Typical: \(a) to \(b)"
            }
            ValueRow(
                label: "\(distWord) driven",
                value: $state.form.trip,
                hint: tripHint,
                error: errorFor(.distance),
                placeholder: "0.0",
                focus: $focus,
                field: .distance
            )
        } else {
            ValueRow(
                label: "Odometer now",
                value: $state.form.odometer,
                hint: eval.previousOdometerMiles.map { "Last: \(fmt.distanceWithUnit($0, decimals: 0))" }
                    ?? "Your first reading is a starting point",
                error: errorFor(.odometer),
                placeholder: "0",
                focus: $focus,
                field: .distance
            )
            if let sinceLast = eval.milesSinceLast {
                HStack {
                    GasPill("\(fmt.distanceWithUnit(sinceLast, decimals: 0)) since your last fill-up")
                    Spacer()
                }
                .padding(.horizontal, ScreenPadding)
                .padding(.top, 10)
            }
        }
    }

    @ViewBuilder
    private var summaryRows: some View {
        // Bold live SummaryBlock
        SummaryBlock(
            leftLabel: "Total",
            leftValue: eval.total.map { fmt.money($0) } ?? GasFormatter.dash,
            rightLabel: electric ? "Efficiency" : "Mileage",
            rightValue: eval.mpg != nil ? fmt.efficiencyNumber(canonical: eval.mpg, powertrain: power) : GasFormatter.dash,
            rightUnit: eval.mpg != nil ? fmt.efficiencyLabel(power) : nil
        )
        .padding(.horizontal, ScreenPadding)
        .padding(.vertical, 16)

        ToggleRow(
            title: electric ? "Charged to full" : "Full tank",
            subtitle: "Keeps \(fmt.efficiencyLabel(power)) accurate",
            isOn: $state.form.fullTank
        )

        DisclosureRow(
            title: "More details",
            summary: electric ? "charger, type, speed, notes" : "station, grade, octane, notes",
            expanded: detailsOpen
        ) {
            withAnimation(.easeInOut(duration: 0.2)) {
                state.form.detailsOpen = !detailsOpen
            }
        }
    }

    @ViewBuilder
    private var detailRows: some View {
        VStack(alignment: .leading, spacing: 14) {
            GasTextField(
                value: $state.form.station,
                label: power.stationLabel,
                placeholder: electric ? "Where did you charge?" : "Where did you fill up?",
                focus: $focus,
                field: .station
            )

            let savedStations = state.prefs.choices.of(power, .station)
            if !savedStations.isEmpty {
                ChipChoices(
                    options: savedStations,
                    selected: state.form.station.isEmpty ? nil : state.form.station,
                    onSelect: { picked in
                        state.form.station = picked ?? ""
                    }
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                CapsLabel(power.gradeLabel)
                ChipChoices(
                    options: ChoiceLists.withSelected(state.prefs.choices.of(power, .grade), selected: state.form.grade),
                    selected: state.form.grade,
                    onSelect: { state.form.grade = $0 },
                    onAdd: { addChoice(.grade) }
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                CapsLabel(power.ratingLabel)
                ChipChoices(
                    options: ChoiceLists.withSelected(state.prefs.choices.of(power, .rating), selected: state.form.rating),
                    selected: state.form.rating,
                    onSelect: { state.form.rating = $0 },
                    onAdd: { addChoice(.rating) }
                )
            }

            GasTextField(
                value: $state.form.notes,
                label: "Notes",
                placeholder: "Anything worth remembering",
                singleLine: false,
                minHeight: 84,
                focus: $focus,
                field: .notes
            )
            .id(InputField.notes)
        }
        .padding(.horizontal, ScreenPadding)
        .padding(.bottom, 8)

        ToggleRow(
            title: "I missed logging the last fill-up",
            subtitle: "Skips efficiency for this one so it stays honest",
            isOn: $state.form.missedPrevious
        )
    }

    private var choiceAlertTitle: String {
        switch choiceKind {
        case .grade: return "Add \(power.gradeLabel.lowercased())"
        case .rating: return "Add \(power.ratingLabel.lowercased())"
        case .station: return "Add \(power.stationLabel.lowercased())"
        }
    }

    private var choicePlaceholder: String {
        switch (power, choiceKind) {
        case (.gas, .grade): return "e.g. E85, Super"
        case (.gas, .rating): return "e.g. 95, 98 RON"
        case (.electric, .grade): return "e.g. Supercharger, CCS"
        case (.electric, .rating): return "e.g. 350 kW, 32 A"
        case (.gas, .station): return "e.g. Shell, Costco"
        case (.electric, .station): return "e.g. Home, Supercharger"
        }
    }
}
