import SwiftUI
#if canImport(GasTrackerKit)
import GasTrackerKit
#endif

public struct HistoryView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.gasColors) private var c

    @State private var selectedId: Int64? = nil
    @State private var searching: Bool = false
    @State private var query: String = ""
    @State private var filter: HistoryFilter = HistoryFilter()
    @State private var showFilterSheet: Bool = false
    @FocusState private var searchFocused: Bool

    public init() {}

    private var fmt: GasFormatter { state.formatter }

    /// nil when all are shown, also after the chosen one was deleted.
    private var selectedVehicle: Vehicle? {
        selectedId.flatMap { state.derived.vehicleById[$0] }
    }

    private struct Month: Identifiable {
        let id: String
        var entries: [FillUp]
    }

    /// What the page shows at the moment, worked out once each time it is drawn.
    private struct Shown {
        var total = 0
        var count = 0
        var months: [Month] = []
    }

    private func filtered(_ derived: AppState.Derived) -> Shown {
        var result = Shown()
        let vehicleId = selectedVehicle?.id
        let outlierIds = Set(derived.outliers.keys)
        let words = HistorySearch.words(query)
        for f in derived.newest where vehicleId == nil || f.vehicleId == vehicleId {
            result.total += 1
            guard HistorySearch.matchesFilter(fillUp: f, vehicle: derived.vehicleById[f.vehicleId], filter: filter, outlierIds: outlierIds),
                  HistorySearch.matches(text: derived.searchText[f.id] ?? "", words: words)
            else { continue }
            result.count += 1
            let month = String(f.date.prefix(7))
            if result.months.last?.id == month {
                result.months[result.months.count - 1].entries.append(f)
            } else {
                result.months.append(Month(id: month, entries: [f]))
            }
        }
        return result
    }

    private var isFiltering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || filter.hasActiveFilters
    }

    private func toggleSearch() {
        withAnimation(.easeInOut(duration: 0.18)) {
            searching.toggle()
            if !searching { query = "" }
        }
        // The field is there only after the page was drawn again.
        DispatchQueue.main.async { searchFocused = searching }
    }

    public var body: some View {
        let derived = state.derived
        let shown = filtered(derived)
        VStack(spacing: 0) {
            ScreenHeader(
                "History",
                subtitle: {
                    Text((isFiltering ? "\(shown.count) of " : "") + AppState.count(shown.total, "fill-up"))
                        .font(GasType.bodyStrongFont)
                        .foregroundColor(c.ink)
                },
                trailing: {
                    HStack(spacing: 8) {
                        if !derived.newest.isEmpty {
                            SquareIconButton(
                                systemName: searching ? "xmark" : "magnifyingglass",
                                label: searching ? "Close search" : "Search",
                                action: toggleSearch
                            )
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

            if derived.newest.isEmpty {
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

                VehicleFilterTabs(
                    vehicles: state.vehicles,
                    selectedId: Binding(get: { selectedVehicle?.id }, set: { selectedId = $0 })
                )

                if shown.months.isEmpty {
                    Spacer()
                    EmptyStateView(
                        title: isFiltering ? "No matches" : "Nothing here yet",
                        bodyText: isFiltering
                            ? "Try a vehicle, station, month, amount or note."
                            : "\(selectedVehicle?.name ?? "This vehicle") has no fill-ups yet."
                    ) {
                        if isFiltering {
                            GhostButton(text: "Clear filters") {
                                query = ""
                                filter = HistoryFilter()
                            }
                        }
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(shown.months) { group in
                            Section {
                                ForEach(group.entries) { f in
                                    historyRow(f, derived)
                                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                        .listRowBackground(c.bg)
                                        .listRowSeparator(.hidden)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            // Only red, without the role "destructive": with it the system takes the row away
                                            // on its own. When the fill-ups change in the middle of that, the list can miscount
                                            // its rows and the app crashes. So the fill-up goes after the swipe has ended.
                                            Button {
                                                let id = f.id
                                                DispatchQueue.main.async {
                                                    withAnimation { state.deleteFillUp(id: id) }
                                                }
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                            .tint(.red)
                                        }
                                }
                            } header: {
                                monthHeader(ym: group.id, entries: group.entries)
                                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                    .textCase(nil)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    .background(c.bg)
                }
            }
        }
        .background(c.bg)
        .sheet(isPresented: $showFilterSheet) {
            HistoryFilterSheet(
                filter: filter,
                stations: Self.names(derived.newest.compactMap(\.station)),
                grades: Self.names(derived.newest.compactMap(\.grade)),
                onApply: { filter = $0 }
            )
            .environment(\.gasColors, c)
        }
    }

    private static func names(_ all: [String]) -> [String] {
        Set(all.filter { !$0.isEmpty }).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.gas(15, .semibold))
                .foregroundColor(c.sub)
                .accessibilityHidden(true)
            TextField(
                "",
                text: $query,
                prompt: Text("Station, month, amount, note").foregroundColor(c.sub.opacity(0.7))
            )
            .font(.gas(16, .medium))
            .foregroundColor(c.ink)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .submitLabel(.search)
            .focused($searchFocused)
            .accessibilityLabel("Search")

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(c.sub)
                        .frame(width: 32, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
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
                    GasPill("From \(CalendarDay.shortText(from, withYear: true))", neutral: true)
                }
                if let to = filter.toDate {
                    GasPill("To \(CalendarDay.shortText(to, withYear: true))", neutral: true)
                }
                Button {
                    filter = HistoryFilter()
                } label: {
                    Text("Clear")
                        .font(GasType.bodyStrongFont)
                        .foregroundColor(c.accText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear filters")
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
        return HStack(alignment: .lastTextBaseline) {
            Text(title)
                .font(GasType.itemTitleFont)
                .foregroundColor(c.ink)
            Spacer()
            Text("\(fmt.money(total)) · \(AppState.count(entries.count, "fill-up"))")
                .font(GasType.smallFont)
                .foregroundColor(c.sub)
        }
        .padding(.horizontal, ScreenPadding)
        .padding(.top, 16)
        .padding(.bottom, 6)
        .background(c.bg)
    }

    private func historyRow(_ f: FillUp, _ derived: AppState.Derived) -> some View {
        let v = derived.vehicleById[f.vehicleId]
        let power = v?.powertrain ?? .gas
        let value = derived.mpg[f.id]
        let isOutlier = derived.outliers[f.id] != nil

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
                        Text("\(CalendarDay.shortText(f.date)) · \(fmt.amountWithUnit(f.gallons, powertrain: power)) @ \(fmt.unitPrice(f.pricePerGallon, powertrain: power))")
                            .font(GasType.smallFont)
                            .foregroundColor(c.sub)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(fmt.money(f.cost))
                            .font(GasType.numSmallFont)
                            .foregroundColor(c.ink)
                        if isOutlier {
                            let eff = value.map { fmt.efficiencyFull(canonical: $0, powertrain: power) + " · " } ?? ""
                            GasPill("\(eff)check", warn: true)
                        } else if let value = value {
                            GasPill(fmt.efficiencyFull(canonical: value, powertrain: power), neutral: true)
                        } else if !f.fullTank {
                            GasPill(power == .electric ? "Partial charge" : "Partial fill", neutral: true)
                        }
                    }
                    .layoutPriority(1)
                }
                .padding(.horizontal, ScreenPadding)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Advanced History Filter Sheet

private struct HistoryFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.gasColors) private var c
    let stations: [String]
    let grades: [String]
    let onApply: (HistoryFilter) -> Void

    // Nothing changes on the page behind until Apply.
    @State private var draft: HistoryFilter
    @State private var useFromDate: Bool
    @State private var fromDate: Date
    @State private var useToDate: Bool
    @State private var toDate: Date

    init(filter: HistoryFilter, stations: [String], grades: [String], onApply: @escaping (HistoryFilter) -> Void) {
        self.stations = stations
        self.grades = grades
        self.onApply = onApply
        let from = filter.fromDate.flatMap { CalendarDay.date(from: $0) }
        let to = filter.toDate.flatMap { CalendarDay.date(from: $0) }
        _draft = State(initialValue: filter)
        _useFromDate = State(initialValue: from != nil)
        _fromDate = State(initialValue: from ?? Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date())
        _useToDate = State(initialValue: to != nil)
        _toDate = State(initialValue: to ?? Date())
    }

    private func apply() {
        var from = useFromDate ? CalendarDay.text(from: fromDate) : nil
        var to = useToDate ? CalendarDay.text(from: toDate) : nil
        if let first = from, let last = to, first > last { (from, to) = (last, first) }
        draft.fromDate = from
        draft.toDate = to
        onApply(draft)
        dismiss()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        CapsLabel("Powertrain")
                        GasSegmented(
                            options: ["All", "Gas", "Electric"],
                            selected: draft.powertrain == nil ? 0 : (draft.powertrain == .gas ? 1 : 2)
                        ) { idx in
                            draft.powertrain = idx == 0 ? nil : (idx == 1 ? .gas : .electric)
                        }
                    }

                    ToggleRow(
                        title: "Outliers only",
                        subtitle: "Show fill-ups flagged as unusual",
                        isOn: $draft.outliersOnly,
                        flush: true
                    )

                    if !stations.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CapsLabel("Station / Charger")
                            ChipChoices(options: stations, selected: draft.station) { draft.station = $0 }
                        }
                    }

                    if !grades.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            CapsLabel("Grade / Charge type")
                            ChipChoices(options: grades, selected: draft.grade) { draft.grade = $0 }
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
                }
                .padding(ScreenPadding)
            }
            // Always in sight, however long the lists of stations are.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Hairline()
                    HStack(spacing: 12) {
                        GhostButton(text: "Reset") {
                            draft = HistoryFilter()
                            useFromDate = false
                            useToDate = false
                        }
                        PrimaryButton(text: "Apply", icon: "checkmark", action: apply)
                    }
                    .padding(.horizontal, ScreenPadding)
                    .padding(.vertical, 12)
                }
                .background(c.bg.ignoresSafeArea())
            }
            .background(c.bg.ignoresSafeArea())
            .navigationTitle("Filter history")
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
        state.derived.newest.first { $0.id == entryId }
    }

    public var body: some View {
        Group {
            if let f = fillUp {
                detailBody(for: f)
            } else {
                VStack {
                    SettingsHeader("Fill-up") { state.pop() }
                    Spacer()
                }
                // It was deleted.
                .onAppear { state.pop(.entryDetail(entryId)) }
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
        let mpg = state.derived.mpg[f.id]
        let hint = state.derived.outliers[f.id]
        let suggested = hint?.suggestedVehicleId.flatMap { sid in state.vehicles.first { $0.id == sid } }

        let longDate = CalendarDay.longText(f.date)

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
                            .font(.gas(26, .heavy, .rounded))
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
                                .accessibilityHidden(true)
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
                                        .font(.gas(13, .bold))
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
                                    .font(.gas(13, .bold))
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
        .statusBarCover()
        .onAppear {
            if !initializedExtras {
                extrasOpen = f.odometerMiles != nil || f.station != nil || f.grade != nil || f.rating != nil || f.notes != nil || !f.fullTank || f.skippedPrevious
                initializedExtras = true
            }
        }
        .alert("Delete this fill-up?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                state.pop(.entryDetail(f.id))
                state.deleteFillUp(id: f.id)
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
            .accessibilityElement(children: .combine)
            if !last { Hairline() }
        }
    }
}
