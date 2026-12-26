package com.naryzach.gastracker.data.backup

import java.net.URI

enum class BackupInterval(val label: String, val hours: Long?) {
    OFF("Off", null),
    DAILY("Daily", 24),
    WEEKLY("Weekly", 168),
}

/** A folder the user picked with the phone's own folder picker: on the phone, or in Drive, OneDrive, Dropbox, Nextcloud... */
data class FolderDestination(val uri: String, val label: String, val enabled: Boolean = true)

/** A WebDAV server such as a NAS. The password is kept separately, encrypted. [pinnedSha256] is a certificate the user chose to trust. */
data class WebDavDestination(val url: String, val username: String, val pinnedSha256: String? = null, val enabled: Boolean = true) {
    val host: String get() = runCatching { URI(url).host }.getOrNull() ?: url

    /** What to call it on screen: the server and the folder on it, such as "nas.local/GasTracker/Backups". */
    val displayName: String
        get() {
            val path = runCatching { URI(url).path }.getOrNull().orEmpty().trim('/')
            return if (path.isEmpty()) host else "$host/$path"
        }
}

data class BackupConfig(
    val interval: BackupInterval = BackupInterval.OFF,
    /** How many backups to keep at each destination. */
    val keep: Int = 10,
    val wifiOnly: Boolean = true,
    val folder: FolderDestination? = null,
    val webdav: WebDavDestination? = null,
) {
    val hasDestination: Boolean get() = folder?.enabled == true || webdav?.enabled == true
}

data class BackupStatus(
    val lastSuccessAt: Long? = null,
    /** The last time a run finished fine, including runs that found nothing new to upload. */
    val lastCheckedAt: Long? = null,
    val lastAttemptAt: Long? = null,
    val lastError: String? = null,
    val lastHash: String? = null,
    val lastDestinations: String? = null,
)

data class RemoteBackup(val name: String, val sizeBytes: Long? = null, val modifiedMillis: Long? = null)

/** Somewhere backups can be put. Implementations throw [BackupException] with a message fit to show the user. */
interface BackupTarget {
    val label: String
    suspend fun list(): List<RemoteBackup>
    suspend fun write(name: String, bytes: ByteArray)
    suspend fun read(name: String): ByteArray
    suspend fun delete(name: String)

    /** Clears away what uploads that broke off have left behind. */
    suspend fun removeUnfinished() {}
}

open class BackupException(message: String, cause: Throwable? = null) : Exception(message, cause)

/** The server's certificate isn't from an authority this phone knows; the user may choose to trust this exact one. */
class CertificateNotTrustedException(message: String, cause: Throwable? = null) : BackupException(message, cause)
