package com.naryzach.gastracker.data.backup

import com.naryzach.gastracker.data.BackupData
import com.naryzach.gastracker.data.BackupFormat
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Vehicle
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneId
import java.time.ZonedDateTime

/** A destination held in memory, which can be made to fail. */
private class MemoryTarget(
    override val label: String,
    val failWrites: Boolean = false,
    val failList: Boolean = false,
    val failDelete: Boolean = false,
) : BackupTarget {
    val files = LinkedHashMap<String, ByteArray>()
    override suspend fun list() = if (failList) throw BackupException("listing broke") else files.keys.map { RemoteBackup(it) }
    override suspend fun write(name: String, bytes: ByteArray) {
        if (failWrites) throw BackupException("disk is full")
        files[name] = bytes
    }
    override suspend fun read(name: String) = files[name] ?: throw BackupException("missing")
    override suspend fun delete(name: String) {
        if (failDelete) throw BackupException("delete not allowed")
        files.remove(name)
    }
}

class BackupEngineTest {
    private val vehicle = Vehicle(1, "Honda")
    private val data = BackupData("t", "2.0", listOf(vehicle), listOf(FillUp(0, 1, "2026-08-04", 10.0, 5.0, 300.0)))
    private var minute = 0
    private fun engine() = BackupEngine { ZonedDateTime.of(2026, 10, 10, 9, minute++, 0, 0, ZoneId.of("UTC")) }
    private fun run(e: BackupEngine, targets: List<BackupTarget>, keep: Int = 10, force: Boolean = false, last: String? = null, d: BackupData = data) =
        runBlocking { e.run(d, targets, keep, force, last) }

    @Test
    fun `a backup is written to every destination and can be read back`() {
        val a = MemoryTarget("A"); val b = MemoryTarget("B")
        val outcome = run(engine(), listOf(a, b))
        assertTrue(outcome.ok)
        assertEquals(1, a.files.size)
        assertEquals(a.files.keys, b.files.keys)
        val restored = BackupFormat.decode(String(a.files.values.first(), Charsets.UTF_8))
        assertEquals(data.fillUps, restored.fillUps)
        assertEquals(data.vehicles, restored.vehicles)
    }

    @Test
    fun `an automatic run skips the upload when nothing changed, a manual one does not`() {
        val t = MemoryTarget("A")
        val first = run(engine(), listOf(t))
        val auto = run(engine(), listOf(t), last = first.hash)
        assertTrue(auto.skippedUnchanged)
        assertNull(auto.fileName)
        assertEquals(1, t.files.size)
        val manual = run(engine(), listOf(t), force = true, last = first.hash)
        assertFalse(manual.skippedUnchanged)
        assertEquals(2, t.files.size)
    }

    @Test
    fun `changed data is uploaded even when automatic`() {
        val t = MemoryTarget("A")
        val first = run(engine(), listOf(t))
        val changed = data.copy(fillUps = data.fillUps + FillUp(0, 1, "2026-09-01", 9.0, 5.0, 280.0))
        val next = run(engine(), listOf(t), last = first.hash, d = changed)
        assertFalse(next.skippedUnchanged)
        assertEquals(2, t.files.size)
    }

    @Test
    fun `only the newest backups are kept and other files are never touched`() {
        val t = MemoryTarget("A")
        t.files["my-taxes.json"] = ByteArray(1)
        t.files["holiday.jpg"] = ByteArray(1)
        val e = engine()
        repeat(6) { run(e, listOf(t), keep = 3, force = true) }
        val backups = t.files.keys.filter(BackupFormat::isBackupName)
        assertEquals(3, backups.size)
        assertEquals(listOf("gas-tracker-backup-2026-10-10-0903.json", "gas-tracker-backup-2026-10-10-0904.json", "gas-tracker-backup-2026-10-10-0905.json"), backups.sorted())
        assertTrue("my-taxes.json" in t.files && "holiday.jpg" in t.files)
    }

    @Test
    fun `one destination failing does not stop the other, and the failure is reported`() {
        val bad = MemoryTarget("NAS", failWrites = true); val good = MemoryTarget("Drive")
        val outcome = run(engine(), listOf(bad, good))
        assertFalse(outcome.ok)
        assertEquals(1, good.files.size)
        assertEquals("disk is full", outcome.results.first { it.label == "NAS" }.error)
        assertTrue(outcome.errorSummary!!.contains("NAS: disk is full"))
        assertNull(outcome.results.first { it.label == "Drive" }.error)
    }

    @Test
    fun `failing to tidy old copies never fails a good backup`() {
        val t = MemoryTarget("A", failDelete = true)
        val e = engine()
        repeat(4) { run(e, listOf(t), keep = 2, force = true) }
        assertTrue(run(e, listOf(t), keep = 2, force = true).ok)
        val listBroken = MemoryTarget("B", failList = true)
        assertTrue(run(engine(), listOf(listBroken)).ok)
    }

    @Test
    fun `with nowhere to back up nothing is attempted`() {
        val outcome = run(engine(), emptyList())
        assertFalse(outcome.attempted)
        assertFalse(outcome.ok)
        assertNotNull(outcome.hash)
    }
}
