package com.example.gastracker

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.content.ContentValues
import android.database.Cursor
import android.util.Log
import java.io.File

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

        private const val SQL_DELETE_TABLE = "DROP TABLE IF EXISTS $TABLE_NAME"
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(SQL_CREATE_TABLE)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        db.execSQL(SQL_DELETE_TABLE)
        onCreate(db)
    }

    fun reset() {
        val db = this.writableDatabase
        db.execSQL(SQL_DELETE_TABLE)
        db.execSQL(SQL_CREATE_TABLE)
        //db.close()
    }

    fun insertContent(vehicle: String, gallons: Double, miles: Double, price: Double, date: String): Boolean {
        val db = writableDatabase
        val values = ContentValues().apply {
            put(COLUMN_VEHICLE, vehicle)
            put(COLUMN_GALLON, gallons)
            put(COLUMN_MILES, miles)
            put(COLUMN_PRICE, price)
            put(COLUMN_DATE, date)
        }
        val result = db.insert(TABLE_NAME, null, values)
        return result != -1L // If result is -1, insert failed
    }

    fun deleteEntry(entryId: Int) {
        val db= writableDatabase
        db.delete(TABLE_NAME, "$COLUMN_ID = ?", arrayOf(entryId.toString()))
        db.close()
    }

    fun getAllEntries(): List<FillUp> {
        val db = readableDatabase
        val projection = arrayOf(COLUMN_ID, COLUMN_VEHICLE, COLUMN_GALLON, COLUMN_MILES, COLUMN_PRICE, COLUMN_DATE)
        val cursor: Cursor = db.query(
            TABLE_NAME,
            projection,
            null,
            null,
            null,
            null,
            null
        )

        val fillUps = mutableListOf<FillUp>()
        with(cursor) {
            while (moveToNext()) {
                val id = getInt(getColumnIndexOrThrow(COLUMN_ID))
                val vehicle = getString(getColumnIndexOrThrow(COLUMN_VEHICLE))
                val gallons = getDouble(getColumnIndexOrThrow(COLUMN_GALLON))
                val miles = getDouble(getColumnIndexOrThrow(COLUMN_MILES))
                val price = getDouble(getColumnIndexOrThrow(COLUMN_PRICE))
                val date = getString(getColumnIndexOrThrow(COLUMN_DATE))

                Log.d("DatabaseHelper", "FillUp: $id, $vehicle, $gallons, $miles, $price, $date")
                fillUps.add(FillUp(id, vehicle, gallons, miles, price, date))
            }
        }
        cursor.close()
        Log.d("DatabaseHelper", "FillUps size: ${fillUps.size}")
        return fillUps
    }

    fun getMileageData(): List<Pair<String, Float>> {
        val entries = getAllEntries()
        val mileageData = mutableListOf<Pair<String, Float>>()
        for (i in 1 until entries.size) {
            val currentEntry = entries[i]
            val previousEntry = entries[i - 1]
            val milesDriven = currentEntry.miles - previousEntry.miles
            val gallonsUsed = currentEntry.gallons
            val mpg = (milesDriven / gallonsUsed).toFloat()
            mileageData.add(Pair(currentEntry.date, mpg))
        }
        return mileageData
    }

    // DatabaseHelper.kt
    fun getMileageDataForVehicle(vehicleName: String): List<Pair<String, Float>> {
        val entries = getAllEntries()
            .filter { it.vehicle == vehicleName }
            .sortedBy { it.date } // ensure chronological order

        val mileageData = mutableListOf<Pair<String, Float>>()

        for (i in 0 until entries.size) {
            val currentEntry = entries[i]
            //val previousEntry = entries[i - 1]

            val milesDriven = currentEntry.miles// - previousEntry.miles
            val gallonsUsed = currentEntry.gallons

            if (gallonsUsed > 0) {
                val mpg = (milesDriven / gallonsUsed).toFloat()
                mileageData.add(Pair(currentEntry.date, mpg))
            }
        }
        return mileageData
    }
}

data class FillUp(
    val id: Int,
    val vehicle: String,
    val gallons: Double,
    val miles: Double,
    val price: Double,
    val date: String
)