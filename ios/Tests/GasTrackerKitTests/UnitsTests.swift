import XCTest
@testable import GasTrackerKit

final class UnitsTests: XCTestCase {
    func testDistanceConversionsRoundTrip() {
        for unit in DistanceUnit.allCases {
            let miles = 245.5
            let converted = UnitsConverter.distanceOf(miles: miles, unit: unit)
            let back = UnitsConverter.milesOf(distance: converted, unit: unit)
            XCTAssertEqual(back, miles, accuracy: 1e-6)
        }
        XCTAssertEqual(UnitsConverter.distanceOf(miles: 100.0, unit: .kilometers), 160.9344, accuracy: 1e-4)
    }

    func testVolumeAndPriceRoundTrips() {
        for unit in VolumeUnit.allCases {
            let gallons = 12.34
            let vol = UnitsConverter.volumeOf(gallons: gallons, unit: unit)
            let backGallons = UnitsConverter.gallonsOf(volume: vol, unit: unit)
            XCTAssertEqual(backGallons, gallons, accuracy: 1e-6)

            let pricePerGal = 3.799
            let pricePerUnit = UnitsConverter.priceOf(pricePerGallon: pricePerGal, unit: unit)
            let backPrice = UnitsConverter.pricePerGallonOf(pricePerUnit: pricePerUnit, unit: unit)
            XCTAssertEqual(backPrice, pricePerGal, accuracy: 1e-6)

            // Total cost must remain identical regardless of volume display unit!
            XCTAssertEqual(vol * pricePerUnit, gallons * pricePerGal, accuracy: 1e-6)
        }
    }

    func testGasEfficiencyConversions() {
        XCTAssertEqual(UnitsConverter.efficiency(miles: 300, gallons: 10, unit: .mpgUs)!, 30.0, accuracy: 0.001)
        XCTAssertEqual(UnitsConverter.efficiency(miles: 300, gallons: 10, unit: .mpgImperial)!, 36.0285, accuracy: 0.01)
        XCTAssertEqual(UnitsConverter.efficiency(miles: 300, gallons: 10, unit: .lPer100Km)!, 7.84048, accuracy: 0.01)
        XCTAssertEqual(UnitsConverter.efficiency(miles: 300, gallons: 10, unit: .kmPerL)!, 12.7543, accuracy: 0.01)
        XCTAssertNil(UnitsConverter.efficiency(miles: 0, gallons: 10, unit: .mpgUs))
        XCTAssertNil(UnitsConverter.efficiency(miles: 100, gallons: 0, unit: .mpgUs))
    }

    func testElectricEfficiencyAndMpge() {
        // 160 miles on 40 kWh = 4.0 mi/kWh
        XCTAssertEqual(UnitsConverter.electricEfficiency(miles: 160, kwh: 40, unit: .miPerKwh)!, 4.0, accuracy: 0.001)
        XCTAssertEqual(UnitsConverter.electricEfficiency(miles: 160, kwh: 40, unit: .kmPerKwh)!, 6.437376, accuracy: 0.001)
        XCTAssertEqual(UnitsConverter.electricEfficiency(miles: 160, kwh: 40, unit: .kwhPer100Mi)!, 25.0, accuracy: 0.001)
        XCTAssertEqual(UnitsConverter.electricEfficiency(miles: 160, kwh: 40, unit: .kwhPer100Km)!, 15.53428, accuracy: 0.01)

        // 4.0 mi/kWh * 33.705 = 134.82 MPGe
        XCTAssertEqual(UnitsConverter.mpgEquivalent(milesPerKwh: 4.0), 134.82, accuracy: 0.01)
    }

    func testFormatterGasVsElectricInMetric() {
        let metric = UnitPreset.metric.settings
        let fmt = GasFormatter(units: metric, currency: CurrencySetting(code: "EUR"), locale: Locale(identifier: "en_US"))

        // Gas converts gallons -> liters and $/gal -> €/L
        XCTAssertEqual(fmt.energyUnit(.gas), "L")
        XCTAssertEqual(fmt.energyUnit(.electric), "kWh")
        XCTAssertEqual(fmt.amountWithUnit(10.0, powertrain: .gas), "37.854 L")
        // EV never converts kWh or price per kWh
        XCTAssertEqual(fmt.amountWithUnit(45.5, powertrain: .electric), "45.5 kWh")
        XCTAssertEqual(fmt.unitPrice(0.285, powertrain: .electric), "€0.285")
        XCTAssertEqual(fmt.efficiencyLabel(.gas), "L/100 km")
        XCTAssertEqual(fmt.efficiencyLabel(.electric), "kWh/100 km")
    }

