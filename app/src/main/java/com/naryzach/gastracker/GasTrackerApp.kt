package com.naryzach.gastracker

import android.app.Application
import com.naryzach.gastracker.data.AppSettings
import com.naryzach.gastracker.data.GasRepository
import com.naryzach.gastracker.data.backup.BackupManager
import com.naryzach.gastracker.data.backup.BackupScheduler
import com.naryzach.gastracker.data.backup.BackupSettingsStore
import com.naryzach.gastracker.data.backup.SecretStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

/** Holds the app-wide singletons: the database repository, the saved settings, and the backup machinery. */
class GasTrackerApp : Application() {
    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    val repository: GasRepository by lazy { GasRepository(this) }
    val settings: AppSettings by lazy { AppSettings(this) }
    val backupSettings: BackupSettingsStore by lazy { BackupSettingsStore(this) }
    val backupManager: BackupManager by lazy { BackupManager(this, repository, settings, backupSettings, SecretStore(this)) }

    override fun onCreate() {
        super.onCreate()
        // Keep the background schedule in step with the settings, whichever screen changes them.
        appScope.launch {
            backupSettings.config.distinctUntilChanged().collect { BackupScheduler.apply(this@GasTrackerApp, it) }
        }
    }
}
