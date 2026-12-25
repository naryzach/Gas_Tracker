import Foundation

/// Validation and normalization for user-entered and imported values.
public enum InputRules {
    public static let maxVehicleNameLength = 40

    /// Parses a typed number. Accepts a comma as the decimal separator; rejects NaN and Infinity.
    public static func parseNumber(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite else {
            return nil
        }
        return value
    }

    /// Trims, collapses whitespace (including line breaks) and caps the length of a vehicle name.
    public static func cleanVehicleName(_ raw: String) -> String {
        let collapsed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return String(collapsed.prefix(maxVehicleNameLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns `raw` as a zero-padded `yyyy-MM-dd` date, or nil if it isn't a real calendar date.
    public static func normalizeDate(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              (1...2).contains(parts[1].count),
              (1...2).contains(parts[2].count),
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) }),
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else {
            return nil
        }
        guard (1...12).contains(month), (1...daysInMonth(year: year, month: month)).contains(day) else {
            return nil
        }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 2:
            return (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }
}
