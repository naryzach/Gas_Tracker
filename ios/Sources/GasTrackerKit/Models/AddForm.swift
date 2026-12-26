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

    /// The form for changing a saved fill-up.
    public init(editing fillUp: FillUp, electric: Bool, units: UnitSettings) {
        let volume = electric ? fillUp.gallons : UnitsConverter.volumeOf(gallons: fillUp.gallons, unit: units.volume)
        let price = electric ? fillUp.pricePerGallon : UnitsConverter.priceOf(pricePerGallon: fillUp.pricePerGallon, unit: units.volume)
        func distance(_ miles: Double) -> String {
            GasFormatter.inputString(UnitsConverter.distanceOf(miles: miles, unit: units.distance), decimals: 1)
        }
        self.init(
            vehicleId: fillUp.vehicleId,
            date: fillUp.date,
            volume: GasFormatter.inputString(volume, decimals: 3),
            price: GasFormatter.inputString(price, decimals: 3),
            distanceMode: fillUp.odometerMiles != nil ? .odometer : .trip,
            trip: distance(fillUp.tripMiles),
            odometer: fillUp.odometerMiles.map(distance) ?? "",
            fullTank: fillUp.fullTank,
            missedPrevious: fillUp.skippedPrevious,
            station: fillUp.station ?? "",
            grade: fillUp.grade,
            rating: fillUp.rating,
            notes: fillUp.notes ?? "",
            detailsOpen: fillUp.station != nil || fillUp.grade != nil || fillUp.rating != nil || fillUp.notes != nil || fillUp.skippedPrevious
        )
    }

    public var hasInput: Bool {
        !volume.isEmpty || !price.isEmpty || !trip.isEmpty || !odometer.isEmpty
    }

    public static func todayString() -> String { CalendarDay.text(from: Date()) }
}

/// A saved fill-up that is being changed, and the form as it was opened.
public struct EditedFillUp: Equatable, Sendable {
    public let fillUp: FillUp
    public let electric: Bool
    public let form: AddForm

    public init(fillUp: FillUp, electric: Bool, units: UnitSettings) {
        self.fillUp = fillUp
        self.electric = electric
        self.form = AddForm(editing: fillUp, electric: electric, units: units)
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
    /// - Parameter original: the fill-up that is being changed. What was not touched in its form keeps its exact value: the
    ///   form shows rounded numbers in the chosen units. `fillUps` are all the others.
    public static func evaluate(
        form: AddForm,
        vehicle: Vehicle?,
        fillUps: [FillUp],
        units: UnitSettings,
        defaultMode: DistanceMode,
        original: EditedFillUp? = nil
    ) -> FormEvaluation {
        var errors: [FormField: String] = [:]
        if vehicle == nil {
            errors[.vehicle] = "Add a vehicle first"
        }

        let electric = vehicle?.isElectric == true

        let sameKind = original?.electric == electric ? original : nil

        var gallons: Double? = InputRules.parseNumber(form.volume).flatMap { raw in
            let converted = electric ? raw : UnitsConverter.gallonsOf(volume: raw, unit: units.volume)
            return converted > 0 ? converted : nil
        }
        if let sameKind, sameKind.form.volume == form.volume { gallons = sameKind.fillUp.gallons }
        if gallons == nil {
            errors[.volume] = electric ? "Enter the kWh added" : "Enter the amount of fuel"
        }

        var pricePerGallon: Double? = InputRules.parseNumber(form.price).flatMap { raw in
            guard raw >= 0 else { return nil }
            return electric ? raw : UnitsConverter.pricePerGallonOf(pricePerUnit: raw, unit: units.volume)
        }
        if let sameKind, sameKind.form.price == form.price { pricePerGallon = sameKind.fillUp.pricePerGallon }
        if pricePerGallon == nil {
            errors[.price] = "Enter the price"
        }

        let mode = form.distanceMode ?? defaultMode
        let previousOdo = vehicle.flatMap { previousOdometer(vehicle: $0, fillUps: fillUps, date: form.date, before: original?.fillUp.id ?? .max) }

        var tripMiles: Double? = nil
        var odometerMiles: Double? = nil
        var sinceLast: Double? = nil

        if mode == .trip {
            tripMiles = InputRules.parseNumber(form.trip).flatMap { raw in
                guard raw >= 0 else { return nil }
                return UnitsConverter.milesOf(distance: raw, unit: units.distance)
            }
            if let original, original.form.trip == form.trip { tripMiles = original.fillUp.tripMiles }
            if tripMiles == nil {
                errors[.distance] = "Enter the distance driven (0 or more)"
            }
        } else {
            odometerMiles = InputRules.parseNumber(form.odometer).flatMap { raw in
                guard raw > 0 else { return nil }
                return UnitsConverter.milesOf(distance: raw, unit: units.distance)
            }
            if let original, original.form.odometer == form.odometer, let odo = original.fillUp.odometerMiles { odometerMiles = odo }
            if let original, original.fillUp.odometerMiles != nil, original.form.odometer == form.odometer,
               original.form.date == form.date, original.fillUp.vehicleId == vehicle?.id {
                // Nothing about the distance has changed, so it stays as it was saved or imported.
                tripMiles = original.fillUp.tripMiles
                sinceLast = original.fillUp.tripMiles > 0 ? original.fillUp.tripMiles : nil
            } else if let odo = odometerMiles {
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
                id: original?.fillUp.id ?? .max,
                vehicleId: v.id,
                date: normalizedDate,
                gallons: g,
                pricePerGallon: p,
                tripMiles: t,
                fullTank: true
            )
            let combined = fillUps.filter { $0.vehicleId == v.id } + [candidate]
            mpg = Efficiency.mpgByFillUp(combined)[candidate.id]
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

    /// The last reading up to that day. On the day itself only the fill-ups that were logged before `id` count.
    public static func previousOdometer(vehicle: Vehicle, fillUps: [FillUp], date: String, before id: Int64 = .max) -> Double? {
        let matching = fillUps.filter {
            $0.vehicleId == vehicle.id && $0.odometerMiles != nil && ($0.date < date || ($0.date == date && $0.id < id))
        }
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
