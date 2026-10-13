package com.naryzach.gastracker.ui

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.Locale

class BackupTextTest {
    private val zone = ZoneId.of("UTC")
    private val now = ZonedDateTime.of(2026, 10, 10, 15, 30, 0, 0, zone)
    private fun at(y: Int, mo: Int, d: Int, h: Int, mi: Int) = ZonedDateTime.of(y, mo, d, h, mi, 0, 0, zone).toInstant().toEpochMilli()
    private fun text(millis: Long) = BackupText.whenText(millis, now, Locale.US)

    @Test
    fun `times read naturally`() {
        assertEquals("Just now", text(at(2026, 10, 10, 15, 29)))
        assertEquals("Just now", text(at(2026, 10, 10, 16, 30))) // a clock that is a little ahead
        assertEquals("Today at 9:05 AM", text(at(2026, 10, 10, 9, 5)))
        assertEquals("Yesterday at 11:45 PM", text(at(2026, 10, 9, 23, 45)))
        assertEquals("Mar 2 at 8:00 AM", text(at(2026, 3, 2, 8, 0)))
        assertEquals("Dec 31, 2025", text(at(2025, 12, 31, 8, 0)))
    }

    @Test
    fun `a backup file is titled by the time in its name`() {
        assertEquals("Oct 10, 2026 at 9:30 AM", BackupText.fileTitle("gas-tracker-backup-2026-10-10-0930.json", Locale.US))
        assertEquals("holiday.jpg", BackupText.fileTitle("holiday.jpg", Locale.US))
    }

    @Test
    fun `sizes are short`() {
        assertEquals(null, BackupText.size(null))
        assertEquals("900 B", BackupText.size(900))
        assertEquals("14 KB", BackupText.size(14_234))
        assertEquals("2.5 MB", BackupText.size(2_621_440))
    }

    @Test
    fun `a fingerprint is shown in four short lines`() {
        val sha = (1..32).joinToString(":") { "%02X".format(it) }
        val lines = BackupText.fingerprintLines(sha)
        assertEquals(4, lines.size)
        assertEquals("01:02:03:04:05:06:07:08", lines[0])
        assertEquals("19:1A:1B:1C:1D:1E:1F:20", lines[3])
    }
}
