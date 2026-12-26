package com.naryzach.gastracker.data.backup

import android.content.Context
import androidx.core.net.toUri
import com.naryzach.gastracker.data.AppSettings
import com.naryzach.gastracker.data.BackupData
import com.naryzach.gastracker.data.BackupFormat
import com.naryzach.gastracker.data.GasRepository
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import java.net.URI
import java.security.cert.X509Certificate
import java.time.Instant
import java.time.ZonedDateTime

/** A backup found at one of the destinations. */
data class BackupCandidate(val target: BackupTarget, val file: RemoteBackup)

/** The server's certificate as shown to the user before they decide to trust it. */
data class ServerCertificate(val host: String, val sha256: String, val subject: String, val issuer: String, val selfSigned: Boolean)

/**
 * Runs backups and restores. Used by the Backup screen and by the background worker, one at a time.
 */
class BackupManager(
    private val context: Context,
    private val repo: GasRepository,
    private val appSettings: AppSettings,
    val store: BackupSettingsStore,
    private val secrets: SecretStore,
) {
    private val engine = BackupEngine()
    private val lock = Mutex()

    private suspend fun snapshot(): BackupData {
        if (!repo.ready.value) repo.load()
        val version = runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull().orEmpty()
        return BackupData(Instant.now().toString(), version, repo.vehicles.value, repo.fillUps.value, appSettings.prefs.first())
    }

    fun targets(config: BackupConfig, onlyEnabled: Boolean = true): List<BackupTarget> = buildList {
        config.folder?.takeIf { it.enabled || !onlyEnabled }?.let { add(SafTarget(context, it.uri.toUri(), "folder “${it.label}”")) }
        config.webdav?.takeIf { it.enabled || !onlyEnabled }?.let { w ->
            add(WebDavTarget(w.url, w.username, secrets.get(SecretStore.WEBDAV_PASSWORD).orEmpty(), w.pinnedSha256, w.host))
        }
    }

    /** Backs up now. [auto] runs skip the upload when nothing has changed since the last one; a manual run always uploads. */
    suspend fun backupNow(auto: Boolean): BackupEngine.Outcome = lock.withLock {
        val config = store.config.first()
        val status = store.status.first()
        val outcome = try {
            engine.run(snapshot(), targets(config), config.keep, force = !auto, lastHash = status.lastHash)
        } catch (e: BackupException) { // e.g. a server address that is not https
            BackupEngine.Outcome("", false, null, listOf(BackupEngine.TargetResult("Backup", e.message)))
        }
        store.record(outcome, System.currentTimeMillis())
        outcome
    }

    // ---- asked for by hand ----

    /** What came of the last backup started by hand, for the screen that waits for it. */
    @Volatile internal var byHand: BackupEngine.Outcome? = null

    /** Backs up now, in a job that goes on when the app is left, and returns when that is done. */
    suspend fun backUpByHand(): BackupEngine.Outcome? {
        BackupScheduler.startByHand(context, store.config.first())
        return awaitByHand()
    }

    /** Waits until the backup started by hand is done. Null if there is none, or if Android has restarted the app in between. */
    suspend fun awaitByHand(): BackupEngine.Outcome? {
        BackupScheduler.runningByHand(context).first { !it }
        return byHand.also { byHand = null }
    }

    internal suspend fun giveUp(): BackupEngine.Outcome {
        val outcome = BackupEngine.Outcome("", false, null, listOf(BackupEngine.TargetResult("Backup", "it was interrupted several times. Try again on a good connection and keep the app open.")))
        store.record(outcome, System.currentTimeMillis())
        return outcome
    }

    suspend fun isRunningByHand(): Boolean = BackupScheduler.runningByHand(context).first()

    // ---- setting up a server ----

    /** Saves the server (and its password, encrypted). A null [password] keeps the one already saved. */
    suspend fun saveWebDav(url: String, username: String, password: String?, pinnedSha256: String?, enabled: Boolean) {
        if (password != null) secrets.put(SecretStore.WEBDAV_PASSWORD, password)
        store.setWebDav(WebDavDestination(url.trim(), username.trim(), pinnedSha256, enabled))
    }

    suspend fun removeWebDav() {
        secrets.put(SecretStore.WEBDAV_PASSWORD, null)
        store.setWebDav(null)
    }

    fun hasSavedPassword(): Boolean = secrets.get(SecretStore.WEBDAV_PASSWORD) != null

    /** Tries a server: address, login, certificate. Returns how many backups it already holds. */
    suspend fun testWebDav(url: String, username: String, password: String?, pinnedSha256: String?): Int {
        val pw = password ?: secrets.get(SecretStore.WEBDAV_PASSWORD).orEmpty()
        return WebDavTarget(url.trim(), username.trim(), pw, pinnedSha256, "server").test()
    }

    /** Fetches the certificate a server presents, without sending any login. */
    suspend fun inspectCertificate(url: String): ServerCertificate = withContext(Dispatchers.IO) {
        val uri = try { URI(url.trim()) } catch (e: Exception) { throw BackupException("That isn't a valid address.") }
        val host = uri.host ?: throw BackupException("That isn't a valid address.")
        val port = if (uri.port > 0) uri.port else 443
        val cert: X509Certificate = try {
            WebDavTls.fetchCertificate(host, port)
        } catch (e: Exception) {
            throw BackupException("Couldn't read the server's certificate: ${e.message ?: "connection failed"}", e)
        }
        ServerCertificate(host, WebDavTls.fingerprint(cert), cert.subjectX500Principal.name, cert.issuerX500Principal.name, cert.subjectX500Principal == cert.issuerX500Principal)
    }

    // ---- restoring ----

    /** Every backup at every configured destination, newest first. A destination that can't be read is reported, not hidden. */
    suspend fun listBackups(): Pair<List<BackupCandidate>, List<String>> {
        val config = store.config.first()
        val found = mutableListOf<BackupCandidate>()
        val problems = mutableListOf<String>()
        for (target in targets(config, onlyEnabled = false)) {
            try {
                target.list().forEach { found.add(BackupCandidate(target, it)) }
            } catch (e: BackupException) {
                problems.add("${target.label}: ${e.message}")
            }
        }
        return found.sortedByDescending { it.file.name } to problems
    }

    suspend fun read(candidate: BackupCandidate): BackupData =
        BackupFormat.decode(String(candidate.target.read(candidate.file.name), Charsets.UTF_8))

    private fun safetyDir() = File(context.filesDir, "before-restore").apply { mkdirs() }

    fun hasUndo(): Boolean = safetyDir().listFiles()?.any { it.isFile } == true

    /**
     * Replaces everything on this phone with [data]. A copy of what's there now is saved first (the last three are kept),
     * so a restore can be undone.
     */
    suspend fun restore(data: BackupData, restoreSettings: Boolean) = lock.withLock {
        withContext(Dispatchers.IO) {
            val dir = safetyDir()
            File(dir, "before-restore-" + System.currentTimeMillis() + ".json").writeText(BackupFormat.encode(snapshot()))
            dir.listFiles()?.sortedByDescending { it.name }?.drop(3)?.forEach { it.delete() }
        }
        repo.replaceAll(data.vehicles, data.fillUps)
        if (restoreSettings) data.prefs?.let { appSettings.applyBackup(it) }
    }

    /** Puts back what was on the phone just before the last restore. */
    suspend fun undoRestore(): Boolean = lock.withLock {
        val latest = withContext(Dispatchers.IO) { safetyDir().listFiles()?.filter { it.isFile }?.maxByOrNull { it.name } } ?: return false
        val data = BackupFormat.decode(withContext(Dispatchers.IO) { latest.readText() })
        repo.replaceAll(data.vehicles, data.fillUps)
        withContext(Dispatchers.IO) { latest.delete() }
        true
    }

    companion object {
        fun describeTime(name: String): String = BackupFormat.timeOf(name)?.toString()?.replace('T', ' ') ?: name

        @Suppress("unused")
        fun now(): ZonedDateTime = ZonedDateTime.now()
    }
}
