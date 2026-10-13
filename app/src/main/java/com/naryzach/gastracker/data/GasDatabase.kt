package com.naryzach.gastracker.data

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.domain.VehicleType

/**
 * The app's database. It is a different file from the pre-2.0 database ("gas_usage.db"), which is only ever
 * read (see LegacyReader), never changed. Never drop a table in onUpgrade: add a step per version instead.
 */
class GasDatabase(context: Context) : SQLiteOpenHelper(context, NAME, null, VERSION) {

    override fun onConfigure(db: SQLiteDatabase) {
        db.setForeignKeyConstraintsEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            "CREATE TABLE vehicles (" +
                "id INTEGER PRIMARY KEY AUTOINCREMENT," +
                "name TEXT NOT NULL," +
                "type TEXT NOT NULL," +
                "color INTEGER NOT NULL," +
                "make TEXT," +
                "model TEXT," +
                "year INTEGER," +
                "tank_gallons REAL," +
                "fuel_type TEXT," +
                "start_odometer REAL," +
                "powertrain TEXT NOT NULL DEFAULT 'gas')"
        )
        db.execSQL(
            "CREATE TABLE fill_ups (" +
                "id INTEGER PRIMARY KEY AUTOINCREMENT," +
                "vehicle_id INTEGER NOT NULL REFERENCES vehicles(id) ON DELETE CASCADE," +
                "date TEXT NOT NULL," +
                "gallons REAL NOT NULL," +
                "price_per_gallon REAL NOT NULL," +
                "trip_miles REAL NOT NULL," +
                "odometer REAL," +
                "full_tank INTEGER NOT NULL DEFAULT 1," +
                "skipped_previous INTEGER NOT NULL DEFAULT 0," +
                "station TEXT," +
                "grade TEXT," +
                "notes TEXT," +
                "rating TEXT)"
        )
        db.execSQL("CREATE INDEX idx_fill_ups_vehicle_date ON fill_ups(vehicle_id, date)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) db.execSQL("ALTER TABLE vehicles ADD COLUMN powertrain TEXT NOT NULL DEFAULT 'gas'")
        if (oldVersion < 3) db.execSQL("ALTER TABLE fill_ups ADD COLUMN rating TEXT")
    }

    companion object {
        const val NAME = "gas_tracker.db"
        const val VERSION = 3

        fun vehicleValues(v: Vehicle) = ContentValues().apply {
            put("name", v.name)
            put("type", v.type.key)
            put("color", v.color)
            put("make", v.make)
            put("model", v.model)
            put("year", v.year)
            put("tank_gallons", v.tankGallons)
            put("fuel_type", v.fuelType)
            put("start_odometer", v.startOdometerMiles)
            put("powertrain", v.powertrain.key)
        }

        fun fillUpValues(f: FillUp) = ContentValues().apply {
            put("vehicle_id", f.vehicleId)
            put("date", f.date)
            put("gallons", f.gallons)
            put("price_per_gallon", f.pricePerGallon)
            put("trip_miles", f.tripMiles)
            put("odometer", f.odometerMiles)
            put("full_tank", if (f.fullTank) 1 else 0)
            put("skipped_previous", if (f.skippedPrevious) 1 else 0)
            put("station", f.station)
            put("grade", f.grade)
            put("notes", f.notes)
            put("rating", f.rating)
        }

        private fun Cursor.string(name: String): String? = getColumnIndexOrThrow(name).let { if (isNull(it)) null else getString(it) }
        private fun Cursor.double(name: String): Double? = getColumnIndexOrThrow(name).let { if (isNull(it)) null else getDouble(it) }
        private fun Cursor.int(name: String): Int? = getColumnIndexOrThrow(name).let { if (isNull(it)) null else getInt(it) }

        fun readVehicle(c: Cursor) = Vehicle(
            id = c.getLong(c.getColumnIndexOrThrow("id")),
            name = c.string("name").orEmpty(),
            type = VehicleType.fromKey(c.string("type")),
            color = c.getLong(c.getColumnIndexOrThrow("color")),
            make = c.string("make"),
            model = c.string("model"),
            year = c.int("year"),
            tankGallons = c.double("tank_gallons"),
            fuelType = c.string("fuel_type"),
            startOdometerMiles = c.double("start_odometer"),
            powertrain = Powertrain.fromKey(c.string("powertrain")),
        )

        fun readFillUp(c: Cursor) = FillUp(
            id = c.getLong(c.getColumnIndexOrThrow("id")),
            vehicleId = c.getLong(c.getColumnIndexOrThrow("vehicle_id")),
            date = c.string("date").orEmpty(),
            gallons = c.getDouble(c.getColumnIndexOrThrow("gallons")),
            pricePerGallon = c.getDouble(c.getColumnIndexOrThrow("price_per_gallon")),
            tripMiles = c.getDouble(c.getColumnIndexOrThrow("trip_miles")),
            odometerMiles = c.double("odometer"),
            fullTank = c.getInt(c.getColumnIndexOrThrow("full_tank")) != 0,
            skippedPrevious = c.getInt(c.getColumnIndexOrThrow("skipped_previous")) != 0,
            station = c.string("station"),
            grade = c.string("grade"),
            notes = c.string("notes"),
            rating = c.string("rating"),
        )
    }
}
