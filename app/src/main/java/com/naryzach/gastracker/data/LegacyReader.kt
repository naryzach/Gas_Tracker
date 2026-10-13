package com.naryzach.gastracker.data

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import com.naryzach.gastracker.InputRules
import org.json.JSONArray

/** What the pre-2.0 app left behind: its fill-ups and its list of vehicle names. */
data class LegacyData(val rows: List<CsvFormat.Row>, val vehicleNames: List<String>, val skippedRows: Int)

/**
 * Reads the pre-2.0 database ("gas_usage.db") and vehicle list (SharedPreferences "vehicle_prefs") without
 * changing either, so the old data stays put as a fallback. Returns null when there is nothing to migrate.
 */
object LegacyReader {
    private const val TAG = "LegacyReader"
    private const val DB_NAME = "gas_usage.db"

    fun read(context: Context): LegacyData? {
        val names = readVehicleNames(context)
        val dbFile = context.getDatabasePath(DB_NAME)
        val rows = mutableListOf<CsvFormat.Row>()
        var skipped = 0
        if (dbFile.exists()) {
            try {
                SQLiteDatabase.openDatabase(dbFile.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                    db.rawQuery("SELECT vehicle, gallons, miles, price, date FROM fill_ups ORDER BY date, id", null).use { c ->
                        while (c.moveToNext()) {
                            val row = toRow(c.getString(0), c.getDouble(1), c.getDouble(2), c.getDouble(3), c.getString(4))
                            if (row == null) skipped++ else rows.add(row)
                        }
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "Could not read the old database", e)
            }
        }
        if (rows.isEmpty() && names.isEmpty() && skipped == 0) return null
        return LegacyData(rows, names, skipped)
    }

    /** Applies the same checks as a CSV import to one old row. */
    fun toRow(vehicle: String?, gallons: Double, miles: Double, price: Double, date: String?): CsvFormat.Row? {
        val name = InputRules.cleanVehicleName(vehicle.orEmpty()).ifEmpty { return null }
        if (gallons <= 0 || miles < 0 || price < 0) return null
        val normalized = InputRules.normalizeDate(date.orEmpty()) ?: return null
        return CsvFormat.Row(vehicle = name, date = normalized, gallons = gallons, miles = miles, price = price)
    }

    private fun readVehicleNames(context: Context): List<String> {
        val json = context.getSharedPreferences("vehicle_prefs", Context.MODE_PRIVATE).getString("vehicles", null) ?: return emptyList()
        return try {
            val array = JSONArray(json)
            (0 until array.length()).mapNotNull { i ->
                InputRules.cleanVehicleName(array.optString(i, "")).ifEmpty { null }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not read the old vehicle list", e)
            emptyList()
        }
    }
}
