package com.example.gastracker

import android.app.Application
import com.example.gastracker.data.AppSettings
import com.example.gastracker.data.GasRepository

/** Holds the app-wide singletons: the database repository and the saved settings. */
class GasTrackerApp : Application() {
    val repository: GasRepository by lazy { GasRepository(this) }
    val settings: AppSettings by lazy { AppSettings(this) }
}
