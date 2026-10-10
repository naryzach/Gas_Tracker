package com.example.gastracker

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.content.ContentValues

class DatabaseHelper(context: Context) : SQLiteOpenHelper(context, DATABASE_NAME, null, DATABASE_VERSION) {

    companion object {
        private const val DATABASE_NAME = "gas_usage.db"
        private const val DATABASE_VERSION = 1

        private const val TABLE_NAME = "fill_ups"
        private const val COLUMN_ID = "id"
        private const val COLUMN_VEHICLE = "vehicle"
        private const val COLUMN_GALLON = "gallons"
        private const val COLUMN_MILES = "miles"
        private const val COLUMN_PRICE = "price"
        private const val COLUMN_DATE = "date"

        private const val SQL_CREATE_TABLE = "CREATE TABLE $TABLE_NAME (" +
                "$COLUMN_ID INTEGER PRIMARY KEY AUTOINCREMENT," +
                "$COLUMN_VEHICLE TEXT," +
                "$COLUMN_GALLON DOUBLE," +
                "$COLUMN_MILES DOUBLE," +
                "$COLUMN_PRICE DOUBLE," +
                "$COLUMN_DATE TEXT)"
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(SQL_CREATE_TABLE)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Never drop the table here: it holds the user's only copy of their fill-ups.
        // For each schema change, bump DATABASE_VERSION and add a step such as:
        //   if (oldVersion < 2) db.execSQL("ALTER TABLE $TABLE_NAME ADD COLUMN ...")
    }

    /** Deletes every fill-up. */
    fun reset() {
        writableDatabase.delete(TABLE_NAME, null, null)
    }

    private fun FillUp.toValues() = ContentValues().apply {
        put(COLUMN_VEHICLE, vehicle)
        put(COLUMN_GALLON, gallons)
        put(COLUMN_MILES, miles)
        put(COLUMN_PRICE, price)
        put(COLUMN_DATE, date)
    }

    fun insertContent(vehicle: String, gallons: Double, miles: Double, price: Double, date: String): Boolean {
        val result = writableDatabase.insert(TABLE_NAME, null, FillUp(0, vehicle, gallons, miles, price, date).toValues())
        return result != -1L // If result is -1, insert failed
    }

    /** Inserts all [entries] in a single transaction. Returns how many were stored. */
    fun insertAll(entries: List<FillUp>): Int {
        val db = writableDatabase
        var inserted = 0
        db.beginTransaction()
        try {
            for (entry in entries) {
                if (db.insert(TABLE_NAME, null, entry.toValues()) != -1L) inserted++
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        return inserted
    }

    fun deleteEntry(entryId: Int) {
        writableDatabase.delete(TABLE_NAME, "$COLUMN_ID = ?", arrayOf(entryId.toString()))
    }

    /** All fill-ups, oldest first (ties broken by the order they were added). */
    fun getAllEntries(): List<FillUp> {
        val projection = arrayOf(COLUMN_ID, COLUMN_VEHICLE, COLUMN_GALLON, COLUMN_MILES, COLUMN_PRICE, COLUMN_DATE)
        val fillUps = mutableListOf<FillUp>()
        readableDatabase.query(
            TABLE_NAME, projection, null, null, null, null,
            "$COLUMN_DATE ASC, $COLUMN_ID ASC"
        ).use { cursor ->
            while (cursor.moveToNext()) {
                fillUps.add(
                    FillUp(
                        id = cursor.getInt(cursor.getColumnIndexOrThrow(COLUMN_ID)),
                        vehicle = cursor.getString(cursor.getColumnIndexOrThrow(COLUMN_VEHICLE)) ?: "",
                        gallons = cursor.getDouble(cursor.getColumnIndexOrThrow(COLUMN_GALLON)),
                        miles = cursor.getDouble(cursor.getColumnIndexOrThrow(COLUMN_MILES)),
                        price = cursor.getDouble(cursor.getColumnIndexOrThrow(COLUMN_PRICE)),
                        date = cursor.getString(cursor.getColumnIndexOrThrow(COLUMN_DATE)) ?: ""
                    )
                )
            }
        }
        return fillUps
    }

    /** Names of every vehicle that has at least one fill-up. */
    fun getVehicleNames(): List<String> =
        getAllEntries().map { it.vehicle }.distinct()

    /**
     * MPG for each of a vehicle's fill-ups, oldest first, as (date, mpg) pairs.
     * "Miles" is the distance driven on that tank, so a fill-up with 0 miles has no MPG and is skipped.
     */
    fun getMileageDataForVehicle(vehicleName: String): List<Pair<String, Float>> =
        getAllEntries()
            .filter { it.vehicle == vehicleName && it.gallons > 0 && it.miles > 0 }
            .map { Pair(it.date, (it.miles / it.gallons).toFloat()) }
}

data class FillUp(
    val id: Int,
    val vehicle: String,
    val gallons: Double,
    val miles: Double,
    val price: Double,
    val date: String
)
