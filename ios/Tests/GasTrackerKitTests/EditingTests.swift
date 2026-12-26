import XCTest
@testable import GasTrackerKit

final class EditingTests: XCTestCase {
    private let car = Vehicle(id: 1, name: "Civic", startOdometerMiles: 10_000)
    private let metric = UnitPreset.metric.settings
    private let first = FillUp(id: 1, vehicleId: 1, date: "2026-04-01", gallons: 10, pricePerGallon: 3.2, tripMiles: 300, odometerMiles: 10_300)
    /// None of these numbers can be shown exactly in liters and kilometers.
    private let second = FillUp(
        id: 2, vehicleId: 1, date: "2026-04-10", gallons: 10.123456, pricePerGallon: 3.456789, tripMiles: 312.3456, odometerMiles: 10_612.3456,
        station: "Shell", notes: "Trip"
    )

    private func evaluate(_ form: AddForm, _ edited: EditedFillUp, others: [FillUp]) -> FormEvaluation {
        AddFormLogic.evaluate(form: form, vehicle: car, fillUps: others, units: metric, defaultMode: .trip, original: edited)
    }

    func testSavingWithoutAChangeKeepsTheExactNumbers() throws {
        let edited = EditedFillUp(fillUp: second, electric: false, units: metric)
        let saved = try XCTUnwrap(evaluate(edited.form, edited, others: [first]).fillUp)
        XCTAssertEqual(saved.gallons, second.gallons)
        XCTAssertEqual(saved.pricePerGallon, second.pricePerGallon)
        XCTAssertEqual(saved.tripMiles, second.tripMiles)
        XCTAssertEqual(saved.odometerMiles, second.odometerMiles)
        XCTAssertEqual(saved.station, "Shell")
        XCTAssertEqual(saved.notes, "Trip")
    }

    func testOnlyWhatWasTypedChanges() throws {
        let edited = EditedFillUp(fillUp: second, electric: false, units: metric)
        var form = edited.form
        form.price = "1,50"
        let saved = try XCTUnwrap(evaluate(form, edited, others: [first]).fillUp)
        XCTAssertEqual(saved.gallons, second.gallons)
        XCTAssertEqual(saved.tripMiles, second.tripMiles)
        XCTAssertEqual(saved.pricePerGallon, UnitsConverter.pricePerGallonOf(pricePerUnit: 1.5, unit: .liter), accuracy: 1e-9)
    }

    func testANewOdometerReadingChangesTheDistance() throws {
        let edited = EditedFillUp(fillUp: second, electric: false, units: UnitSettings())
        var form = edited.form
        form.odometer = "10700"
        let result = AddFormLogic.evaluate(form: form, vehicle: car, fillUps: [first], units: UnitSettings(), defaultMode: .trip, original: edited)
        XCTAssertEqual(try XCTUnwrap(result.fillUp).tripMiles, 400, accuracy: 0.001)
        form.odometer = "10299"
        let wrong = AddFormLogic.evaluate(form: form, vehicle: car, fillUps: [first], units: UnitSettings(), defaultMode: .trip, original: edited)
        XCTAssertNil(wrong.fillUp)
        XCTAssertNotNil(wrong.errors[.odometer])
    }

    func testTheReadingBeforeIsTheOneBeforeOnTheSameDay() {
        let morning = FillUp(id: 5, vehicleId: 1, date: "2026-05-01", gallons: 5, pricePerGallon: 3, tripMiles: 100, odometerMiles: 11_000)
        let evening = FillUp(id: 6, vehicleId: 1, date: "2026-05-01", gallons: 5, pricePerGallon: 3, tripMiles: 200, odometerMiles: 11_200)
        XCTAssertEqual(AddFormLogic.previousOdometer(vehicle: car, fillUps: [evening], date: "2026-05-01", before: 5), 10_000)
        XCTAssertEqual(AddFormLogic.previousOdometer(vehicle: car, fillUps: [morning], date: "2026-05-01", before: 6), 11_000)
        XCTAssertEqual(AddFormLogic.previousOdometer(vehicle: car, fillUps: [morning, evening], date: "2026-05-01"), 11_200)
    }

    func testAnElectricChargeIsNotConverted() throws {
        let truck = Vehicle(id: 3, name: "R1S", powertrain: .electric)
        let charge = FillUp(id: 9, vehicleId: 3, date: "2026-05-01", gallons: 61.2345, pricePerGallon: 0.3123, tripMiles: 180.55)
        let edited = EditedFillUp(fillUp: charge, electric: true, units: metric)
        let saved = AddFormLogic.evaluate(form: edited.form, vehicle: truck, fillUps: [], units: metric, defaultMode: .trip, original: edited).fillUp
        XCTAssertEqual(try XCTUnwrap(saved).gallons, 61.2345)
        XCTAssertEqual(try XCTUnwrap(saved).pricePerGallon, 0.3123)
    }
}
