package com.naryzach.gastracker.data

import android.content.Context
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Powertrain
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.domain.VehicleColors
import com.naryzach.gastracker.domain.VehicleType
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

data class ImportSummary(val imported: Int, val duplicates: Int, val invalid: Int, val newVehicles: Int)

/**
 * The single place the rest of the app reads and writes fill-ups and vehicles. Everything is kept in two
 * StateFlows that are re-read after each write; the data set is small enough that this is simpler than
 * incremental updates and can never drift out of sync with the database.
 */
class GasRepository(private val context: Context) {
    private val helper = GasDatabase(context)
    private val writeLock = Mutex()

    private val _vehicles = MutableStateFlow<List<Vehicle>>(emptyList())
    private val _fillUps = MutableStateFlow<List<FillUp>>(emptyList())
    private val _ready = MutableStateFlow(false)

    val vehicles: StateFlow<List<Vehicle>> = _vehicles.asStateFlow()
    val fillUps: StateFlow<List<FillUp>> = _fillUps.asStateFlow()
    val ready: StateFlow<Boolean> = _ready.asStateFlow()

    /** Opens the database, brings over data from the pre-2.0 app once, and publishes the first state. */
    suspend fun load() {
        withContext(Dispatchers.IO) {
            writeLock.withLock {
                migrateLegacyIfNeeded()
                refresh()
            }
        }
        _ready.value = true
    }

    private fun refresh() {
        val db = helper.readableDatabase
        _vehicles.value = readVehicles(db)
        _fillUps.value = readFillUps(db)
    }

    private fun readVehicles(db: SQLiteDatabase): List<Vehicle> =
        db.query("vehicles", null, null, null, null, null, "id ASC").use { c ->
            buildList { while (c.moveToNext()) add(GasDatabase.readVehicle(c)) }
        }

    private fun readFillUps(db: SQLiteDatabase): List<FillUp> =
        db.query("fill_ups", null, null, null, null, null, "date ASC, id ASC").use { c ->
            buildList { while (c.moveToNext()) add(GasDatabase.readFillUp(c)) }
        }

    private suspend fun <T> write(block: (SQLiteDatabase) -> T): T = withContext(Dispatchers.IO) {
        writeLock.withLock {
            val result = block(helper.writableDatabase)
            refresh()
            result
        }
    }

    // ---- vehicles ----

    suspend fun addVehicle(vehicle: Vehicle): Long =
        write { db -> db.insertOrThrow("vehicles", null, GasDatabase.vehicleValues(vehicle)) }

    suspend fun updateVehicle(vehicle: Vehicle) {
        write { db -> db.update("vehicles", GasDatabase.vehicleValues(vehicle), "id = ?", arrayOf(vehicle.id.toString())) }
    }

    /** Deletes the vehicle and, through the foreign key, all of its fill-ups. */
    suspend fun deleteVehicle(id: Long) {
        write { db -> db.delete("vehicles", "id = ?", arrayOf(id.toString())) }
    }

    // ---- fill-ups ----

    suspend fun addFillUp(fillUp: FillUp): Long =
        write { db -> db.insertOrThrow("fill_ups", null, GasDatabase.fillUpValues(fillUp)) }

    suspend fun updateFillUp(fillUp: FillUp) {
        write { db -> db.update("fill_ups", GasDatabase.fillUpValues(fillUp), "id = ?", arrayOf(fillUp.id.toString())) }
    }

    suspend fun deleteFillUp(id: Long) {
        write { db -> db.delete("fill_ups", "id = ?", arrayOf(id.toString())) }
    }

    suspend fun deleteAllFillUps() {
        write { db -> db.delete("fill_ups", null, null) }
    }

    /** Replaces every vehicle and fill-up with the given ones, all or nothing (used by Restore). Vehicle ids are kept. */
    suspend fun replaceAll(vehicles: List<Vehicle>, fillUps: List<FillUp>) {
        write { db ->
            db.beginTransaction()
            try {
                db.delete("fill_ups", null, null)
                db.delete("vehicles", null, null)
                vehicles.forEach { v ->
                    db.insertOrThrow("vehicles", null, GasDatabase.vehicleValues(v).apply { if (v.id > 0) put("id", v.id) })
                }
                fillUps.forEach { db.insertOrThrow("fill_ups", null, GasDatabase.fillUpValues(it)) }
                db.setTransactionSuccessful()
            } finally {
                db.endTransaction()
            }
        }
    }

    // ---- import and export ----

    /** Every fill-up as a CSV row, oldest first. */
    fun exportRows(): List<CsvFormat.Row> = rowsOf(_vehicles.value, _fillUps.value)

