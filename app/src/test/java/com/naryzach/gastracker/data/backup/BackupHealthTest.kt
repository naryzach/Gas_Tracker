package com.naryzach.gastracker.data.backup

import org.junit.Assert.assertEquals
import org.junit.Test

class BackupHealthTest {
    private val hour = 3_600_000L
    private val now = 1_000_000 * hour
    private val folder = FolderDestination("content://x", "Backups")
    private val daily = BackupConfig(interval = BackupInterval.DAILY, folder = folder)

    private fun health(config: BackupConfig, status: BackupStatus) = BackupHealth.of(config, status, now)

    @Test
    fun `with nowhere to back up it is not set up, even if an old error is lying around`() {
        assertEquals(BackupHealth.NOT_SET_UP, health(BackupConfig(), BackupStatus(lastError = "old")))
    }

    @Test
    fun `a paused destination counts as not set up`() {
        assertEquals(BackupHealth.NOT_SET_UP, health(daily.copy(folder = folder.copy(enabled = false)), BackupStatus()))
    }

    @Test
    fun `a destination with no backup yet is waiting`() {
        assertEquals(BackupHealth.WAITING, health(daily, BackupStatus()))
    }

    @Test
    fun `a recorded error means a problem`() {
        assertEquals(BackupHealth.PROBLEM, health(daily, BackupStatus(lastSuccessAt = now - hour, lastError = "NAS: disk is full")))
    }

    @Test
    fun `a recent success is fine`() {
        assertEquals(BackupHealth.OK, health(daily, BackupStatus(lastSuccessAt = now - 5 * hour)))
    }

    @Test
    fun `a run that found nothing new still counts as recent`() {
        assertEquals(BackupHealth.OK, health(daily, BackupStatus(lastSuccessAt = now - 400 * hour, lastCheckedAt = now - 2 * hour)))
    }

    @Test
    fun `daily backups that have not run for days are overdue, with slack for Android's scheduling`() {
        assertEquals(BackupHealth.OK, health(daily, BackupStatus(lastCheckedAt = now - 60 * hour)))
        assertEquals(BackupHealth.OVERDUE, health(daily, BackupStatus(lastCheckedAt = now - 80 * hour)))
    }

    @Test
    fun `manual-only backups are never overdue`() {
        assertEquals(BackupHealth.OK, health(daily.copy(interval = BackupInterval.OFF), BackupStatus(lastSuccessAt = now - 5000 * hour)))
    }
}
