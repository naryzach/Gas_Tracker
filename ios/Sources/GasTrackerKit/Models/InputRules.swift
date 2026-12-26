import Foundation

/// Validation and normalization for user-entered and imported values.
public enum InputRules {
    public static let maxVehicleNameLength = 40
    /// Anything larger is a typing mistake: no fill-up, price or odometer comes near it.
    public static let maxNumber = 10_000_000.0

    /// Parses a typed or imported number. A single comma or point is the decimal separator. When a number has both, or
    /// one of them several times, the others only group the digits: `1,234.5`, `1.234,5` and `1,234,567` all work.
    /// Rejects NaN, Infinity and numbers above `maxNumber`.
    public static func parseNumber(_ text: String) -> Double? {
        var digits = ""
        for character in text.trimmingCharacters(in: .whitespacesAndNewlines) {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                digits.append(String(digit))
            } else if character == "٫" {
                digits.append(".")
            } else if character.isWhitespace || character == "'" || character == "’" {
                continue
            } else {
                digits.append(character)
            }
        }
        let commas = digits.filter { $0 == "," }.count
        let points = digits.filter { $0 == "." }.count
        if commas > 0, points > 0 {
            let pointIsDecimal = digits.lastIndex(of: ".")! > digits.lastIndex(of: ",")!
            digits.removeAll { $0 == (pointIsDecimal ? "," : ".") }
        }
        if digits.filter({ $0 == "," }).count > 1 { digits.removeAll { $0 == "," } }
        if digits.filter({ $0 == "." }).count > 1 { digits.removeAll { $0 == "." } }
        digits = digits.replacingOccurrences(of: ",", with: ".")

        // Double() would also read "0x10", "inf" and "1e9".
        guard !digits.isEmpty,
              digits.allSatisfy({ ("0"..."9").contains($0) || $0 == "." || $0 == "-" || $0 == "+" }),
              let value = Double(digits), value.isFinite, abs(value) <= maxNumber
        else { return nil }
        return value
    }

    /// Keeps only what belongs to a positive number, while it is typed or pasted: digits and one decimal separator.
    public static func typedNumber(_ text: String, whole: Bool = false) -> String {
        func isSeparator(_ character: Character) -> Bool { character == "." || character == "," || character == "٫" }
        func digits(_ part: Substring) -> String {
            String(part.compactMap { character -> Character? in
                guard let digit = character.wholeNumberValue, (0...9).contains(digit) else { return nil }
                return Character(String(digit))
            }.prefix(12))
        }

        let separators = text.indices.filter { isSeparator(text[$0]) }
        guard let first = separators.first, let last = separators.last else { return digits(text[...]) }
        if whole {
            // "45,000" is 45000, but "45000.5" is 45000 too.
            let hasDecimals = text[text.index(after: last)...].count != 3
            return digits(hasDecimals ? text[..<last] : text[...])
        }
        // "1,234.5" ends with the decimals. A second point that was typed by mistake is left out.
        let decimal = text[first] == text[last] ? first : last
        return digits(text[..<decimal]) + (text[decimal] == "," ? "," : ".") + digits(text[text.index(after: decimal)...])
    }

    /// Trims, collapses whitespace (including line breaks) and caps the length of a vehicle name.
    public static func cleanVehicleName(_ raw: String) -> String {
        let collapsed = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(maxVehicleNameLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns `raw` as a zero-padded `yyyy-MM-dd` date, or nil if it isn't a real calendar date.
    public static func normalizeDate(_ raw: String) -> String? {
        guard let (year, month, day) = dateParts(raw) else { return nil }
        // Nearly every date in the app has this form already.
        if raw.utf8.count == 10, raw.dropFirst(4).first == "-", raw.dropFirst(7).first == "-" { return raw }
        return text(year: year, month: month, day: day)
    }

    /// Year, month and day of a `yyyy-MM-dd` date, or nil if it isn't a real calendar date.
    public static func dateParts(_ raw: String) -> (year: Int, month: Int, day: Int)? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).utf8.split(separator: UInt8(ascii: "-"), omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, (1...2).contains(parts[1].count), (1...2).contains(parts[2].count) else { return nil }
        var numbers = [0, 0, 0]
        for (index, part) in parts.enumerated() {
            for byte in part {
                guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else { return nil }
                numbers[index] = numbers[index] * 10 + Int(byte - UInt8(ascii: "0"))
            }
        }
        guard (1...12).contains(numbers[1]), (1...daysInMonth(year: numbers[0], month: numbers[1])).contains(numbers[2]) else { return nil }
        return (numbers[0], numbers[1], numbers[2])
    }

    public static func text(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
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

/// A `yyyy-MM-dd` day as a moment in the time zone of the phone, which is what a date picker works with.
public enum CalendarDay {
    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Noon of that day, so that no change to summer time can move it to another one.
    public static func date(from text: String, timeZone: TimeZone = .current) -> Date? {
        guard let parts = InputRules.dateParts(text) else { return nil }
        return calendar(timeZone).date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12))
    }

    public static func text(from date: Date, timeZone: TimeZone = .current) -> String {
        let parts = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return InputRules.text(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
    }
}

extension Double {
    /// Rounded to a whole number. Never crashes, also not for a number that is too large for an `Int`.
    public var wholeNumber: Int {
        guard isFinite else { return 0 }
        return Int(max(-9e15, min(9e15, rounded())))
    }
}
