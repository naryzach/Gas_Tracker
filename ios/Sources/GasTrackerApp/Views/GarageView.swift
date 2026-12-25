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
                    let n = state.vehicles.count
                    Text(n == 1 ? "1 vehicle" : "\(n) vehicles")
                        .font(GasType.bodyStrongFont)
                        .foregroundColor(c.ink)
                },
                trailing: { SettingsButton { state.push(.settings) } }
            )

            ScrollView {
                VStack(spacing: 14) {
                    ForEach(state.vehicles) { v in
                        let vFillUps = state.fillUps.filter { $0.vehicleId == v.id }
                        let stats = Stats.compute(for: vFillUps)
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
                                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                                        .foregroundColor(c.ink)
                                        .lineLimit(1)
                                    Text("\(v.typeLabel) · \(stats.fillUps) fill-up" + (stats.fillUps == 1 ? "" : "s"))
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
                                .font(.system(size: 16, weight: .bold))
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
        state.vehicles.first { $0.id == vehicleId }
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
                .onAppear { state.pop() }
            }
        }
        .background(c.bg)
    }

    private func detailContent(for v: Vehicle) -> some View {
        let fmt = state.formatter
        let mine = state.fillUps.filter { $0.vehicleId == v.id }
        let stats = Stats.compute(for: mine)
        let yearMonths = AnalyticsEngine.lastMonths(count: 12)
        let yearStats = Stats.compute(for: AnalyticsEngine.inRange(fillUps: mine, months: yearMonths))
        let recent = mine.sorted { a, b in a.date != b.date ? a.date > b.date : a.id > b.id }.prefix(5)

        let specs: [(String, String?)] = v.isElectric
            ? [
                ("Make", v.make),
                ("Model", v.model),
                ("Year", v.year.map(String.init)),
                ("Battery", v.tankGallons.map { fmt.amountWithUnit($0, powertrain: .electric) }),
                ("Odometer", v.startOdometerMiles.map { fmt.distanceWithUnit($0, decimals: 0) })
            ]
            : [
                ("Make", v.make),
                ("Model", v.model),
                ("Year", v.year.map(String.init)),
                ("Tank size", v.tankGallons.map { fmt.volumeWithUnit($0) }),
                ("Fuel", v.fuelType),
                ("Odometer", v.startOdometerMiles.map { fmt.distanceWithUnit($0, decimals: 0) })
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
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundColor(c.ink)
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
                                            .font(.system(size: 16, weight: .bold))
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
                                        Text(formatFullDate(f.date))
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
    }

    private func statTile(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CapsLabel(label)
            Text(value)
                .font(.system(size: 21, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundColor(c.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(c.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func formatFullDate(_ dateStr: String) -> String {
        guard let d = AnalyticsEngine.parseDate(dateStr) else { return dateStr }
        let df = DateFormatter()
        df.dateFormat = "MMM d, yyyy"
        df.timeZone = TimeZone(secondsFromGMT: 0)
        return df.string(from: d)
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
    @State private var loaded: Bool = false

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

    public var body: some View {
        let units = state.prefs.units
        VStack(spacing: 0) {
            ScreenHeader(
                existing == nil ? "New vehicle" : "Edit vehicle",
                trailing: {
                    SquareIconButton(systemName: "xmark", label: "Close") { state.pop() }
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
                            }
                        }
                    }

                    GasTextField(
                        value: $name,
                        label: "Name",
                        placeholder: "e.g. Honda",
                        error: showErrors ? nameError : nil
                    )

                    // Color swatches
                    VStack(alignment: .leading, spacing: 8) {
                        CapsLabel("Color")
                        HStack(spacing: 10) {
                            ForEach(VehicleColors.choices, id: \.self) { choice in
                                let on = choice == color
                                Button {
                                    color = choice
                                } label: {
                                    Circle()
                                        .fill(Color(argb: choice))
                                        .frame(width: 32, height: 32)
                                        .overlay(
                                            Circle()
                                                .stroke(on ? c.ink : Color.clear, lineWidth: 3)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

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
                                    GasTextField(value: $make, label: "Make")
                                    GasTextField(value: $model, label: "Model")
                                }
                                HStack(spacing: 10) {
                                    GasTextField(
                                        value: Binding(
                                            get: { yearText },
                                            set: { yearText = String($0.filter(\.isNumber).prefix(4)) }
                                        ),
                                        label: "Year",
                                        keyboardType: .numberPad
                                    )
                                    GasTextField(
                                        value: Binding(
                                            get: { tankText },
                                            set: { tankText = $0.filter { $0.isNumber || $0 == "." || $0 == "," } }
                                        ),
                                        label: power == .electric ? "Battery size (kWh)" : "Tank size (\(units.volume.short))",
                                        keyboardType: .decimalPad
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
                                        set: { startOdoText = $0.filter { $0.isNumber || $0 == "." || $0 == "," } }
                                    ),
                                    label: "Starting odometer (\(units.distance.short))",
                                    keyboardType: .decimalPad
                                )
                            }
                            .padding(.top, 4)
                        }
                    }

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

            PrimaryButton(text: existing == nil ? "Add to garage" : "Save changes", icon: "checkmark") {
                if nameError != nil {
                    showErrors = true
                    return
                }
                let tankCanon: Double? = InputRules.parseNumber(tankText).flatMap { val in
                    guard val > 0 else { return nil }
                    return power == .electric ? val : UnitsConverter.gallonsOf(volume: val, unit: units.volume)
                }
                let odoCanon: Double? = InputRules.parseNumber(startOdoText).flatMap { val in
                    guard val > 0 else { return nil }
                    return UnitsConverter.milesOf(distance: val, unit: units.distance)
                }
                let saved = Vehicle(
                    id: existing?.id ?? 0,
                    name: cleanName,
                    type: type,
                    color: color,
                    make: make.trimmingCharacters(in: .whitespaces).isEmpty ? nil : make.trimmingCharacters(in: .whitespaces),
                    model: model.trimmingCharacters(in: .whitespaces).isEmpty ? nil : model.trimmingCharacters(in: .whitespaces),
                    year: Int(yearText),
                    tankGallons: tankCanon,
                    fuelType: power == .gas ? fuelType : nil,
                    startOdometerMiles: odoCanon,
                    powertrain: power
                )
                state.saveVehicle(saved)
                state.pop()
            }
            .padding(.horizontal, ScreenPadding)
            .padding(.vertical, 12)
        }
        .background(c.bg)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let units = state.prefs.units
            if let v = existing {
                power = v.powertrain
                type = v.type
                name = v.name
                color = v.color
                make = v.make ?? ""
                model = v.model ?? ""
                yearText = v.year.map(String.init) ?? ""
                if let t = v.tankGallons {
                    let shown = v.isElectric ? t : UnitsConverter.volumeOf(gallons: t, unit: units.volume)
                    tankText = GasFormatter.inputString(shown, decimals: 1)
                }
                fuelType = v.fuelType
                if let odo = v.startOdometerMiles {
                    startOdoText = String(Int(UnitsConverter.distanceOf(miles: odo, unit: units.distance).rounded()))
                }
                moreOpen = v.make != nil || v.model != nil || v.year != nil || v.tankGallons != nil || v.fuelType != nil || v.startOdometerMiles != nil
            } else {
                color = VehicleColors.forIndex(state.vehicles.count)
            }
        }
        .alert("Delete \(existing?.name ?? "vehicle")?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                if let id = existing?.id {
                    state.deleteVehicle(id: id)
                    state.goTop(.garage)
                }
            }
        } message: {
            Text("This also deletes all of its fill-ups. This can't be undone.")
        }
    }
}
