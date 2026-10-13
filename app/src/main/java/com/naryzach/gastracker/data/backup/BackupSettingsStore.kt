package com.naryzach.gastracker.data.backup

import android.content.Context
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import com.naryzach.gastracker.data.settingsDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/** Where backups go, how often, and how the last one went. Saved on the phone; the server password is kept in [SecretStore]. */
class BackupSettingsStore(private val context: Context) {
    private object K {
        val interval = stringPreferencesKey("backup_interval")
        val keep = intPreferencesKey("backup_keep")
        val wifiOnly = booleanPreferencesKey("backup_wifi_only")
        val folderUri = stringPreferencesKey("backup_folder_uri")
        val folderLabel = stringPreferencesKey("backup_folder_label")
        val folderEnabled = booleanPreferencesKey("backup_folder_enabled")
        val webdavUrl = stringPreferencesKey("backup_webdav_url")
        val webdavUser = stringPreferencesKey("backup_webdav_user")
        val webdavPin = stringPreferencesKey("backup_webdav_pin")
        val webdavEnabled = booleanPreferencesKey("backup_webdav_enabled")
        val lastSuccess = longPreferencesKey("backup_last_success")
        val lastChecked = longPreferencesKey("backup_last_checked")
        val lastAttempt = longPreferencesKey("backup_last_attempt")
        val lastError = stringPreferencesKey("backup_last_error")
        val lastHash = stringPreferencesKey("backup_last_hash")
        val lastDestinations = stringPreferencesKey("backup_last_destinations")
    }

    val config: Flow<BackupConfig> = context.settingsDataStore.data.map { p ->
        BackupConfig(
            interval = BackupInterval.entries.firstOrNull { it.name == p[K.interval] } ?: BackupInterval.OFF,
            keep = p[K.keep] ?: 10,
            wifiOnly = p[K.wifiOnly] ?: true,
            folder = p[K.folderUri]?.let { FolderDestination(it, p[K.folderLabel] ?: "Backup folder", p[K.folderEnabled] ?: true) },
            webdav = p[K.webdavUrl]?.let { WebDavDestination(it, p[K.webdavUser].orEmpty(), p[K.webdavPin], p[K.webdavEnabled] ?: true) },
        )
    }

    val status: Flow<BackupStatus> = context.settingsDataStore.data.map { p ->
        BackupStatus(p[K.lastSuccess], p[K.lastChecked], p[K.lastAttempt], p[K.lastError], p[K.lastHash], p[K.lastDestinations])
    }

    suspend fun setInterval(value: BackupInterval) { context.settingsDataStore.edit { it[K.interval] = value.name } }
    suspend fun setKeep(value: Int) { context.settingsDataStore.edit { it[K.keep] = value } }
    suspend fun setWifiOnly(value: Boolean) { context.settingsDataStore.edit { it[K.wifiOnly] = value } }

    suspend fun setFolder(folder: FolderDestination?) {
        context.settingsDataStore.edit {
            if (folder == null) {
                it.remove(K.folderUri); it.remove(K.folderLabel); it.remove(K.folderEnabled)
            } else {
                it[K.folderUri] = folder.uri; it[K.folderLabel] = folder.label; it[K.folderEnabled] = folder.enabled
            }
        }
    }

    suspend fun setWebDav(server: WebDavDestination?) {
        context.settingsDataStore.edit {
            if (server == null) {
                it.remove(K.webdavUrl); it.remove(K.webdavUser); it.remove(K.webdavPin); it.remove(K.webdavEnabled)
            } else {
                it[K.webdavUrl] = server.url; it[K.webdavUser] = server.username; it[K.webdavEnabled] = server.enabled
                if (server.pinnedSha256 != null) it[K.webdavPin] = server.pinnedSha256 else it.remove(K.webdavPin)
            }
        }
    }

    /** Notes how a run went. After a partial failure the hash is left alone so the next run tries everything again. */
    suspend fun record(outcome: BackupEngine.Outcome, now: Long) {
        context.settingsDataStore.edit { p ->
            p[K.lastAttempt] = now
            when {
                outcome.skippedUnchanged -> { p[K.lastChecked] = now; p.remove(K.lastError) }
                !outcome.attempted -> p[K.lastError] = "Choose where to back up first."
                outcome.ok -> {
                    p[K.lastSuccess] = now; p[K.lastChecked] = now; p[K.lastHash] = outcome.hash; p.remove(K.lastError)
                    p[K.lastDestinations] = outcome.results.joinToString(", ") { it.label }
                }
                else -> {
                    p[K.lastError] = outcome.errorSummary ?: "The backup didn't complete."
                    if (outcome.results.any { it.error == null }) p[K.lastSuccess] = now
                }
            }
        }
    }
}
