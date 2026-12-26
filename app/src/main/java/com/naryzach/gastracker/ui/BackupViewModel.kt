package com.naryzach.gastracker.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.documentfile.provider.DocumentFile
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.naryzach.gastracker.GasTrackerApp
import com.naryzach.gastracker.data.BackupData
import com.naryzach.gastracker.data.BackupFormat
import com.naryzach.gastracker.data.backup.BackupCandidate
import com.naryzach.gastracker.data.backup.BackupConfig
import com.naryzach.gastracker.data.backup.BackupException
import com.naryzach.gastracker.data.backup.BackupInterval
import com.naryzach.gastracker.data.backup.BackupStatus
import com.naryzach.gastracker.data.backup.CertificateNotTrustedException
import com.naryzach.gastracker.data.backup.FolderDestination
import com.naryzach.gastracker.data.backup.ServerCertificate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException

/** The restore dialog's steps. */
sealed interface RestoreUi {
    data object Loading : RestoreUi
    data class Choose(val candidates: List<BackupCandidate>, val problems: List<String>) : RestoreUi
    data class Confirm(val data: BackupData, val source: String, val restoreSettings: Boolean = true) : RestoreUi
    data class Working(val text: String) : RestoreUi
    data class Failed(val message: String) : RestoreUi
}

/** How the "Test connection" button is doing. */
sealed interface TestUi {
    data object Idle : TestUi
    data object Testing : TestUi
    data class Ok(val backupsFound: Int) : TestUi
    data class Failed(val message: String) : TestUi
    /** The server uses a certificate the phone doesn't know; the user decides whether to trust it. */
    data class AskTrust(val certificate: ServerCertificate, val changed: Boolean) : TestUi
}

data class WebDavForm(
    val url: String = "",
    val username: String = "",
    val password: String = "",
    val pinned: String? = null,
    val hasSavedPassword: Boolean = false,
    val enabled: Boolean = true,
    val exists: Boolean = false,
)

class BackupViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as GasTrackerApp
    private val manager = app.backupManager
    private val store = app.backupSettings

    val config: StateFlow<BackupConfig> = store.config.stateIn(viewModelScope, SharingStarted.Eagerly, BackupConfig())
    val status: StateFlow<BackupStatus> = store.status.stateIn(viewModelScope, SharingStarted.Eagerly, BackupStatus())

    var busy by mutableStateOf(false)
        private set
    var restore by mutableStateOf<RestoreUi?>(null)
        private set
    var canUndoRestore by mutableStateOf(manager.hasUndo())
        private set

    init {
        // one started before this screen was opened goes on without it
        viewModelScope.launch {
            if (manager.isRunningByHand()) {
                busy = true
                manager.awaitByHand()
                busy = false
            }
        }
    }

    // ---- backing up ----

    fun backupNow(say: (String) -> Unit) {
        if (busy) return
        busy = true
        viewModelScope.launch {
            val outcome = manager.backUpByHand()
            busy = false
            if (outcome == null) return@launch // the card at the top says how it went
            say(
                when {
                    !outcome.attempted -> "Choose where to back up first."
                    outcome.ok -> "Backed up to " + outcome.results.joinToString(" and ") { it.label }
                    else -> "Backup problem: " + outcome.errorSummary
                },
            )
        }
    }

    fun setInterval(value: BackupInterval) { viewModelScope.launch { store.setInterval(value) } }
    fun setKeep(value: Int) { viewModelScope.launch { store.setKeep(value) } }
    fun setWifiOnly(value: Boolean) { viewModelScope.launch { store.setWifiOnly(value) } }

    // ---- folder destination ----

    fun chooseFolder(uri: Uri, say: (String) -> Unit) {
        val context = getApplication<Application>()
        try {
            context.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        } catch (e: SecurityException) {
            say("That folder doesn't allow backups to be saved there.")
            return
        }
        val label = DocumentFile.fromTreeUri(context, uri)?.name ?: uri.lastPathSegment ?: "Backup folder"
        viewModelScope.launch { store.setFolder(FolderDestination(uri.toString(), label, enabled = true)) }
    }

    fun setFolderEnabled(on: Boolean) {
        val folder = config.value.folder ?: return
        viewModelScope.launch { store.setFolder(folder.copy(enabled = on)) }
    }

    fun removeFolder() { viewModelScope.launch { store.setFolder(null) } }

    fun setWebDavEnabled(on: Boolean) {
        val server = config.value.webdav ?: return
        viewModelScope.launch { store.setWebDav(server.copy(enabled = on)) }
    }

    // ---- NAS / WebDAV setup ----

    var form by mutableStateOf(WebDavForm())
        private set
    var test by mutableStateOf<TestUi>(TestUi.Idle)
        private set

    fun loadForm() {
        val saved = config.value.webdav
        form = if (saved == null) WebDavForm() else WebDavForm(saved.url, saved.username, "", saved.pinnedSha256, manager.hasSavedPassword(), saved.enabled, exists = true)
        test = TestUi.Idle
    }

    fun edit(transform: (WebDavForm) -> WebDavForm) {
        form = transform(form)
        test = TestUi.Idle
    }

    private fun addressProblem(): String? {
        val url = form.url.trim()
        return when {
            url.isEmpty() -> "Enter the server's folder address."
            !url.startsWith("https://", ignoreCase = true) -> "The address must start with https:// so your password is protected."
            form.username.isBlank() -> "Enter the username."
            else -> null
        }
    }

    fun testConnection() {
        addressProblem()?.let { test = TestUi.Failed(it); return }
        test = TestUi.Testing
        val f = form
        viewModelScope.launch {
            test = try {
                TestUi.Ok(manager.testWebDav(f.url, f.username, f.password.ifEmpty { null }, f.pinned))
            } catch (e: CertificateNotTrustedException) {
                try {
                    TestUi.AskTrust(manager.inspectCertificate(f.url), changed = f.pinned != null)
                } catch (e2: BackupException) {
                    TestUi.Failed(e2.message ?: "Couldn't check the certificate.")
                }
            } catch (e: BackupException) {
                TestUi.Failed(e.message ?: "Couldn't connect.")
            }
        }
    }

    /** The user looked at the fingerprint and chose to trust this exact certificate. */
    fun trustCertificate(cert: ServerCertificate) {
        form = form.copy(pinned = cert.sha256)
        testConnection()
    }

    fun dismissTrustPrompt() { test = TestUi.Idle }

    fun saveServer(onSaved: () -> Unit) {
        addressProblem()?.let { test = TestUi.Failed(it); return }
        val f = form
        viewModelScope.launch {
            manager.saveWebDav(f.url, f.username, f.password.ifEmpty { null }, f.pinned, enabled = true)
            onSaved()
        }
    }

    fun removeServer(onDone: () -> Unit) {
        viewModelScope.launch { manager.removeWebDav(); onDone() }
    }

    // ---- restoring ----

    fun startRestore() {
        restore = RestoreUi.Loading
        viewModelScope.launch {
            val (found, problems) = manager.listBackups()
            restore = RestoreUi.Choose(found, problems)
        }
    }

    fun pick(candidate: BackupCandidate) {
        restore = RestoreUi.Working("Reading the backup…")
        viewModelScope.launch {
            restore = try {
                RestoreUi.Confirm(manager.read(candidate), BackupText.fileTitle(candidate.file.name) + " · " + candidate.target.label)
            } catch (e: BackupFormat.FormatException) {
                RestoreUi.Failed(e.message ?: "That backup can't be read.")
            } catch (e: BackupException) {
                RestoreUi.Failed(e.message ?: "That backup can't be read.")
            }
        }
    }

    fun pickFile(uri: Uri) {
        restore = RestoreUi.Working("Reading the backup…")
        viewModelScope.launch {
            restore = try {
                val text = withContext(Dispatchers.IO) {
                    getApplication<Application>().contentResolver.openInputStream(uri)?.use { it.bufferedReader().readText() }
                } ?: throw IOException("Couldn't open that file.")
                RestoreUi.Confirm(BackupFormat.decode(text), "the file you chose")
            } catch (e: BackupFormat.FormatException) {
                RestoreUi.Failed(e.message ?: "That file can't be read.")
            } catch (e: IOException) {
                RestoreUi.Failed(e.message ?: "That file can't be read.")
            }
        }
    }

    fun setRestoreSettings(on: Boolean) {
        (restore as? RestoreUi.Confirm)?.let { restore = it.copy(restoreSettings = on) }
    }

    fun confirmRestore(say: (String) -> Unit) {
        val step = restore as? RestoreUi.Confirm ?: return
        restore = RestoreUi.Working("Restoring…")
        viewModelScope.launch {
            try {
                manager.restore(step.data, step.restoreSettings)
                canUndoRestore = manager.hasUndo()
                restore = null
                say("Restored ${step.data.fillUps.size} fill-ups and ${step.data.vehicles.size} vehicles")
            } catch (e: Exception) {
                restore = RestoreUi.Failed("The restore didn't complete, and nothing was changed: ${e.message ?: "unknown problem"}")
            }
        }
    }

    fun cancelRestore() { restore = null }

    fun undoRestore(say: (String) -> Unit) {
        viewModelScope.launch {
            val ok = try { manager.undoRestore() } catch (e: Exception) { false }
            canUndoRestore = manager.hasUndo()
            say(if (ok) "Put back what was here before the restore" else "Nothing to undo")
        }
    }
}
