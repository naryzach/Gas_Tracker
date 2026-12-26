import XCTest

/// Goes through the app like a person would, and saves a picture of every screen.
/// The tests run in the order of their names on a new simulator, and each one goes on with the data of the one before.
final class ScreensTest: XCTestCase {
    private let app = XCUIApplication()
    private var isReporting = false

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launch()
    }

    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    /// Leaves the reason and what was on the screen next to the pictures. The build prints it.
    override func record(_ issue: XCTIssue) {
        // SwiftUI says this about its own bar above the keyboard, which has no size yet when it comes up.
        // It is left out before the app is asked for anything, because asking can bring up the next message.
        if issue.compactDescription.contains("Invalid frame dimension") { return }
        let folder = ProcessInfo.processInfo.environment["SCREENS"]
        if let folder, isReporting {
            // Something went wrong while the reason was being written down. Without this, nobody would know what.
            let file = URL(fileURLWithPath: folder).appendingPathComponent("problem-\(name.suffix(14).filter(\.isLetter))-\(ProcessInfo.processInfo.processIdentifier).txt")
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try? Data("\(name), while reporting: \(issue.compactDescription)\n".utf8).write(to: file)
        }
        if let folder, !isReporting {
            isReporting = true
            defer { isReporting = false }
            let width = Int(min(app.frame.width, app.frame.height))
            let line = issue.sourceCodeContext.location?.lineNumber ?? 0
            let report = "\(name) on \(width), line \(line): \(issue.compactDescription)\n\(app.debugDescription)\n"
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try? Data(report.utf8).write(to: URL(fileURLWithPath: folder).appendingPathComponent("problem-\(width)-\(name.suffix(14).filter(\.isLetter))-\(line).txt"))
        }
        super.record(issue)
    }

    // MARK: - Helpers

    private func picture(_ name: String, after seconds: Double = 0.7) {
        Thread.sleep(forTimeInterval: seconds)
        guard let folder = ProcessInfo.processInfo.environment["SCREENS"] else { return }
        let size = app.frame.size
        let file = "\(Int(min(size.width, size.height)))-\(name).jpg"
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.7)?
            .write(to: URL(fileURLWithPath: folder).appendingPathComponent(file))
    }

    private func button(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }

    /// The first button whose name starts like this.
    private func button(startingWith start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func button(containing part: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func tap(_ name: String, scroll: Bool = false, line: UInt = #line) {
        tap(button(name), name, scroll: scroll, line: line)
    }

    /// Scrolls down to the element first, when asked to.
    private func tap(_ element: XCUIElement, _ name: String, scroll: Bool = false, line: UInt = #line) {
        if scroll {
            for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
            // Half under the tab bar it counts as reachable, but the tap would go to the bar.
            if element.exists, element.frame.maxY > app.frame.height - 110 { app.swipeUp(velocity: .slow) }
        }
        guard element.waitForExistence(timeout: 5) else {
            picture("99-missing-\(line)")
            return XCTFail("There is no \(name)", line: line)
        }
        element.tap()
    }

    /// Types into a field, in place of what is there.
    private func type(_ text: String, into label: String, line: UInt = #line) {
        let fields = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == %d OR elementType == %d OR elementType == %d)", label,
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.secureTextField.rawValue))
        // A form behind the sheet can have a field with the same name.
        _ = fields.firstMatch.waitForExistence(timeout: 5)
        let field = (0..<fields.count).map { fields.element(boundBy: $0) }.last { $0.isHittable } ?? fields.firstMatch
        tap(field, "field \(label)", line: line)
        if let old = field.value as? String, !old.isEmpty, old != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        field.typeText(text)
    }

    private func text(_ part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", part)).firstMatch
    }

    private func see(_ part: String, line: UInt = #line) {
        guard !text(part).waitForExistence(timeout: 5) else { return }
        picture("99-missing-\(line)")
        XCTFail("\(part) is not on the screen", line: line)
    }

    /// Taps a button of a question. A tap while the question is still coming up can get lost, so it is asked for again.
    private func answer(_ name: String, line: UInt = #line) {
        let choice = app.alerts.buttons[name].firstMatch
        guard choice.waitForExistence(timeout: 5) else { return XCTFail("There is no question with \(name)", line: line) }
        Thread.sleep(forTimeInterval: 0.5)
        choice.tap()
        if !app.alerts.firstMatch.waitForNonExistence(timeout: 2), choice.exists { choice.tap() }
    }

    private func back() { tap("Back") }

    /// Pulls the page away from the left edge, like in every other app.
    private func swipeBack() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.4)))
        Thread.sleep(forTimeInterval: 1)
    }

    /// Taps the switch itself. A tap on the words next to it does nothing.
    private func flip(_ start: String, line: UInt = #line) {
        let row = app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        for _ in 0..<12 where !(row.exists && row.isHittable && row.frame.maxY < app.frame.height - 60) { app.swipeUp(velocity: .slow) }
        guard row.exists else { return XCTFail("There is no switch \(start)", line: line) }
        row.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)).withOffset(CGVector(dx: -26, dy: 0)).tap()
    }

    private func scrollDown(to part: String) {
        for _ in 0..<12 where !(text(part).exists && text(part).isHittable) { app.swipeUp(velocity: .slow) }
    }

    private var width: Int { Int(min(app.frame.width, app.frame.height)) }

    /// The data file of the app on this simulator.
    private func dataFile() throws -> URL {
        let apps = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: apps, includingPropertiesForKeys: nil)
            .map { $0.appendingPathComponent("Documents/GasTracker/gas_tracker.json") }
        return try XCTUnwrap(files.first { FileManager.default.fileExists(atPath: $0.path) }, "The app has saved nothing")
    }

    /// Fourteen months with three more vehicles, so that the charts have something to show.
    private func writeHistory() throws {
        app.terminate()
        let file = try dataFile()
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let civic: [String: Any] = [
            "id": 1, "name": "Civic", "type": "car", "color": 0xFF3B82C4 as Int64, "make": "Honda", "year": 2022, "tankGallons": 12.4, "startOdometerMiles": 45_000,
        ]
        let truck: [String: Any] = ["id": 2, "name": "F-150", "type": "truck", "color": 0xFFE8590C as Int64, "make": "Ford", "tankGallons": 26]
        let electric: [String: Any] = ["id": 3, "name": "R1S", "type": "suv", "color": 0xFF0F9D7A as Int64, "make": "Rivian", "tankGallons": 135, "powertrain": "electric"]
        let long: [String: Any] = ["id": 4, "name": "Grandma's old station wagon", "type": "van", "color": 0xFF7048E8 as Int64]
        data["vehicles"] = [civic, truck, electric, long]

        var rows: [[String: Any]] = []
        func add(_ vehicle: Int, _ day: Int, _ amount: Double, _ price: Double, _ miles: Double, _ more: [String: Any] = [:]) {
            var row: [String: Any] = [
                "id": rows.count + 1, "vehicleId": vehicle, "date": Self.day(day), "gallons": (amount * 1000).rounded() / 1000,
                "pricePerGallon": (price * 1000).rounded() / 1000, "tripMiles": (miles * 10).rounded() / 10, "fullTank": true, "skippedPrevious": false,
            ]
            row.merge(more) { $1 }
            rows.append(row)
        }
        var odometer = 45_000.0
        for day in stride(from: 425, to: 3, by: -9) {
            let price = 3.3 + sin(Double(day) / 60) * 0.35
            let miles = 330 + sin(Double(day)) * 30
            odometer += miles
            let place = day % 4 == 0 ? "Costco" : (day % 3 == 0 ? "Shell" : "Chevron")
            add(1, day, miles / (33 + sin(Double(day) / 40) * 3), price, miles, ["odometerMiles": odometer.rounded(), "station": place, "grade": "Regular", "rating": "87"])
            if day % 2 == 0 { add(2, day - 1, 21 + sin(Double(day)) * 2, price + 0.1, 370 + sin(Double(day) * 2) * 25, ["station": "Shell", "grade": "Midgrade"]) }
            add(3, day - 2, 72 + sin(Double(day)) * 9, 0.21, 205 + sin(Double(day)) * 20, ["station": "Home", "grade": "Level 2", "rating": "11 kW"])
        }
        // This one belongs to the Civic.
        add(2, 2, 9.4, 3.459, 312, ["notes": "On the way to the lake"])
        add(4, 60, 14, 3.4, 240, ["fullTank": false])
        data["fillUps"] = rows
        try JSONSerialization.data(withJSONObject: data).write(to: file)
        app.launch()
    }

    /// The day so many days ago.
    private static func day(_ ago: Int) -> String {
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: Date().addingTimeInterval(-Double(ago) * 86_400))
    }

    // MARK: - Tests

    func testA_FirstVehicle() {
        see("Add your first vehicle")
        picture("01-first-start", after: 1.5)
        tap("Garage")
        see("Your vehicles will be here")
        picture("02-garage-empty")
        tap("Insights")
        see("No fill-ups yet")
        tap("Add a fill-up")
        tap("Add a vehicle")
        picture("03-new-vehicle", after: 1)
        tap("Add to garage")
        picture("04-no-name")
        type("Civic", into: "Name")
        picture("05-keyboard")
        tap("Done")
        tap("More details", scroll: true)
        app.swipeUp()
        type("Honda", into: "Make")
        tap("Done")
        type("1850", into: "Year")
        tap("Done")
        type("12,4", into: "Tank size (gal)")
        tap("Done")
        app.swipeUp()
        type("45000", into: "Starting odometer (mi)")
        tap("Done")
        tap("Add to garage")
        picture("06-wrong-year")
        type("2022", into: "Year")
        tap("Done")
        tap("Add to garage")
        XCTAssertTrue(app.textFields["Gallons"].waitForExistence(timeout: 5))
        picture("07-fill-up-empty", after: 1)
        Thread.sleep(forTimeInterval: 1)
    }

    func testB_FillUp() {
        tap("Save fill-up")
        see("Enter the amount of fuel")
        picture("10-nothing-entered")
        type("10.5", into: "Gallons")
        picture("11-keyboard")
        tap("Next field")
        app.typeText("3.499")
        tap("Next field")
        app.typeText("345")
        tap("Done")
        see("$36.74")
        see("32.9")
        picture("12-filled-in")
        tap("More details", scroll: true)
        type("Shell", into: "Station")
        tap("Done")
        tap("Regular", scroll: true)
        picture("13-details")
        tap("Date")
        picture("14-date", after: 1)
        tap("Done")
        Thread.sleep(forTimeInterval: 1)
        tap("Save fill-up")
        see("Saved")
        picture("15-saved", after: 0.3)
        tap("Undo")
        tap("History")
        see("Nothing here yet")
        tap("Add a fill-up")
        type("11", into: "Gallons")
        type("3.5", into: "Price per gal")
        tap("Done")
        tap("Odometer")
        type("44000", into: "Odometer now")
        tap("Done")
        tap("Save fill-up")
        see("Must be higher than the last reading")
        picture("16-odometer-too-low")
        type("45360", into: "Odometer now")
        tap("Done")
        see("360 mi since your last fill-up")
        tap("Save fill-up")
        see("Saved")
        tap("History")
        XCTAssertTrue(button(startingWith: "Civic, ").waitForExistence(timeout: 5))
        picture("17-history-one", after: 1)
        Thread.sleep(forTimeInterval: 1)

        // Deleting the only fill-up by swipe right after a start ended the app every other time, so it is tried more than once.
        let only = button(startingWith: "Civic, ")
        for _ in 0..<5 {
            app.terminate()
            app.launch()
            tap("History")
            XCTAssertTrue(only.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1.5)
            only.swipeLeft()
            Thread.sleep(forTimeInterval: 0.7)
            if only.exists, button("Delete").waitForExistence(timeout: 2) { tap("Delete") }
            see("Deleted fill-up")
            see("Nothing here yet")
            tap("Undo")
            XCTAssertTrue(only.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 1)
        }
    }

    func testC_History() throws {
        try writeHistory()
        tap("History")
        picture("20-history", after: 1)
        tap("Search")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        app.typeText("lake")
        see("1 of ")
        picture("21-search")
        app.typeText(" zzz")
        see("No matches")
        picture("22-no-match")
        tap("Close search")

        tap("Filter")
        picture("23-filter", after: 1)
        tap("Costco", scroll: true)
        tap("Apply", scroll: true)
        XCTAssertTrue(button("Clear filters").waitForExistence(timeout: 5))
        picture("24-filtered", after: 1)
        tap("Clear filters")

        // The fill-up that was put to the wrong vehicle.
        tap(button(containing: "check"), "the unusual fill-up")
        see("This looks different from usual")
        picture("25-unusual", after: 1)
        swipeBack()
        XCTAssertTrue(button("Filter").waitForExistence(timeout: 5), "The swipe did not go back")

        let third = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Civic, '")).element(boundBy: 1)
        tap(third, "a fill-up")
        picture("26-fill-up", after: 1)
        tap("Edit")
        picture("27-edit", after: 1)
        type("3.999", into: "Price per gal")
        tap("Done")
        tap("Close")
        picture("28-leave", after: 1)
        // On an iPad and on newer systems the cancel button can be missing.
        if button("Keep editing").exists { tap("Keep editing") } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap() }
        Thread.sleep(forTimeInterval: 1)
        tap("Save changes")
        see("Saved changes")
        see("$3.999")
        picture("29-changed", after: 0.5)
        tap("Delete")
        answer("Delete")
        see("Deleted fill-up")
        picture("30-deleted", after: 0.3)
        tap("Undo")
        Thread.sleep(forTimeInterval: 1)

        app.swipeDown()
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS ' gal @ ' OR label CONTAINS ' kWh @ '")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.swipeLeft()
        picture("31-swiped")
        if first.exists, button("Delete").waitForExistence(timeout: 1) { tap("Delete") }
        see("Deleted fill-up")
        tap("Undo")
        Thread.sleep(forTimeInterval: 1)
    }

    func testD_Charts() {
        tap("Insights")
        picture("40-insights", after: 1)
        let chart = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Chart with '")).firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 3))
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        picture("41-one-month")
        app.swipeUp()
        picture("42-insights-2")
        app.swipeUp()
        picture("43-insights-3")
        app.swipeDown()
        app.swipeDown()
        tap("R1S")
        picture("44-electric", after: 1)
        tap("Period")
        picture("45-periods", after: 1)
        tap("All time")
        picture("46-all-time", after: 1)
        XCUIDevice.shared.orientation = .landscapeLeft
        picture("47-landscape", after: 1.5)
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1)

        tap("Compare")
        picture("48-compare", after: 1)
        app.swipeUp()
        picture("49-compare-2")
        app.swipeDown()
        tap("Per month")
        picture("50-per-month")

        tap("Garage")
        picture("51-garage", after: 1)
        tap(button(startingWith: "Civic"), "the car")
        picture("52-vehicle", after: 1)
        app.swipeUp()
        picture("53-vehicle-2")
        swipeBack()
        XCTAssertTrue(button(startingWith: "F-150").waitForExistence(timeout: 5))
    }

    func testE_Settings() {
        tap("Settings")
        picture("60-settings", after: 1)
        app.swipeUp()
        picture("61-settings-2")
        app.swipeDown()
        tap(button(startingWith: "Units"), "the units")
        tap(button(startingWith: "Metric"), "metric")
        tap("Mix and match", scroll: true)
        app.swipeUp()
        picture("62-units", after: 1)
        back()
        Thread.sleep(forTimeInterval: 1)
        tap(button(startingWith: "Currency"), "the currency")
        picture("63-currency", after: 1)
        tap(button(containing: "EUR"), "euro")
        Thread.sleep(forTimeInterval: 1)
        if button("Close").exists { tap("Close") }
        Thread.sleep(forTimeInterval: 1)
        tap(button(startingWith: "Theme and colors"), "the theme")
        picture("64-theme", after: 1)
        tap("Dark")
        picture("65-dark")
        // Back to what the device says, which testZ_Dark needs.
        tap("System")
        back()
        Thread.sleep(forTimeInterval: 1)
        tap(button(startingWith: "Stations, grades"), "the choices", scroll: true)
        picture("66-choices", after: 1)
        tap("Add to Saved stations", scroll: true)
        XCTAssertTrue(app.alerts.buttons["Cancel"].firstMatch.waitForExistence(timeout: 5))
        app.typeText("Joe's Gas")
        picture("67-add-choice")
        answer("Add")
        see("Joe's Gas")
        back()
        Thread.sleep(forTimeInterval: 1)
        tap(button(startingWith: "Export to CSV"), "the export", scroll: true)
        picture("68-export", after: 3)
        if button("Close").waitForExistence(timeout: 3) { tap("Close") } else { app.swipeDown(velocity: .fast) }
        Thread.sleep(forTimeInterval: 1.5)
        swipeBack()
        XCTAssertTrue(app.textFields["Liters"].waitForExistence(timeout: 5))
        picture("69-metric-form")
        tap("Settings")
        tap(button(startingWith: "Units"), "the units")
        tap(button(startingWith: "US"), "US units")
        back()
        Thread.sleep(forTimeInterval: 1)
        tap(button(startingWith: "Currency"), "the currency")
        tap(button(containing: "USD"), "dollar")
        Thread.sleep(forTimeInterval: 1)
    }

    /// A backup to a server with a certificate that nobody vouches for, and back again.
    func testF_Server() throws {
        guard let server = ProcessInfo.processInfo.environment["SERVER"] else { throw XCTSkip("There is no server to try") }
        tap("Settings")
        tap(button(startingWith: "Backup"), "the backup", scroll: true)
        picture("70-backup", after: 1)
        tap(button(startingWith: "A NAS or home server"), "the server")
        type(server + "/phone-\(width)/Gas Tracker", into: "Folder address")
        type("test", into: "Username")
        type("wrong", into: "Password")
        app.swipeUp()
        tap("Test connection", scroll: true)
        see("Trust this server?")
        picture("71-certificate", after: 1)
        tap("Trust this certificate", scroll: true)
        see("didn't accept that username and password")
        picture("72-wrong-password")
        app.swipeDown()
        type("test-only", into: "Password")
        app.swipeUp()
        tap("Test connection", scroll: true)
        see("Connected.")
        picture("73-connected")
        tap("Save server", scroll: true)
        see("Server saved")
        tap("Back up now")
        see("Backed up to")
        picture("74-backed-up", after: 0.5)
        back()
        Thread.sleep(forTimeInterval: 1)

        tap(button(startingWith: "Delete all fill-ups"), "deleting everything", scroll: true)
        picture("75-delete-all", after: 0.7)
        answer("Delete all")
        see("All fill-ups deleted")
        app.swipeDown()
        tap(button(startingWith: "Backup"), "the backup", scroll: true)
        tap(button(startingWith: "Restore from a backup"), "the restore", scroll: true)
        tap(button(containing: "localhost"), "the backup on the server")
        see("It holds")
        picture("76-restore", after: 1)
        tap("Restore and replace", scroll: true)
        see("Restored")
        picture("77-restored", after: 0.3)
        back()
        Thread.sleep(forTimeInterval: 1)
        back()
        Thread.sleep(forTimeInterval: 1)
        tap("History")
        XCTAssertTrue(button(startingWith: "R1S, ").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
    }

    /// iOS has stricter rules for public names than for this computer's own one, see Info.plist.
    func testG_PublicName() throws {
        guard let server = ProcessInfo.processInfo.environment["SERVER"] else { throw XCTSkip("There is no server to try") }
        guard Self.isThisComputer("localtest.me") else { throw XCTSkip("There is no public name for this computer") }
        tap("Settings")
        tap(button(startingWith: "Backup"), "the backup", scroll: true)
        tap(button(startingWith: "Edit"), "the server", scroll: true)
        type(server.replacingOccurrences(of: "localhost", with: "localtest.me") + "/public-\(width)", into: "Folder address")
        type("test-only", into: "Password")
        app.swipeUp()
        tap("Test connection", scroll: true)
        // It is the certificate that was trusted before, only under another name.
        XCTAssertTrue(text("Connected.").waitForExistence(timeout: 20))
        picture("78-public-name")
    }

    private static func isThisComputer(_ name: String) -> Bool {
        var found: UnsafeMutablePointer<addrinfo>?
        var hints = addrinfo()
        hints.ai_family = AF_INET
        guard getaddrinfo(name, nil, &hints, &found) == 0, let first = found else { return false }
        defer { freeaddrinfo(found) }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        getnameinfo(first.pointee.ai_addr, first.pointee.ai_addrlen, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
        return String(cString: host) == "127.0.0.1"
    }

    func testH_LargeLetters() {
        app.terminate()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        picture("80-form-large", after: 1.5)
        tap("Insights")
        picture("81-insights-large", after: 1)
        tap("History")
        picture("82-history-large", after: 1)
        tap("Compare")
        picture("83-compare-large", after: 1)
        tap("Garage")
        picture("84-garage-large", after: 1)
        tap("Settings")
        picture("85-settings-large", after: 1)
    }

    /// Runs on its own, after the build has switched the simulators to dark mode.
    func testZ_Dark() throws {
        try writeHistory()
        picture("90-form-dark", after: 1.5)
        tap("Insights")
        picture("91-insights-dark", after: 1)
        tap("History")
        picture("92-history-dark", after: 1)
        tap(button(containing: "check"), "the unusual fill-up")
        picture("93-unusual-dark", after: 1)
        back()
        Thread.sleep(forTimeInterval: 1)
        tap("Compare")
        picture("94-compare-dark", after: 1)
        tap("Garage")
        picture("95-garage-dark", after: 1)
        tap("Settings")
        picture("96-settings-dark", after: 1)
    }
}
