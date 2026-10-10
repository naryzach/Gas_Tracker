package com.example.gastracker

import android.content.Context
import android.util.Log
import com.google.gson.Gson
import com.google.gson.JsonParseException
import com.google.gson.reflect.TypeToken

class VehicleStorage(private val context: Context) {
    private val sharedPrefs = context.getSharedPreferences("vehicle_prefs", Context.MODE_PRIVATE)

    fun getVehicles(): MutableList<String> {
        val vehiclesJson = sharedPrefs.getString("vehicles", null) ?: return mutableListOf()
        return try {
            Gson().fromJson(vehiclesJson, object : TypeToken<MutableList<String>>() {}.type)
                ?: mutableListOf()
        } catch (e: JsonParseException) {
            Log.w("VehicleStorage", "Stored vehicle list was unreadable; starting empty", e)
            mutableListOf()
        }
    }

    fun saveVehicles(vehicles: MutableList<String>) {
        val vehiclesJson = Gson().toJson(vehicles)
        sharedPrefs.edit().putString("vehicles", vehiclesJson).apply()
    }

    /** Returns the stored spelling of [name], matched ignoring case, or null if it isn't stored. */
    fun canonicalName(name: String): String? =
        getVehicles().firstOrNull { it.equals(name, ignoreCase = true) }

    /** Adds [name] unless a vehicle with the same name (ignoring case) exists. Returns whether it was added. */
    fun addVehicle(name: String): Boolean {
        if (canonicalName(name) != null) return false
        val vehicles = getVehicles()
        vehicles.add(name)
        saveVehicles(vehicles)
        return true
    }

    fun removeVehicle(name: String) {
        val vehicles = getVehicles()
        if (vehicles.remove(name)) saveVehicles(vehicles)
    }
}
