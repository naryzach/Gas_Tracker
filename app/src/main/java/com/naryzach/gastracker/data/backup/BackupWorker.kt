package com.naryzach.gastracker.data.backup

import android.content.Context
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.naryzach.gastracker.GasTrackerApp
import java.util.concurrent.TimeUnit

/** The scheduled backup. Runs in the background when Android says it's a good time (network, battery). */
class BackupWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val app = applicationContext as GasTrackerApp
        val outcome = app.backupManager.backupNow(auto = true)
        return when {
            outcome.ok || outcome.skippedUnchanged || !outcome.attempted -> Result.success()
            runAttemptCount < 3 -> Result.retry() // a server that was briefly unreachable
            else -> Result.success() // the failure is recorded and shown in Settings; the next scheduled run tries again
        }
    }
}

object BackupScheduler {
    private const val NAME = "gas-tracker-auto-backup"

    /** Makes the schedule match the settings: off, daily or weekly, with the network and battery rules the user chose. */
    fun apply(context: Context, config: BackupConfig) {
        val work = WorkManager.getInstance(context)
        val hours = config.interval.hours
        if (hours == null || !config.hasDestination) {
            work.cancelUniqueWork(NAME)
            return
        }
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(if (config.wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED)
            .setRequiresBatteryNotLow(true)
            .build()
        val request = PeriodicWorkRequestBuilder<BackupWorker>(hours, TimeUnit.HOURS)
            .setConstraints(constraints)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 15, TimeUnit.MINUTES)
            .build()
        work.enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.UPDATE, request)
    }
}
