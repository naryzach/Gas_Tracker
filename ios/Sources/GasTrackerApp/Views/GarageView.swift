import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct GarageView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    public init() {}

    private var fmt: GasFormatter { state.formatter }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                "Garage",
                subtitle: {
                    Text(AppState.count(state.vehicles.count, "vehicle"))
                        .font(GasType.bodyStrongFont)
                        .foregroundColor(c.ink)
                },
                trailing: { SettingsButton { state.push(.settings) } }
            )

            ScrollView {
                VStack(spacing: 14) {
                    if state.vehicles.isEmpty {
                        Text("Your vehicles will be here. Add the first one to start.")
                            .font(GasType.bodyFont)
                            .foregroundColor(c.sub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ForEach(state.vehicles) { v in
                        let stats = state.derived.stats[v.id] ?? Stats.compute(for: [])
                        Button {
                            state.push(.vehicleDetail(v.id))
                        } label: {
                            HStack(spacing: 12) {
                                VehicleArtView(type: v.type, color: Color(argb: v.color), electric: v.isElectric)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 10)
                                    .frame(width: 124)
                                    .background(c.bg)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(v.name)
                                        .font(.gas(20, .heavy, .rounded))
                                        .foregroundColor(c.ink)
                                        .lineLimit(1)
                                    Text("\(v.typeLabel) · \(AppState.count(stats.fillUps, "fill-up"))")
                                        .font(GasType.smallFont)
                                        .foregroundColor(c.sub)
                                        .lineLimit(1)
                                    Spacer().frame(height: 8)
                                    HStack(spacing: 18) {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(fmt.efficiencyNumber(canonical: stats.averageMpg, powertrain: v.powertrain))
                                                .font(GasType.numSmallFont)
                                                .foregroundColor(c.ink)
                                            Text("avg \(fmt.efficiencyLabel(v.powertrain))")
                                                .font(GasType.tinyFont)
                                                .foregroundColor(c.sub)
                                        }
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(stats.costPerMile.map { fmt.costPerDistance($0) } ?? GasFormatter.dash)
                                                .font(GasType.numSmallFont)
                                                .foregroundColor(c.ink)
                                            Text("per \(state.prefs.units.distance.short)")
                                                .font(GasType.tinyFont)
                                                .foregroundColor(c.sub)
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(c.card)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        state.push(.vehicleEdit(nil))
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus")
                                .font(.gas(16, .bold))
                                .foregroundColor(c.ink)
                            Text("Add a vehicle")
                                .font(GasType.bodyStrongFont)
                                .foregroundColor(c.ink)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(c.line, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer().frame(height: 28)
                }
                .padding(.horizontal, ScreenPadding)
            }
        }
        .background(c.bg)
    }
}

// MARK: - Dedicated VehicleDetailView

public struct VehicleDetailView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    public let vehicleId: Int64

    public init(vehicleId: Int64) {
        self.vehicleId = vehicleId
    }

    private var vehicle: Vehicle? {
        state.derived.vehicleById[vehicleId]
    }

    public var body: some View {
        Group {
            if let v = vehicle {
                detailContent(for: v)
            } else {
                VStack {
                    SettingsHeader("Garage") { state.pop() }
                    Spacer()
                }
                // It was deleted.
                .onAppear { state.pop(.vehicleDetail(vehicleId)) }
            }
        }
        .background(c.bg)
    }

    private func detailContent(for v: Vehicle) -> some View {
        let fmt = state.formatter
        let derived = state.derived
        let mine = derived.newest.filter { $0.vehicleId == v.id }
        let stats = derived.stats[v.id] ?? Stats.compute(for: [])
        let yearMonths = AnalyticsEngine.lastMonths(count: 12)
        let yearStats = Stats.compute(for: AnalyticsEngine.inRange(fillUps: mine, months: yearMonths))
        let recent = mine.prefix(5)
        let odometer = derived.latestOdometer[v.id].map { fmt.distanceWithUnit($0, decimals: 0) }

        let specs: [(String, String?)] = v.isElectric
            ? [
                ("Make", v.make),
                ("Model", v.model),
                ("Year", v.year.map(String.init)),
                ("Battery", v.tankGallons.map { fmt.amountWithUnit($0, powertrain: .electric) }),
                ("Odometer", odometer)
            ]
            : [
                ("Make", v.make),
                ("Model", v.model),
                ("Year", v.year.map(String.init)),
                ("Tank size", v.tankGallons.map { fmt.volumeWithUnit($0) }),
                ("Fuel", v.fuelType),
                ("Odometer", odometer)
            ]

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SquareIconButton(systemName: "chevron.left", label: "Back") { state.pop() }
                    Spacer()
                    GhostButton(text: "Edit") { state.push(.vehicleEdit(v.id)) }
                }
                .padding(.top, 14)

                // Hero card
                VStack(spacing: 8) {
                    VehicleArtView(type: v.type, color: Color(argb: v.color), electric: v.isElectric)
                        .frame(maxWidth: 250)
                    Text(v.name)
                        .font(.gas(26, .heavy, .rounded))
                        .foregroundColor(c.ink)
                        .multilineTextAlignment(.center)
                    let subtitle = [v.description.isEmpty ? nil : v.description, v.typeLabel].compactMap { $0 }.joined(separator: " · ")
                    Text(subtitle)
                        .font(GasType.smallFont)
                        .foregroundColor(c.sub)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .background(c.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // 3 stat tiles
                HStack(spacing: 10) {
                    statTile("Avg \(fmt.efficiencyLabel(v.powertrain))", fmt.efficiencyNumber(canonical: stats.averageMpg, powertrain: v.powertrain))
                    statTile("Per \(state.prefs.units.distance.short)", stats.costPerMile.map { fmt.costPerDistance($0) } ?? GasFormatter.dash)
                    statTile("12 months", fmt.money(yearStats.totalSpend))
                }

                // Details grid card
                GasCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            CapsLabel("Details")
                            Spacer()
                            Text("Optional")
                                .font(GasType.smallFont)
                                .foregroundColor(c.sub)
                        }

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(Array(specs.enumerated()), id: \.offset) { _, item in
                                Button {
                                    state.push(.vehicleEdit(v.id))
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        CapsLabel(item.0)
                                        Text(item.1 ?? "Add")
                                            .font(.gas(16, .bold))
                                            .foregroundColor(item.1 != nil ? c.ink : c.accText)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(c.bg)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if !recent.isEmpty {
                    CapsLabel("Recent fill-ups")
                        .padding(.top, 4)

                    VStack(spacing: 0) {
                        ForEach(Array(recent.enumerated()), id: \.element.id) { idx, f in
                            if idx > 0 { Hairline() }
                            Button {
                                state.push(.entryDetail(f.id))
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(CalendarDay.shortText(f.date, withYear: true))
                                            .font(GasType.bodyStrongFont)
                                            .foregroundColor(c.ink)
                                        Text("\(fmt.amountWithUnit(f.gallons, powertrain: v.powertrain)) @ \(fmt.unitPrice(f.pricePerGallon, powertrain: v.powertrain))")
                                            .font(GasType.smallFont)
                                            .foregroundColor(c.sub)
                                    }
                                    Spacer()
                                    Text(fmt.money(f.cost))
                                        .font(GasType.numSmallFont)
                                        .foregroundColor(c.ink)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(c.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                PrimaryButton(
                    text: v.isElectric ? "Log a charge for \(v.name)" : "Add a fill-up for \(v.name)",
                    icon: "arrow.right"
                ) {
                    state.selectFormVehicle(id: v.id)
                    state.goTop(.add)
                }

                Spacer().frame(height: 24)
            }
            .padding(.horizontal, ScreenPadding)
        }
        .statusBarCover()
    }

    private func statTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CapsLabel(label)
            Text(value)
                .font(.gas(21, .heavy, .rounded).monospacedDigit())
                .foregroundColor(c.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(c.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - VehicleEditView

public struct VehicleEditView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    public let vehicleId: Int64?

    @State private var power: Powertrain = .gas
    @State private var type: VehicleType = .car
    @State private var name: String = ""
    @State private var color: Int64 = VehicleColors.choices[0]
    @State private var make: String = ""
    @State private var model: String = ""
    @State private var yearText: String = ""
    @State private var tankText: String = ""
    @State private var fuelType: String? = nil
    @State private var startOdoText: String = ""
    @State private var moreOpen: Bool = false
    @State private var showErrors: Bool = false
    @State private var confirmDelete: Bool = false
    @State private var confirmClose: Bool = false
    @State private var loaded: Bool = false
    /// The page as it was opened, to see what was changed.
    @State private var opened: [String] = []
    @FocusState private var focus: InputField?

    private let fuelTypes = ["Gasoline", "Diesel", "Hybrid"]

    public init(vehicleId: Int64?) {
        self.vehicleId = vehicleId
    }

    private var existing: Vehicle? {
        vehicleId.flatMap { id in state.vehicles.first { $0.id == id } }
    }

    private var powerLocked: Bool {
        guard let existing = existing else { return false }
        return state.fillUps.contains { $0.vehicleId == existing.id }
    }

    private var cleanName: String {
        InputRules.cleanVehicleName(name)
    }

    private var nameError: String? {
        if cleanName.isEmpty { return "Give it a name" }
        if state.vehicles.contains(where: { $0.id != (existing?.id ?? -1) && $0.name.caseInsensitiveCompare(cleanName) == .orderedSame }) {
            return "You already have one called that"
        }
        return nil
    }

    private var yearError: String? {
        guard !yearText.isEmpty else { return nil }
        let newest = YearMonth.now().year + 2
        guard let year = Int(yearText), (1885...newest).contains(year) else { return "Between 1885 and \(newest)" }
        return nil
    }

    private var fields: [InputField] {
        guard moreOpen else { return [.name] }
        return [.name, .make, .model, .year, .tank, .odometer]
    }

    private var entered: [String] {
        [power.rawValue, type.rawValue, name, String(color), make, model, yearText, tankText, fuelType ?? "", startOdoText]
    }

    private func close() {
        focus = nil
        state.pop(.vehicleEdit(vehicleId))
    }

    private func save() {
        guard nameError == nil, yearError == nil else {
            showErrors = true
            if nameError == nil { moreOpen = true }
            focus = nameError != nil ? .name : .year
            return
        }
        let units = state.prefs.units
        func text(_ raw: String) -> String? {
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.isEmpty ? nil : clean
        }
        // A number that was not touched keeps its exact value: the page shows it rounded, in the chosen units.
        let tank: Double?
        if let old = existing, old.powertrain == power, tankText == shownTank(old) {
            tank = old.tankGallons
        } else {
            tank = InputRules.parseNumber(tankText).flatMap { value in
                guard value > 0 else { return nil }
                return power == .electric ? value : UnitsConverter.gallonsOf(volume: value, unit: units.volume)
            }
        }
        let odometer: Double?
        if let old = existing, startOdoText == shownOdometer(old) {
            odometer = old.startOdometerMiles
        } else {
            odometer = InputRules.parseNumber(startOdoText).flatMap { value in
                value > 0 ? UnitsConverter.milesOf(distance: value, unit: units.distance) : nil
            }
        }
        state.saveVehicle(Vehicle(
            id: existing?.id ?? 0,
            name: cleanName,
            type: type,
            color: color,
            make: text(make),
            model: text(model),
            year: Int(yearText),
            tankGallons: tank,
            fuelType: power == .gas ? fuelType : nil,
            startOdometerMiles: odometer,
            powertrain: power
        ))
        close()
    }

    private func shownTank(_ v: Vehicle) -> String {
        guard let tank = v.tankGallons else { return "" }
        let shown = v.isElectric ? tank : UnitsConverter.volumeOf(gallons: tank, unit: state.prefs.units.volume)
        return GasFormatter.inputString(shown, decimals: 1)
    }

    private func shownOdometer(_ v: Vehicle) -> String {
        v.startOdometerMiles.map { String(UnitsConverter.distanceOf(miles: $0, unit: state.prefs.units.distance).wholeNumber) } ?? ""
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                existing == nil ? "New vehicle" : "Edit vehicle",
                trailing: {
                    SquareIconButton(systemName: "xmark", label: "Close") {
                        if entered != opened { confirmClose = true } else { close() }
                    }
                }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Live preview
                    HStack {
                        Spacer()
                        VehicleArtView(type: type, color: Color(argb: color), electric: power == .electric)
                            .frame(width: 200)
                        Spacer()
                    }
                    .padding(.vertical, 16)
                    .background(c.soft)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    powertrainSection
                    typeSection

                    GasTextField(
                        value: $name,
                        label: "Name",
                        placeholder: "e.g. Honda",
                        error: showErrors ? nameError : nil,
                        focus: $focus,
                        field: .name
                    )

                    colorSection
                    moreSection

                    if existing != nil {
                        GhostButton(text: "Delete this vehicle", danger: true, fullWidth: true) {
                            confirmDelete = true
                        }
                    }
                }
                .padding(.horizontal, ScreenPadding)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)

            // The keyboard's bar has a button for this too.
            if focus == nil {
                PrimaryButton(text: existing == nil ? "Add to garage" : "Save changes", icon: "checkmark", action: save)
                    .padding(.horizontal, ScreenPadding)
                    .padding(.vertical, 12)
            }
        }
        .background(c.bg)
        .keyboardBar($focus, fields: fields, save: save)
        .onAppear(perform: load)
        .confirmationDialog("Leave without saving?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive, action: close)
            Button("Keep editing", role: .cancel) {}
        }
        .alert("Delete \(existing?.name ?? "vehicle")?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let id = existing?.id {
                    state.goTop(.garage)
                    state.deleteVehicle(id: id)
                }
            }
        } message: {
            let n = existing.flatMap { state.derived.stats[$0.id]?.fillUps } ?? 0
            Text(n == 0 ? "This can't be undone." : "This also deletes its \(AppState.count(n, "fill-up")). This can't be undone.")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let v = existing {
            power = v.powertrain
            type = v.type
            name = v.name
            color = v.color
            make = v.make ?? ""
            model = v.model ?? ""
            yearText = v.year.map(String.init) ?? ""
            tankText = shownTank(v)
            fuelType = v.fuelType
            startOdoText = shownOdometer(v)
            moreOpen = v.make != nil || v.model != nil || v.year != nil || v.tankGallons != nil || v.fuelType != nil || v.startOdometerMiles != nil
        } else {
            color = VehicleColors.forIndex(state.vehicles.count)
        }
        opened = entered
    }

    @ViewBuilder
    private var powertrainSection: some View {
        // Powertrain
        VStack(alignment: .leading, spacing: 8) {
            CapsLabel("Runs on")
            if powerLocked {
                Text("\(power.label) · can't be changed once a vehicle has fill-ups")
                    .font(GasType.bodyFont)
                    .foregroundColor(c.sub)
            } else {
                GasSegmented(
                    options: Powertrain.allCases.map(\.label),
                    selected: Powertrain.allCases.firstIndex(of: power) ?? 0
                ) { idx in
                    let next = Powertrain.allCases[idx]
                    if next != power {
                        power = next
                        tankText = ""
                        if next == .electric { fuelType = nil }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var typeSection: some View {
        // Vehicle type grid
        VStack(alignment: .leading, spacing: 8) {
            CapsLabel("Type")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(VehicleType.allCases, id: \.self) { t in
                    let on = t == type
                    Button {
                        type = t
                    } label: {
                        VStack(spacing: 4) {
                            VehicleArtView(type: t, color: on ? Color(argb: color) : Color(hex: 0x8895A0))
                                .frame(width: 68)
                            Text(t.label)
                                .font(GasType.tinyFont)
                                .foregroundColor(c.ink)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)
                        .background(on ? c.soft : c.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(on ? c.acc : Color.clear, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t.label)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private var colorSection: some View {
        // Color swatches
        VStack(alignment: .leading, spacing: 8) {
            CapsLabel("Color")
            GasFlowLayout(spacing: 10) {
                ForEach(Array(VehicleColors.choices.enumerated()), id: \.offset) { index, choice in
                    let on = choice == color
                    Button {
                        color = choice
                    } label: {
                        Circle()
                            .fill(Color(argb: choice))
                            .frame(width: 32, height: 32)
                            .padding(4)
                            .overlay(Circle().stroke(on ? c.ink : Color.clear, lineWidth: 3))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Color \(index + 1)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private var moreSection: some View {
        let units = state.prefs.units
        // More details
        VStack(alignment: .leading, spacing: 0) {
            DisclosureRow(
                title: "More details",
                summary: power == .electric ? "make, model, year, battery size" : "make, model, year, tank size",
                expanded: moreOpen,
                sidePadding: 4
            ) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    moreOpen.toggle()
                }
            }

            if moreOpen {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        GasTextField(value: $make, label: "Make", focus: $focus, field: .make)
                        GasTextField(value: $model, label: "Model", focus: $focus, field: .model)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        GasTextField(
                            value: Binding(
                                get: { yearText },
                                set: { yearText = String(InputRules.typedNumber($0, whole: true).prefix(4)) }
                            ),
                            label: "Year",
                            keyboardType: .numberPad,
                            error: showErrors ? yearError : nil,
                            focus: $focus,
                            field: .year
                        )
                        GasTextField(
                            value: Binding(
                                get: { tankText },
                                set: { tankText = InputRules.typedNumber($0) }
                            ),
                            label: power == .electric ? "Battery (kWh)" : "Tank size (\(units.volume.short))",
                            keyboardType: .decimalPad,
                            focus: $focus,
                            field: .tank
                        )
                    }
                    if power == .gas {
                        VStack(alignment: .leading, spacing: 6) {
                            CapsLabel("Fuel type")
                            ChipChoices(options: fuelTypes, selected: fuelType) { fuelType = $0 }
                        }
                    }
                    GasTextField(
                        value: Binding(
                            get: { startOdoText },
                            set: { startOdoText = InputRules.typedNumber($0) }
                        ),
                        label: "Starting odometer (\(units.distance.short))",
                        keyboardType: .decimalPad,
                        focus: $focus,
                        field: .odometer
                    )
                }
                .padding(.top, 4)
            }
        }
    }
}
