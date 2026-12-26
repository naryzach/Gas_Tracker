package com.naryzach.gastracker.data.backup

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.await
import androidx.work.workDataOf
import com.naryzach.gastracker.GasTrackerApp
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import java.util.concurrent.TimeUnit

/** The scheduled backup, which runs in the background when Android says it's a good time (network, battery), and the one started by hand. */
class BackupWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val backups = (applicationContext as GasTrackerApp).backupManager
        if (inputData.getBoolean(BY_HAND, false)) {
            backups.byHand = null
            // when Android stops the job, because the network is gone or it takes too long, it starts it again from the beginning: not for ever
            backups.byHand = if (runAttemptCount < 3) backups.backupNow(auto = false) else backups.giveUp()
            return Result.success() // what went wrong is on the Backup screen, and the person decides when to try again
        }
        val outcome = backups.backupNow(auto = true)
        return when {
            outcome.ok || outcome.skippedUnchanged || !outcome.attempted -> Result.success()
            runAttemptCount < 3 -> Result.retry() // a server that was briefly unreachable
            else -> Result.success() // the failure is recorded and shown in Settings; the next scheduled run tries again
        }
    }

    companion object {
        /** Set for a backup the person has asked for. */
        const val BY_HAND = "by_hand"
    }
}

object BackupScheduler {
    private const val NAME = "gas-tracker-auto-backup"
    private const val BY_HAND_NAME = "gas-tracker-backup-by-hand"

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

    /**
     * Starts a backup the person has asked for. It is a job of its own and not part of the screen that asks for it: a few seconds after an app has
     * left the screen, or the screen has gone off, Android closes its connections, and an upload would break off. A job like this one keeps them,
     * and unlike a foreground service it needs no permission and no declaration on Google Play.
     */
    suspend fun startByHand(context: Context, config: BackupConfig) {
        val request = OneTimeWorkRequestBuilder<BackupWorker>()
            .setInputData(workDataOf(BackupWorker.BY_HAND to true))
            // older versions of Android have no such jobs, but they close the connections only with the battery saver on
            .apply { if (Build.VERSION.SDK_INT >= 31) setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST).setConstraints(networkForByHand(context, config)) }
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(BY_HAND_NAME, ExistingWorkPolicy.KEEP, request).await()
    }

    /**
     * With the battery saver on, a job keeps its connections only if it has asked for a network. It is asked for when the phone is online: a phone that
     * isn't would wait for the internet although the server may be in the same house, or not say that there is no connection.
     */
    private fun networkForByHand(context: Context, config: BackupConfig): Constraints {
        val connections = context.getSystemService(ConnectivityManager::class.java)
        val online = connections.getNetworkCapabilities(connections.activeNetwork)
            ?.let { it.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) && it.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) } == true
        val needed = online && config.webdav?.enabled == true
        return Constraints.Builder().setRequiredNetworkType(if (needed) NetworkType.CONNECTED else NetworkType.NOT_REQUIRED).build()
    }

    fun runningByHand(context: Context): Flow<Boolean> =
        WorkManager.getInstance(context).getWorkInfosForUniqueWorkFlow(BY_HAND_NAME).map { work -> work.any { !it.state.isFinished } }
}
