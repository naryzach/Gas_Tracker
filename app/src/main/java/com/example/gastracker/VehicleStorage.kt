package com.example.gastracker

import android.content.Context
import android.util.Log
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken

class VehicleStorage(private val context: Context) {
    private val sharedPrefs = context.getSharedPreferences("vehicle_prefs", Context.MODE_PRIVATE)

    fun getVehicles(): MutableList<String> {
        val vehiclesJson = sharedPrefs.getString("vehicles", null)
        return if (vehiclesJson != null) {
            Gson().fromJson(vehiclesJson, object : TypeToken<MutableList<String>>() {}.type)
        } else {
            mutableListOf()
        }
    }

    fun saveVehicles(vehicles: MutableList<String>) {
        val vehiclesJson = Gson().toJson(vehicles)
        sharedPrefs.edit().putString("vehicles", vehiclesJson).apply()
    }
}