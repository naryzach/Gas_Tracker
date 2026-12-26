import Foundation

public enum ThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system = "SYSTEM"
    case light = "LIGHT"
    case dark = "DARK"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public static func fromBackupName(_ name: String?) -> ThemeMode {
        guard let upper = name?.uppercased() else { return .system }
        return ThemeMode(rawValue: upper) ?? .system
    }
}

public enum PaletteId: String, Codable, CaseIterable, Identifiable, Sendable {
    case sport = "SPORT"
    case fresh = "FRESH"
    case ocean = "OCEAN"
    case lime = "LIME"
    case berry = "BERRY"
    case graphite = "GRAPHITE"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .sport: return "Sport"
        case .fresh: return "Fresh"
        case .ocean: return "Ocean"
        case .lime: return "Lime"
        case .berry: return "Berry"
        case .graphite: return "Graphite"
        }
    }

    public static func fromBackupName(_ name: String?) -> PaletteId {
        guard let upper = name?.uppercased() else { return .sport }
        return PaletteId(rawValue: upper) ?? .sport
    }
}

public enum OptionKind: String, Codable, CaseIterable, Sendable {
    case grade = "grade"
    case rating = "rating"
    case station = "station"
}

/// Customizable choice lists for fuel grades, octane/charging speed, and saved stations/chargers.
public struct ChoiceLists: Codable, Equatable, Sendable {
    public static let maxItems = 24
    public static let maxLength = 24

    private var custom: [String: [String]]

    public init(custom: [String: [String]] = [:]) {
        self.custom = custom
    }

    public static func key(_ power: Powertrain, _ kind: OptionKind) -> String {
        "\(power.rawValue).\(kind.rawValue)"
    }

    public static let coreKeys: [(Powertrain, OptionKind)] = Powertrain.allCases.flatMap { p in
        [OptionKind.grade, OptionKind.rating].map { k in (p, k) }
    }

    public static let allKeys: [(Powertrain, OptionKind)] = Powertrain.allCases.flatMap { p in
        OptionKind.allCases.map { k in (p, k) }
    }

    public static func defaults(for power: Powertrain, kind: OptionKind) -> [String] {
        switch kind {
        case .grade: return power.defaultGrades
        case .rating: return power.defaultRatings
        case .station: return []
        }
    }

    public static func clean(_ text: String) -> String? {
        let collapsed = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let clipped = String(collapsed.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
        return clipped.isEmpty ? nil : clipped
    }

    public static func withSelected(_ options: [String], selected: String?) -> [String] {
        guard let selected = selected, !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return options
        }
        if options.contains(where: { $0.caseInsensitiveCompare(selected) == .orderedSame }) {
            return options
        }
        return options + [selected]
    }

    public func of(_ power: Powertrain, _ kind: OptionKind) -> [String] {
        custom[Self.key(power, kind)] ?? Self.defaults(for: power, kind: kind)
    }

    public func isCustom(_ power: Powertrain, _ kind: OptionKind) -> Bool {
        custom[Self.key(power, kind)] != nil
    }

    public func added(_ power: Powertrain, _ kind: OptionKind, text: String) -> ChoiceLists {
        guard let item = Self.clean(text) else { return self }
        let current = of(power, kind)
        if current.count >= Self.maxItems || current.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) {
            return self
        }
        var next = custom
        next[Self.key(power, kind)] = current + [item]
        return ChoiceLists(custom: next)
    }

    public func removed(_ power: Powertrain, _ kind: OptionKind, item: String) -> ChoiceLists {
        let current = of(power, kind)
        let filtered = current.filter { $0.caseInsensitiveCompare(item) != .orderedSame }
        guard filtered.count != current.count else { return self }
        var next = custom
        next[Self.key(power, kind)] = filtered
        return ChoiceLists(custom: next)
    }

    public func reset(_ power: Powertrain, _ kind: OptionKind) -> ChoiceLists {
        var next = custom
        next.removeValue(forKey: Self.key(power, kind))
        return ChoiceLists(custom: next)
    }

    public func customLists() -> [String: [String]] {
        custom
    }

    public static func fromSaved(_ saved: [String: [String]]) -> ChoiceLists {
        let valid = Set(allKeys.map { key($0.0, $0.1) })
        var cleaned: [String: [String]] = [:]
        for (k, items) in saved where valid.contains(k) {
            var seen = Set<String>()
            var result: [String] = []
            for raw in items {
                guard let item = clean(raw) else { continue }
                let lower = item.lowercased()
                if !seen.contains(lower) {
                    seen.insert(lower)
                    result.append(item)
                    if result.count >= maxItems { break }
                }
            }
            cleaned[k] = result
        }
        return ChoiceLists(custom: cleaned)
    }
}

public struct AppPrefs: Codable, Equatable, Sendable {
    public var themeMode: ThemeMode
    public var palette: PaletteId
    public var wallpaperColors: Bool
    public var units: UnitSettings
    public var currency: CurrencySetting
    public var openDetailsByDefault: Bool
    public var odometerByDefault: Bool
    public var choices: ChoiceLists
    public var lastVehicleId: Int64

    public init(
        themeMode: ThemeMode = .system,
        palette: PaletteId = .sport,
        wallpaperColors: Bool = false,
        units: UnitSettings = UnitSettings(),
        currency: CurrencySetting = CurrencySetting(),
        openDetailsByDefault: Bool = false,
        odometerByDefault: Bool = false,
        choices: ChoiceLists = ChoiceLists(),
        lastVehicleId: Int64 = 0
    ) {
        self.themeMode = themeMode
        self.palette = palette
        self.wallpaperColors = wallpaperColors
        self.units = units
        self.currency = currency
        self.openDetailsByDefault = openDetailsByDefault
        self.odometerByDefault = odometerByDefault
        self.choices = choices
        self.lastVehicleId = lastVehicleId
    }

    /// A setting that is missing or unknown gets its usual value, and the others are kept.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            themeMode: c.value(.themeMode) ?? .system,
            palette: c.value(.palette) ?? .sport,
            wallpaperColors: c.value(.wallpaperColors) ?? false,
            units: c.value(.units) ?? UnitSettings(),
            currency: c.value(.currency) ?? CurrencySetting(),
            openDetailsByDefault: c.value(.openDetailsByDefault) ?? false,
            odometerByDefault: c.value(.odometerByDefault) ?? false,
            choices: c.value(.choices) ?? ChoiceLists(),
            lastVehicleId: c.value(.lastVehicleId) ?? 0
        )
    }
}
