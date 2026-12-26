package com.naryzach.gastracker.data.backup

import com.naryzach.gastracker.data.BackupData
import com.naryzach.gastracker.data.BackupFormat
import kotlinx.coroutines.CancellationException
import java.time.ZonedDateTime

/**
 * Decides what a backup run does: skip it if nothing changed, otherwise write one new file to every
 * destination and trim old ones. Knows nothing about Android, so it is tested with in-memory destinations.
 */
class BackupEngine(private val now: () -> ZonedDateTime = { ZonedDateTime.now() }) {

    data class TargetResult(val label: String, val error: String?)

    data class Outcome(val hash: String, val skippedUnchanged: Boolean, val fileName: String?, val results: List<TargetResult>) {
        val attempted: Boolean get() = results.isNotEmpty()
        val ok: Boolean get() = results.isNotEmpty() && results.all { it.error == null }
        val errorSummary: String? get() = results.filter { it.error != null }.joinToString("; ") { "${it.label}: ${it.error}" }.ifEmpty { null }
    }

    /**
     * @param force upload even if the data matches the last backup (a manual "Back up now").
     * @param lastHash the content hash of the last successful upload.
     */
    suspend fun run(data: BackupData, targets: List<BackupTarget>, keep: Int, force: Boolean, lastHash: String?): Outcome {
        val hash = BackupFormat.contentHash(data)
        if (targets.isEmpty()) return Outcome(hash, false, null, emptyList())
        if (!force && hash == lastHash) return Outcome(hash, true, null, emptyList())

        val name = BackupFormat.fileName(now())
        val bytes = BackupFormat.encode(data).toByteArray(Charsets.UTF_8)
        val results = targets.map { target ->
            try {
                target.write(name, bytes)
                // Tidying up old copies must never turn a good backup into a failed one.
                try {
                    BackupFormat.namesToPrune(target.list().map { it.name }, keep).forEach { old ->
                        try { target.delete(old) } catch (e: CancellationException) { throw e } catch (e: Exception) { /* leave it */ }
                    }
                    target.removeUnfinished()
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) { /* leave it */ }
                TargetResult(target.label, null)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                TargetResult(target.label, e.message ?: e.javaClass.simpleName)
            }
        }
        return Outcome(hash, false, name, results)
    }
}