    private fun rowsOf(vehicles: List<Vehicle>, fillUps: List<FillUp>): List<CsvFormat.Row> {
        val names = vehicles.associate { it.id to it.name }
        val electricIds = vehicles.filter { it.isElectric }.map { it.id }.toSet()
        return fillUps.sortedWith(compareBy({ it.date }, { it.id })).mapNotNull { f ->
            val name = names[f.vehicleId] ?: return@mapNotNull null
            CsvFormat.Row(
                vehicle = name, date = f.date, gallons = f.gallons, miles = f.tripMiles, price = f.pricePerGallon,
                odometer = f.odometerMiles, fullTank = f.fullTank, missedPrevious = f.skippedPrevious,
                station = f.station, grade = f.grade, notes = f.notes, electric = electricIds.contains(f.vehicleId), rating = f.rating,
            )
        }
    }

    /**
     * Imports CSV lines: matches vehicles by name (ignoring case), skips rows you already have, creates any
     * new vehicles, and reports what happened.
     */
    suspend fun importCsv(lines: List<String>): ImportSummary = write { db ->
        val parsed = CsvFormat.parse(lines)
        val vehicles = readVehicles(db)
        val canonicalNames = vehicles.associate { it.name.lowercase() to it.name }
        val named = parsed.rows.map { r -> canonicalNames[r.vehicle.lowercase()]?.let { r.copy(vehicle = it) } ?: r }
        val (incoming, mismatched) = CsvFormat.separateMismatched(named, vehicles.associate { it.name to it.isElectric })
        val existing = rowsOf(vehicles, readFillUps(db))
        val (fresh, duplicates) = CsvFormat.dropExisting(existing, incoming)
        val (created, inserted) = insertRows(db, vehicles, fresh)
        ImportSummary(imported = inserted, duplicates = duplicates, invalid = parsed.invalidRows + mismatched, newVehicles = created)
    }

    /**
     * Inserts [rows] in one transaction, creating a vehicle for each name not already in [vehicles]
     * (type guessed from the usual fill size, color handed out in order). Returns (vehicles created, fill-ups inserted).
     */
    private fun insertRows(db: SQLiteDatabase, vehicles: List<Vehicle>, rows: List<CsvFormat.Row>, firstNames: List<String> = emptyList()): Pair<Int, Int> {
        val idByName = vehicles.associate { it.name.lowercase() to it.id }.toMutableMap()
        val wanted = (firstNames + rows.map { it.vehicle }).distinctBy { it.lowercase() }.filter { it.lowercase() !in idByName }
        var created = 0
        var inserted = 0
        db.beginTransaction()
        try {
            wanted.forEachIndexed { i, name ->
                val its = rows.filter { it.vehicle.equals(name, ignoreCase = true) }
                val electric = its.firstOrNull()?.electric == true
                val type = if (its.isEmpty() || electric) VehicleType.CAR else VehicleType.inferFromAverageGallons(its.map { it.gallons }.average())
                val vehicle = Vehicle(
                    name = name, type = type, color = VehicleColors.forIndex(vehicles.size + i),
                    powertrain = if (electric) Powertrain.ELECTRIC else Powertrain.GAS,
                )
                idByName[name.lowercase()] = db.insertOrThrow("vehicles", null, GasDatabase.vehicleValues(vehicle))
                created++
            }
            for (r in rows) {
                val vehicleId = idByName[r.vehicle.lowercase()] ?: continue
                db.insertOrThrow(
                    "fill_ups", null,
                    GasDatabase.fillUpValues(
                        FillUp(
                            vehicleId = vehicleId, date = r.date, gallons = r.gallons, pricePerGallon = r.price,
                            tripMiles = r.miles, odometerMiles = r.odometer, fullTank = r.fullTank,
                            skippedPrevious = r.missedPrevious, station = r.station, grade = r.grade, notes = r.notes, rating = r.rating,
                        )
                    )
                )
                inserted++
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return created to inserted
    }

    // ---- bringing over data from the pre-2.0 app ----

    private fun migrateLegacyIfNeeded() {
        val meta = context.getSharedPreferences("gas_tracker_meta", Context.MODE_PRIVATE)
        if (meta.getBoolean("legacy_migrated", false)) return
        val db = helper.writableDatabase
        // Only migrate into an empty database; the old files are never modified or deleted.
        if (DatabaseUtils.queryNumEntries(db, "vehicles") == 0L) {
            LegacyReader.read(context)?.let { legacy ->
                insertRows(db, emptyList(), legacy.rows, firstNames = legacy.vehicleNames)
            }
        }
        meta.edit().putBoolean("legacy_migrated", true).apply()
    }
}
