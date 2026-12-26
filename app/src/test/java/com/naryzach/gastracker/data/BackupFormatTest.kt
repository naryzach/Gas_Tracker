package com.naryzach.gastracker.data

import com.naryzach.gastracker.domain.AppPrefs
import com.naryzach.gastracker.domain.CurrencySetting
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.PaletteId
import com.naryzach.gastracker.domain.ThemeMode
import com.naryzach.gastracker.domain.UnitPreset
import com.naryzach.gastracker.domain.Vehicle
import com.naryzach.gastracker.domain.VehicleType
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.time.ZoneId
import java.time.ZonedDateTime

class BackupFormatTest {
    private val honda = Vehicle(1, "Honda", VehicleType.CAR, 0xFF3B82C4, make = "Honda", model = "Accord", year = 2018, tankGallons = 14.8, fuelType = "Gasoline", startOdometerMiles = 48000.0)
    private val bike = Vehicle(2, "Dad's \"Big, Red\" Bike", VehicleType.MOTORCYCLE, 0xFF33B24A)
    private val fill1 = FillUp(0, 1, "2026-08-04", 10.646, 5.29, 354.9, odometerMiles = 52310.0, fullTank = true, station = "Costco, #12", grade = "Regular", notes = "Cold\nmorning")
    private val fill2 = FillUp(0, 2, "2026-08-21", 3.417, 5.04, 190.1, fullTank = false, skippedPrevious = true)
    private val prefs = AppPrefs(ThemeMode.DARK, PaletteId.OCEAN, false, UnitPreset.METRIC.settings, CurrencySetting("EUR"), openDetailsByDefault = true, odometerByDefault = true)
    private val data = BackupData("2026-10-10T22:30:00Z", "2.0", listOf(honda, bike), listOf(fill1, fill2), prefs)

    @Test
    fun `a backup survives a round trip with every field intact`() {
        val back = BackupFormat.decode(BackupFormat.encode(data))
        assertEquals(data.vehicles, back.vehicles)
        assertEquals(data.fillUps, back.fillUps)
        assertEquals(prefs.copy(lastVehicleId = 0), back.prefs)
        assertEquals("2026-10-10T22:30:00Z", back.createdAt)
    }

    @Test
    fun `a backup without settings restores without them`() {
        assertNull(BackupFormat.decode(BackupFormat.encode(data.copy(prefs = null))).prefs)
    }

    @Test
    fun `the content hash ignores the timestamp but notices real changes`() {
        val later = data.copy(createdAt = "2027-01-01T00:00:00Z", appVersion = "9.9")
        assertEquals(BackupFormat.contentHash(data), BackupFormat.contentHash(later))
        assertNotEquals(BackupFormat.contentHash(data), BackupFormat.contentHash(data.copy(fillUps = listOf(fill1))))
        assertNotEquals(BackupFormat.contentHash(data), BackupFormat.contentHash(data.copy(fillUps = listOf(fill1.copy(notes = "changed"), fill2))))
    }

    @Test
    fun `file names sort by time and are recognized`() {
        val t = ZonedDateTime.of(2026, 10, 10, 15, 30, 0, 0, ZoneId.of("America/Los_Angeles"))
        val name = BackupFormat.fileName(t)
        assertEquals("gas-tracker-backup-2026-10-10-1530.json", name)
        assertTrue(BackupFormat.isBackupName(name))
        assertTrue(BackupFormat.isBackupName("gas-tracker-backup-2026-10-10-1530 (1).json"))
        assertFalse(BackupFormat.isBackupName("holiday-photos.json"))
        assertFalse(BackupFormat.isBackupName("gas-tracker-backup-notes.txt"))
        assertFalse(BackupFormat.isBackupName(BackupFormat.unfinishedName(name)))
        assertTrue(BackupFormat.isUnfinishedName(BackupFormat.unfinishedName(name)))
        assertFalse(BackupFormat.unfinishedName(name).endsWith("part")) // Nextcloud refuses .part and .filepart
        assertFalse(BackupFormat.isUnfinishedName(name) || BackupFormat.isUnfinishedName(".holiday-photos.json.tmp"))
        assertEquals(15, BackupFormat.timeOf(name)!!.hour)
    }

    @Test
    fun `pruning keeps the newest and never touches other files`() {
        val names = listOf(
            "gas-tracker-backup-2026-10-01-0900.json", "gas-tracker-backup-2026-10-03-0900.json", "gas-tracker-backup-2026-10-02-0900.json",
            "gas-tracker-backup-2026-10-04-0900.json", "my-taxes.json", "readme.txt",
        )
        assertEquals(
            listOf("gas-tracker-backup-2026-10-02-0900.json", "gas-tracker-backup-2026-10-01-0900.json"),
            BackupFormat.namesToPrune(names, keep = 2),
        )
        assertTrue(BackupFormat.namesToPrune(names, keep = 10).isEmpty())
        assertEquals(3, BackupFormat.namesToPrune(names, keep = 0).size) // always keeps at least one
    }

    private fun assertRefused(text: String, mustMention: String) {
        try {
            BackupFormat.decode(text)
            fail("should have been refused")
        } catch (e: BackupFormat.FormatException) {
            assertTrue("'${e.message}' should mention '$mustMention'", e.message!!.contains(mustMention, ignoreCase = true))
        }
    }

    @Test
    fun `files that are not backups are refused with a clear message`() {
        assertRefused("not json at all", "isn't a Gas Tracker backup")
        assertRefused("""{"hello": "world"}""", "isn't a Gas Tracker backup")
        assertRefused("""{"format":"gas-tracker-backup","version":99,"vehicles":[],"fillUps":[]}""", "newer version")
        assertRefused("""{"format":"gas-tracker-backup","version":0}""", "damaged")
    }

    @Test
    fun `a backup with bad data is refused whole instead of being half restored`() {
        val vehicle = """{"id":1,"name":"Honda","type":"car","color":4282877636}"""
        fun withFill(fill: String) = """{"format":"gas-tracker-backup","version":1,"vehicles":[$vehicle],"fillUps":[$fill]}"""
        assertRefused(withFill("""{"vehicleId":7,"date":"2026-01-01","gallons":1,"pricePerGallon":1,"tripMiles":1}"""), "isn't in the backup")
        assertRefused(withFill("""{"vehicleId":1,"date":"2026-02-30","gallons":1,"pricePerGallon":1,"tripMiles":1}"""), "invalid date")
        assertRefused(withFill("""{"vehicleId":1,"date":"2026-01-01","gallons":0,"pricePerGallon":1,"tripMiles":1}"""), "invalid amount")
        assertRefused(withFill("""{"vehicleId":1,"date":"2026-01-01","gallons":1}"""), "damaged")
    }

    @Test
    fun `unknown settings values fall back to defaults and old files without settings still load`() {
        val text = """{"format":"gas-tracker-backup","version":1,"vehicles":[],"fillUps":[],"settings":{"themeMode":"PURPLE","palette":"NOPE","distance":"MILES"}}"""
        val prefs = BackupFormat.decode(text).prefs!!
        assertEquals(ThemeMode.SYSTEM, prefs.themeMode)
        assertEquals(PaletteId.SPORT, prefs.palette)
    }
}
