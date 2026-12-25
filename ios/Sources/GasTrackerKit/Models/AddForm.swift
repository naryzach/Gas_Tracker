import Foundation

public enum DistanceMode: String, Codable, CaseIterable, Sendable {
    case trip
    case odometer
}

public enum FormField: Hashable, Sendable {
    case vehicle
    case volume
    case price
    case distance
    case odometer
}

/// Raw user input on the Add / Edit screen, in the user's current display units.
public struct AddForm: Equatable, Sendable {
    public var vehicleId: Int64
    public var date: String // yyyy-MM-dd
    public var volume: String
    public var price: String
    /// nil means "use default from Settings".
    public var distanceMode: DistanceMode?
    public var trip: String
    public var odometer: String
    public var fullTank: Bool
    public var missedPrevious: Bool
    public var station: String
    public var grade: String?
    public var rating: String?
    public var notes: String
    /// nil means "use default from Settings".
    public var detailsOpen: Bool?

    public init(
        vehicleId: Int64 = 0,
        date: String = AddForm.todayString(),
        volume: String = "",
        price: String = "",
        distanceMode: DistanceMode? = nil,
        trip: String = "",
        odometer: String = "",
        fullTank: Bool = true,
        missedPrevious: Bool = false,
        station: String = "",
        grade: String? = nil,
        rating: String? = nil,
        notes: String = "",
        detailsOpen: Bool? = nil
    ) {
        self.vehicleId = vehicleId
        self.date = date
        self.volume = volume
        self.price = price
        self.distanceMode = distanceMode
        self.trip = trip
        self.odometer = odometer
        self.fullTank = fullTank
        self.missedPrevious = missedPrevious
        self.station = station
        self.grade = grade
        self.rating = rating
        self.notes = notes
        self.detailsOpen = detailsOpen
    }

    public var hasInput: Bool {
        !volume.isEmpty || !price.isEmpty || !trip.isEmpty || !odometer.isEmpty
    }

    public static func todayString() -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: Date())
    }
}

public struct FormEvaluation: Equatable, Sendable {
    public let fillUp: FillUp?
    public let errors: [FormField: String]
    public let total: Double?
    /// Canonical MPG (or mi/kWh for electric) for this fill-up when full-tank with known distance.
    public let mpg: Double?
    public let milesSinceLast: Double?
    public let previousOdometerMiles: Double?

    public init(
        fillUp: FillUp?,
        errors: [FormField: String],
        total: Double?,
        mpg: Double?,
        milesSinceLast: Double?,
        previousOdometerMiles: Double?
    ) {
        self.fillUp = fillUp
        self.errors = errors
        self.total = total
        self.mpg = mpg
        self.milesSinceLast = milesSinceLast
        self.previousOdometerMiles = previousOdometerMiles
    }
}