    func testAddFormLogicConvertsMetricAndElectricProperly() {
        let metric = UnitPreset.metric.settings
        let gasCar = Vehicle(id: 1, name: "Civic", powertrain: .gas)
        let evCar = Vehicle(id: 2, name: "Model 3", powertrain: .electric)

        // Metric gas fill-up: 37.85411784 L @ 1.50/L over 482.8032 km (= 10 US gal @ $5.6781/gal over 300 mi)
        let gasForm = AddForm(
            vehicleId: 1,
            date: "2026-06-01",
            volume: "37.85411784",
            price: "1.50",
            distanceMode: .trip,
            trip: "482.8032"
        )
        let gasEval = AddFormLogic.evaluate(form: gasForm, vehicle: gasCar, fillUps: [], units: metric, defaultMode: .trip)
        XCTAssertTrue(gasEval.errors.isEmpty)
        let savedGas = try! XCTUnwrap(gasEval.fillUp)
        XCTAssertEqual(savedGas.gallons, 10.0, accuracy: 1e-4)
        XCTAssertEqual(savedGas.tripMiles, 300.0, accuracy: 1e-4)
        XCTAssertEqual(savedGas.cost, 37.85411784 * 1.50, accuracy: 1e-3)
        XCTAssertEqual(try! XCTUnwrap(gasEval.mpg), 30.0, accuracy: 1e-3)

        // Metric EV charge: 50 kWh @ 0.30/kWh over 321.8688 km (= 50 kWh @ 0.30/kWh over 200 mi => 4.0 mi/kWh)
        let evForm = AddForm(
            vehicleId: 2,
            date: "2026-06-02",
            volume: "50",
            price: "0.30",
            distanceMode: .trip,
            trip: "321.8688"
        )
        let evEval = AddFormLogic.evaluate(form: evForm, vehicle: evCar, fillUps: [], units: metric, defaultMode: .trip)
        XCTAssertTrue(evEval.errors.isEmpty)
        let savedEv = try! XCTUnwrap(evEval.fillUp)
        XCTAssertEqual(savedEv.gallons, 50.0, accuracy: 1e-6) // kWh NOT converted!
        XCTAssertEqual(savedEv.pricePerGallon, 0.30, accuracy: 1e-6) // $/kWh NOT converted!
        XCTAssertEqual(savedEv.tripMiles, 200.0, accuracy: 1e-4) // km -> miles converted!
        XCTAssertEqual(try! XCTUnwrap(evEval.mpg), 4.0, accuracy: 1e-3)
    }

    func testAddFormOdometerConversionAndValidation() {
        let metric = UnitPreset.metric.settings
        let car = Vehicle(id: 1, name: "RAV4", startOdometerMiles: 1000.0) // 1609.344 km

        // Entering 2000 km -> 1242.742 mi -> diff 242.742 mi
        let form = AddForm(vehicleId: 1, date: "2026-06-05", volume: "40", price: "1.60", distanceMode: .odometer, odometer: "2000")
        let eval = AddFormLogic.evaluate(form: form, vehicle: car, fillUps: [], units: metric, defaultMode: .odometer)
        XCTAssertTrue(eval.errors.isEmpty)
        XCTAssertEqual(try! XCTUnwrap(eval.milesSinceLast), 242.74238, accuracy: 0.01)

        // Entering lower odometer -> error
        let badForm = AddForm(vehicleId: 1, date: "2026-06-05", volume: "40", price: "1.60", distanceMode: .odometer, odometer: "1500")
        let badEval = AddFormLogic.evaluate(form: badForm, vehicle: car, fillUps: [], units: metric, defaultMode: .odometer)
        XCTAssertNotNil(badEval.errors[.odometer])
        XCTAssertNil(badEval.fillUp)
    }
}
