import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct HistoryView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var selectedTab: Int = 0
    @State private var searching: Bool = false
    @State private var query: String = ""
    @State private var filter: HistoryFilter = HistoryFilter()
    @State private var showFilterSheet: Bool = false

    public init() {}

    private var vehicles: [Vehicle] { state.vehicles }
    private var fillUps: [FillUp] { state.fillUps }
    private var fmt: GasFormatter { state.formatter }

    private var selectedVehicle: Vehicle? {
        guard selectedTab > 0, selectedTab - 1 < vehicles.count else { return nil }
        return vehicles[selectedTab - 1]
    }

    private var vehicleById: [Int64: Vehicle] {
        Dictionary(uniqueKeysWithValues: vehicles.map { ($0.id, $0) })
    }

    private var mpgMap: [Int64: Double] {
        Efficiency.mpgByFillUp(fillUps)
    }

    private var outlierHints: [Int64: OutlierHint] {
        Outliers.checkAll(all: fillUps, vehicles: vehicles)
    }

    private var scopedFillUps: [FillUp] {
        if let v = selectedVehicle {
            return fillUps.filter { $0.vehicleId == v.id }
        }
        return fillUps
    }

    private var filteredFillUps: [FillUp] {
        let outlierIds = Set(outlierHints.keys)
        return scopedFillUps
            .filter { f in
                let v = vehicleById[f.vehicleId]
                guard HistorySearch.matchesFilter(fillUp: f, vehicle: v, filter: filter, outlierIds: outlierIds) else {
                    return false
                }
                return HistorySearch.matches(fillUp: f, vehicle: v, query: query, formatter: fmt)
            }
            .sorted { a, b in
                if a.date != b.date { return a.date > b.date }
                return a.id > b.id
            }
    }

    private var groupedByMonth: [(ym: String, entries: [FillUp])] {
        let dict = Dictionary(grouping: filteredFillUps) { String($0.date.prefix(7)) }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!) }
    }

    private var isFiltering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || filter.hasActiveFilters
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                "History",
                subtitle: {
                    let countText: String = {
                        if isFiltering {
                            return "\(filteredFillUps.count) of \(scopedFillUps.count) fill-up" + (scopedFillUps.count == 1 ? "" : "s")
                        }
                        return fillUps.count == 1 ? "1 fill-up" : "\(fillUps.count) fill-ups"
                    }()
                    Text(countText)
                        .font(GasType.bodyStrongFont)
                        .foregroundColor(c.ink)
                },
                trailing: {
                    HStack(spacing: 8) {
                        if !fillUps.isEmpty {
                            SquareIconButton(
                                systemName: searching ? "xmark" : "magnifyingglass",
                                label: searching ? "Close search" : "Search"
                            ) {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    searching.toggle()
                                    if !searching { query = "" }
                                }
                            }
                            SquareIconButton(
                                systemName: "line.3.horizontal.decrease",
                                label: "Filter",
                                badge: filter.hasActiveFilters
                            ) {
                                showFilterSheet = true
                            }
                        }
                        SettingsButton { state.push(.settings) }
                    }
                }
            )

            if fillUps.isEmpty {
                Spacer()
                EmptyStateView(
                    title: "Nothing here yet",
                    bodyText: "Your fill-ups will be listed here, newest first."
                )
                Spacer()
            } else {
                if searching {
                    searchBar
                }

                if filter.hasActiveFilters {
                    activeFiltersStrip
                }

                TextTabs(
                    labels: ["All"] + vehicles.map(\.name),
                    selected: min(selectedTab, vehicles.count),
                    onSelect: { selectedTab = $0 }
                )

                if filteredFillUps.isEmpty {
                    Spacer()
                    EmptyStateView(
                        title: "No matches",
                        bodyText: "Try a vehicle, station, month, amount or note."
                    ) {
                        if filter.hasActiveFilters || !query.isEmpty {
                            GhostButton(text: "Clear filters") {
                                query = ""
                                filter = HistoryFilter()
                            }
                        }
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(groupedByMonth, id: \.ym) { group in
                            Section {
                                ForEach(group.entries) { f in
                                    historyRow(f)
                                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                        .listRowBackground(c.bg)
                                        .listRowSeparator(.hidden)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                state.deleteFillUp(id: f.id)
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                }
                            } header: {
                                monthHeader(ym: group.ym, entries: group.entries)
                                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                    .textCase(nil)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(c.bg)
                }
            }
        }
        .background(c.bg)
        .sheet(isPresented: $showFilterSheet) {
            HistoryFilterSheet(
                filter: $filter,
                stations: Array(Set(fillUps.compactMap(\.station).filter { !$0.isEmpty })).sorted(),
                grades: Array(Set(fillUps.compactMap(\.grade).filter { !$0.isEmpty })).sorted()
            )
            .environment(\.gasColors, c)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(c.sub)
            TextField(
                "",
                text: $query,
                prompt: Text("Station, month, amount, note").foregroundColor(c.sub.opacity(0.7))
            )
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(c.ink)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(c.sub)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(c.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, ScreenPadding)
        .padding(.bottom, 6)
    }

    private var activeFiltersStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let p = filter.powertrain {
                    GasPill(p.label)
                }
                if filter.outliersOnly {
                    GasPill("Outliers", warn: true)
                }
                if let st = filter.station {
                    GasPill(st, neutral: true)
                }
                if let gr = filter.grade {
                    GasPill(gr, neutral: true)
                }
                if let from = filter.fromDate {
                    GasPill("From \(from)", neutral: true)
                }
                if let to = filter.toDate {
                    GasPill("To \(to)", neutral: true)
                }
                Button("Clear") {
                    filter = HistoryFilter()
                }
                .font(GasType.smallFont)
                .foregroundColor(c.accText)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, ScreenPadding)
            .padding(.bottom, 6)
        }
    }

    private func monthHeader(ym: String, entries: [FillUp]) -> some View {
        let title: String = {
            if let parsed = YearMonth.parse(ym) {
                return "\(parsed.monthName(style: .full)) \(parsed.year)"
            }
            return ym
        }()
        let total = entries.reduce(0.0) { $0 + $1.cost }
        let suffix = entries.count == 1 ? "fill-up" : "fill-ups"
        return HStack(alignment: .lastTextBaseline) {
            Text(title)
                .font(GasType.itemTitleFont)
                .foregroundColor(c.ink)
            Spacer()
            Text("\(fmt.money(total)) · \(entries.count) \(suffix)")
                .font(GasType.smallFont)
                .foregroundColor(c.sub)
        }
        .padding(.horizontal, ScreenPadding)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .background(c.bg)
    }

    private func historyRow(_ f: FillUp) -> some View {
        let v = vehicleById[f.vehicleId]
        let power = v?.powertrain ?? .gas
        let value = mpgMap[f.id]
        let isOutlier = outlierHints[f.id] != nil

        return VStack(spacing: 0) {
            Hairline()
            Button {
                state.push(.entryDetail(f.id))
            } label: {
                HStack(spacing: 12) {
                    if let v = v {
                        VehicleArtView(type: v.type, color: Color(argb: v.color), electric: v.isElectric)
                            .frame(width: 48)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v?.name ?? "Unknown")
                            .font(GasType.itemTitleFont)
                            .foregroundColor(c.ink)
                            .lineLimit(1)
                        Text("\(shortDate(f.date)) · \(fmt.amountWithUnit(f.gallons, powertrain: power)) @ \(fmt.unitPrice(f.pricePerGallon, powertrain: power))")
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(fmt.money(f.cost))
                            .font(GasType.numSmallFont)
                            .foregroundColor(c.ink)
                        if isOutlier {
                            let eff = value.map { fmt.efficiencyFull(canonical: $0, powertrain: power) } ?? ""
                            GasPill("\(eff) · check", warn: true)
                        } else if let value = value {
                            GasPill(fmt.efficiencyFull(canonical: value, powertrain: power), neutral: true)
                        } else if !f.fullTank {
                            GasPill(power == .electric ? "Partial charge" : "Partial fill", neutral: true)
                        }
                    }
                }
                .padding(.horizontal, ScreenPadding)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func shortDate(_ dateStr: String) -> String {
        guard let d = AnalyticsEngine.parseDate(dateStr) else { return dateStr }
        let df = DateFormatter()
        df.dateFormat = "MMM d"
        df.timeZone = TimeZone(secondsFromGMT: 0)
        return df.string(from: d)
    }
}

// MARK: - Advanced History Filter Sheet

private struct HistoryFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.gasColors) private var c
    @Binding var filter: HistoryFilter
    let stations: [String]
    let grades: [String]

    @State private var useFromDate: Bool = false
    @State private var fromDate: Date = Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date()
    @State private var useToDate: Bool = false
    @State private var toDate: Date = Date()

    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        CapsLabel("Powertrain")
                        GasSegmented(
                            options: ["All", "Gas", "Electric"],
                            selected: filter.powertrain == nil ? 0 : (filter.powertrain == .gas ? 1 : 2)
                        ) { idx in
                            filter.powertrain = idx == 0 ? nil : (idx == 1 ? .gas : .electric)
                        }
                    }

                    ToggleRow(
                        title: "Outliers only",
                        subtitle: "Show fill-ups flagged as unusual",
                        isOn: $filter.outliersOnly,
                        flush: true
                    )

                    if !stations.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CapsLabel("Station / Charger")
                            ChipChoices(options: stations, selected: filter.station) {
                                filter.station = $0
                            }
                        }
                    }

                    if !grades.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CapsLabel("Grade / Charge type")
                            ChipChoices(options: grades, selected: filter.grade) {
                                filter.grade = $0
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        CapsLabel("Date range")
                        ToggleRow(title: "Start date", subtitle: nil, isOn: $useFromDate, flush: true)
                        if useFromDate {
                            DatePicker("From", selection: $fromDate, displayedComponents: [.date])
                                .datePickerStyle(.compact)
                        }
                        ToggleRow(title: "End date", subtitle: nil, isOn: $useToDate, flush: true)
                        if useToDate {
                            DatePicker("To", selection: $toDate, displayedComponents: [.date])
                                .datePickerStyle(.compact)
                        }
                    }

                    HStack(spacing: 12) {
                        GhostButton(text: "Reset", fullWidth: true) {
                            filter = HistoryFilter()
                            useFromDate = false
                            useToDate = false
                        }
                        PrimaryButton(text: "Apply", icon: "checkmark") {
                            filter.fromDate = useFromDate ? Self.isoFormatter.string(from: fromDate) : nil
                            filter.toDate = useToDate ? Self.isoFormatter.string(from: toDate) : nil
                            dismiss()
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(ScreenPadding)
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("Filter history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                if let from = filter.fromDate, let d = AnalyticsEngine.parseDate(from) {
                    useFromDate = true
                    fromDate = d
                }
                if let to = filter.toDate, let d = AnalyticsEngine.parseDate(to) {
                    useToDate = true
                    toDate = d
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Dedicated EntryDetailView

public struct EntryDetailView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    public let entryId: Int64

    @State private var confirmDelete: Bool = false
    @State private var dismissedHint: Bool = false
    @State private var extrasOpen: Bool = false
    @State private var initializedExtras: Bool = false

    public init(entryId: Int64) {
        self.entryId = entryId
    }

    private var fillUp: FillUp? {
        state.fillUps.first { $0.id == entryId }
    }

    public var body: some View {
        Group {
            if let f = fillUp {
                detailBody(for: f)
            } else {
                VStack {
                    SettingsHeader("Entry") { state.pop() }
                    Spacer()
                }
                .onAppear { state.pop() }
            }
        }
        .background(c.bg)
    }

    private func detailBody(for f: FillUp) -> some View {
        let fmt = state.formatter
        let units = state.prefs.units
        let vehicle = state.vehicles.first { $0.id == f.vehicleId }
        let power = vehicle?.powertrain ?? .gas
        let electric = power == .electric
        let mpgMap = Efficiency.mpgByFillUp(state.fillUps)
        let mpg = mpgMap[f.id]
        let sameKindEntries = Outliers.sameKind(all: state.fillUps, vehicles: state.vehicles, vehicleId: f.vehicleId)
        let hint = Outliers.check(f, all: sameKindEntries, mpgById: mpgMap)
        let suggested = hint?.suggestedVehicleId.flatMap { sid in state.vehicles.first { $0.id == sid } }

        let longDate: String = {
            guard let d = AnalyticsEngine.parseDate(f.date) else { return f.date }
            let df = DateFormatter()
            df.dateStyle = .full
            df.timeZone = TimeZone(secondsFromGMT: 0)
            return df.string(from: d)
        }()

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Top action bar
                HStack(spacing: 10) {
                    SquareIconButton(systemName: "chevron.left", label: "Back") { state.pop() }
                    Spacer()
                    SquareIconButton(systemName: "pencil", label: "Edit") { state.startEdit(fillUpId: f.id) }
                    SquareIconButton(systemName: "trash", label: "Delete") { confirmDelete = true }
                }
                .padding(.top, 14)

                // Vehicle hero header
                HStack(spacing: 14) {
                    if let vehicle = vehicle {
                        VehicleArtView(type: vehicle.type, color: Color(argb: vehicle.color), electric: electric)
                            .frame(width: 88)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(vehicle?.name ?? "Unknown vehicle")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundColor(c.ink)
                        Text(longDate)
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                    }
                }
                .padding(.top, 4)

                // Outlier hint card
                if let hint = hint, !dismissedHint {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(c.warn)
                            Text("This looks different from usual")
                                .font(GasType.bodyStrongFont)
                                .foregroundColor(c.warn)
                        }

                        let lead = mpg.map { fmt.efficiencyFull(canonical: $0, powertrain: power) } ?? "This fill-up"
                        let usualEff = fmt.efficiencyFull(canonical: hint.typicalMpg, powertrain: power)
                        let usualAmt = fmt.amountWithUnit(hint.typicalGallons, powertrain: power)
                        let extra = suggested.map { " It matches your \($0.name) better." } ?? ""
                        Text("\(lead) on \(fmt.amountWithUnit(f.gallons, powertrain: power)) is far from \(vehicle?.name ?? "this vehicle")'s usual \(usualEff) on \(usualAmt).\(extra)")
                            .font(GasType.bodyFont)
                            .foregroundColor(c.ink)

                        HStack(spacing: 8) {
                            if let suggested = suggested {
                                Button {
                                    var moved = f
                                    moved.vehicleId = suggested.id
                                    state.updateFillUp(moved)
                                    state.showToast("Moved to \(suggested.name)")
                                } label: {
                                    Text("Move to \(suggested.name)")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(c.bg)
                                        .padding(.horizontal, 14)
                                        .frame(height: 38)
                                        .background(c.ink)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                dismissedHint = true
                            } label: {
                                Text("Keep as \(vehicle?.name ?? "is")")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(c.ink)
                                    .padding(.horizontal, 12)
                                    .frame(height: 38)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(c.warnBg)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Core stats card
                VStack(spacing: 0) {
                    keyValueRow("Total", fmt.money(f.cost))
                    keyValueRow(electric ? "Energy" : units.volume.long.capitalized, fmt.amountWithUnit(f.gallons, powertrain: power))
                    keyValueRow("Price per \(fmt.energyUnit(power))", fmt.unitPrice(f.pricePerGallon, powertrain: power))
                    keyValueRow("Trip distance", f.tripMiles > 0 ? fmt.distanceWithUnit(f.tripMiles) : GasFormatter.dash)
                    keyValueRow(
                        electric ? "Efficiency" : "Mileage",
                        mpg.map { fmt.efficiencyFull(canonical: $0, powertrain: power) }
                            ?? (!f.fullTank ? (electric ? "Partial charge" : "Partial fill") : GasFormatter.dash),
                        last: true
                    )
                }
                .padding(.horizontal, 16)
                .background(c.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                DisclosureRow(
                    title: "More details",
                    summary: electric ? "odometer, charger, speed, notes" : "odometer, station, octane, notes",
                    expanded: extrasOpen,
                    sidePadding: 4
                ) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        extrasOpen.toggle()
                    }
                }

                if extrasOpen {
                    VStack(spacing: 0) {
                        keyValueRow("Odometer", f.odometerMiles.map { fmt.distanceWithUnit($0, decimals: 0) } ?? "Not recorded")
                        keyValueRow(electric ? "Charged to full" : "Full tank", f.fullTank ? "Yes" : "No")
                        if f.skippedPrevious {
                            keyValueRow(electric ? "Previous charge" : "Previous fill-up", "Missed")
                        }
                        keyValueRow(power.stationLabel, f.station ?? "Not recorded")
                        keyValueRow(power.gradeLabel, f.grade ?? "Not recorded")
                        keyValueRow(power.ratingLabel, f.rating ?? "Not recorded")
                        keyValueRow("Notes", f.notes ?? "None", last: true)
                    }
                    .padding(.horizontal, 16)
                    .background(c.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                Spacer().frame(height: 24)
            }
            .padding(.horizontal, ScreenPadding)
        }
        .onAppear {
            if !initializedExtras {
                extrasOpen = f.odometerMiles != nil || f.station != nil || f.grade != nil || f.rating != nil || f.notes != nil || !f.fullTank || f.skippedPrevious
                initializedExtras = true
            }
        }
        .alert("Delete this fill-up?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                state.deleteFillUp(id: f.id)
                state.pop()
            }
        } message: {
            Text("\(longDate) for \(fmt.money(f.cost)) will be removed.")
        }
    }

    private func keyValueRow(_ label: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Text(label)
                    .font(GasType.bodyFont)
                    .foregroundColor(c.sub)
                Spacer()
                Text(value)
                    .font(GasType.bodyStrongFont)
                    .foregroundColor(c.ink)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 13)
            if !last { Hairline() }
        }
    }
}