/// Evaluates `AddForm` into canonical storage units (US gallons & miles, or kWh & miles for EV).
public enum AddFormLogic {
    public static func evaluate(
        form: AddForm,
        vehicle: Vehicle?,
        fillUps: [FillUp],
        units: UnitSettings,
        defaultMode: DistanceMode
    ) -> FormEvaluation {
        var errors: [FormField: String] = [:]
        if vehicle == nil {
            errors[.vehicle] = "Add a vehicle first"
        }

        let electric = vehicle?.isElectric == true

        let gallons: Double? = InputRules.parseNumber(form.volume).flatMap { raw in
            let converted = electric ? raw : UnitsConverter.gallonsOf(volume: raw, unit: units.volume)
            return converted > 0 ? converted : nil
        }
        if gallons == nil {
            errors[.volume] = electric ? "Enter the kWh added" : "Enter the amount of fuel"
        }

        let pricePerGallon: Double? = InputRules.parseNumber(form.price).flatMap { raw in
            guard raw >= 0 else { return nil }
            return electric ? raw : UnitsConverter.pricePerGallonOf(pricePerUnit: raw, unit: units.volume)
        }
        if pricePerGallon == nil {
            errors[.price] = "Enter the price"
        }

        let mode = form.distanceMode ?? defaultMode
        let previousOdo = vehicle.flatMap { previousOdometer(vehicle: $0, fillUps: fillUps, date: form.date) }

        var tripMiles: Double? = nil
        var odometerMiles: Double? = nil
        var sinceLast: Double? = nil

        if mode == .trip {
            tripMiles = InputRules.parseNumber(form.trip).flatMap { raw in
                guard raw >= 0 else { return nil }
                return UnitsConverter.milesOf(distance: raw, unit: units.distance)
            }
            if tripMiles == nil {
                errors[.distance] = "Enter the distance driven (0 or more)"
            }
        } else {
            odometerMiles = InputRules.parseNumber(form.odometer).flatMap { raw in
                guard raw > 0 else { return nil }
                return UnitsConverter.milesOf(distance: raw, unit: units.distance)
            }
            if let odo = odometerMiles {
                if let prev = previousOdo {
                    if odo <= prev {
                        errors[.odometer] = "Must be higher than the last reading"
                    } else {
                        sinceLast = odo - prev
                        tripMiles = sinceLast
                    }
                } else {
                    tripMiles = 0.0
                }
            } else {
                errors[.odometer] = "Enter the odometer reading"
            }
        }

        let total: Double? = (gallons != nil && pricePerGallon != nil) ? (gallons! * pricePerGallon!) : nil

        let normalizedDate = InputRules.normalizeDate(form.date) ?? AddForm.todayString()
        let trimmedStation = form.station.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = form.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let fillUp: FillUp?
        if errors.isEmpty, let v = vehicle, let g = gallons, let p = pricePerGallon, let t = tripMiles {
            fillUp = FillUp(
                vehicleId: v.id,
                date: normalizedDate,
                gallons: g,
                pricePerGallon: p,
                tripMiles: t,
                odometerMiles: odometerMiles,
                fullTank: form.fullTank,
                skippedPrevious: form.missedPrevious,
                station: trimmedStation.isEmpty ? nil : trimmedStation,
                grade: form.grade,
                notes: trimmedNotes.isEmpty ? nil : trimmedNotes,
                rating: form.rating
            )
        } else {
            fillUp = nil
        }

        let mpg: Double?
        if let v = vehicle, let g = gallons, let p = pricePerGallon, let t = tripMiles, form.fullTank, !form.missedPrevious {
            let candidate = FillUp(
                id: Int64.max,
                vehicleId: v.id,
                date: normalizedDate,
                gallons: g,
                pricePerGallon: p,
                tripMiles: t,
                fullTank: true
            )
            let combined = fillUps.filter { $0.vehicleId == v.id } + [candidate]
            mpg = Efficiency.mpgByFillUp(combined)[Int64.max]
        } else {
            mpg = nil
        }

        return FormEvaluation(
            fillUp: fillUp,
            errors: errors,
            total: total,
            mpg: mpg,
            milesSinceLast: sinceLast,
            previousOdometerMiles: previousOdo
        )
    }

    public static func previousOdometer(vehicle: Vehicle, fillUps: [FillUp], date: String) -> Double? {
        let matching = fillUps.filter { $0.vehicleId == vehicle.id && $0.odometerMiles != nil && $0.date <= date }
        let latest = matching.max { a, b in
            if a.date != b.date { return a.date < b.date }
            return a.id < b.id
        }
        return latest?.odometerMiles ?? vehicle.startOdometerMiles
    }

    public static func lastFillUp(vehicleId: Int64, fillUps: [FillUp]) -> FillUp? {
        fillUps.filter { $0.vehicleId == vehicleId }.max { a, b in
            if a.date != b.date { return a.date < b.date }
            return a.id < b.id
        }
    }

    /// 10th to 90th percentile of full-tank trip distances (in miles) once `minSamples` exist.
    public static func typicalTrip(vehicleId: Int64, fillUps: [FillUp], minSamples: Int = 6) -> (Double, Double)? {
        let trips = Efficiency.intervals(for: fillUps.filter { $0.vehicleId == vehicleId }).map(\.miles).sorted()
        guard trips.count >= minSamples else { return nil }
        func percentile(_ p: Double) -> Double {
            let idx = max(0, min(trips.count - 1, Int(Double(trips.count - 1) * p)))
            return trips[idx]
        }
        return (percentile(0.10), percentile(0.90))
    }
}
