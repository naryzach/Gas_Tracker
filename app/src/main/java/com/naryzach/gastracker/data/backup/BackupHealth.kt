package com.naryzach.gastracker.data.backup

/** A one-glance verdict on automatic backups, shown in Settings and at the top of the Backup screen. */
enum class BackupHealth {
    /** Nowhere to back up to yet. */
    NOT_SET_UP,
    /** A place is chosen but nothing has been backed up yet. */
    WAITING,
    /** The last run failed (a server is off, a password changed, the folder was removed...). */
    PROBLEM,
    /** Automatic backups are on but haven't run for much longer than they should have. */
    OVERDUE,
    OK;

    companion object {
        private const val HOUR = 3_600_000L

        fun of(config: BackupConfig, status: BackupStatus, nowMillis: Long): BackupHealth {
            if (!config.hasDestination) return NOT_SET_UP
            if (status.lastError != null) return PROBLEM
            val last = listOfNotNull(status.lastCheckedAt, status.lastSuccessAt).maxOrNull() ?: return WAITING
            val hours = config.interval.hours
            // Android runs periodic work "about" every so often, and holds it back off Wi-Fi or on a low battery, so allow generous slack.
            if (hours != null && nowMillis - last > (hours * 2 + 24) * HOUR) return OVERDUE
            return OK
        }
    }
}
