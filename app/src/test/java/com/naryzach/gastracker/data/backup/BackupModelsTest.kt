package com.naryzach.gastracker.data.backup

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BackupModelsTest {
    @Test
    fun `a server is named by its host and folder`() {
        assertEquals("nas.local/GasTracker/Backups", WebDavDestination("https://nas.local:5006/GasTracker/Backups/", "me").displayName)
        assertEquals("nas.local", WebDavDestination("https://nas.local/", "me").displayName)
        assertEquals("10.0.2.2", WebDavDestination("https://10.0.2.2:8443", "me").host)
    }

    @Test
    fun `backups only run when at least one destination is switched on`() {
        val folder = FolderDestination("content://x", "Backups")
        assertFalse(BackupConfig().hasDestination)
        assertTrue(BackupConfig(folder = folder).hasDestination)
        assertFalse(BackupConfig(folder = folder.copy(enabled = false)).hasDestination)
        assertTrue(BackupConfig(folder = folder.copy(enabled = false), webdav = WebDavDestination("https://a/b", "u")).hasDestination)
    }

    @Test
    fun `intervals map to hours`() {
        assertEquals(null, BackupInterval.OFF.hours)
        assertEquals(24L, BackupInterval.DAILY.hours)
        assertEquals(168L, BackupInterval.WEEKLY.hours)
    }
}
