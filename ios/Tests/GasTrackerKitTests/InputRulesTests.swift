import XCTest
@testable import GasTrackerKit

final class InputRulesTests: XCTestCase {
    func testNumbersInEveryNotation() {
        XCTAssertEqual(InputRules.parseNumber("3.499"), 3.499)
        XCTAssertEqual(InputRules.parseNumber("3,499"), 3.499)
        XCTAssertEqual(InputRules.parseNumber(" 45 012 "), 45_012)
        XCTAssertEqual(InputRules.parseNumber("1,234.5"), 1234.5)
        XCTAssertEqual(InputRules.parseNumber("1.234,5"), 1234.5)
        XCTAssertEqual(InputRules.parseNumber("1,234,567"), 1_234_567)
        XCTAssertEqual(InputRules.parseNumber("١٢٫٥"), 12.5)
    }

    func testWhatIsNoNumber() {
        for text in ["", " ", "abc", "nan", "inf", "0x10", "1e9", "12 gal", "-", ".", "99999999999", "--1"] {
            XCTAssertNil(InputRules.parseNumber(text), text)
        }
    }

    func testTypingKeepsOnlyANumber() {
        XCTAssertEqual(InputRules.typedNumber("12.5"), "12.5")
        XCTAssertEqual(InputRules.typedNumber("12,5"), "12,5")
        XCTAssertEqual(InputRules.typedNumber("$3.49 "), "3.49")
        XCTAssertEqual(InputRules.typedNumber("3.4.9"), "3.49")
        XCTAssertEqual(InputRules.typedNumber("1,234.5"), "1234.5")
        XCTAssertEqual(InputRules.typedNumber("-5"), "5")
        XCTAssertEqual(InputRules.typedNumber("."), ".")
        XCTAssertEqual(InputRules.typedNumber("45,000", whole: true), "45000")
        XCTAssertEqual(InputRules.typedNumber("45000.5", whole: true), "45000")
        XCTAssertEqual(InputRules.typedNumber(String(repeating: "9", count: 60)).count, 12)
    }

    func testDates() {
        XCTAssertEqual(InputRules.normalizeDate("2026-3-7"), "2026-03-07")
        XCTAssertEqual(InputRules.normalizeDate("2024-02-29"), "2024-02-29")
        for text in ["2026-02-29", "2026-13-01", "2026-00-10", "26-01-01", "2026-01", "2026/01/02", "2026-01-0x", ""] {
            XCTAssertNil(InputRules.normalizeDate(text), text)
        }
    }

    func testADayStaysTheSameInEveryTimeZone() throws {
        for name in ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Los_Angeles", "Europe/Berlin", "America/Sao_Paulo"] {
            let zone = try XCTUnwrap(TimeZone(identifier: name))
            for day in ["2026-03-08", "2026-10-25", "2026-12-31", "2028-02-29"] {
                let date = try XCTUnwrap(CalendarDay.date(from: day, timeZone: zone))
                XCTAssertEqual(CalendarDay.text(from: date, timeZone: zone), day, name)
            }
        }
    }

    func testHugeNumbersDoNotCrash() {
        XCTAssertEqual(Double.infinity.wholeNumber, 0)
        XCTAssertEqual(Double.nan.wholeNumber, 0)
        XCTAssertEqual((1e300).wholeNumber, 9_000_000_000_000_000)
        XCTAssertEqual((2.5).wholeNumber, 3)
    }
}
