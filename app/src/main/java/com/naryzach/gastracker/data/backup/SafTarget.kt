package com.naryzach.gastracker.data.backup

import android.content.Context
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import com.naryzach.gastracker.data.BackupFormat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.IOException

/**
 * A folder chosen with the phone's folder picker. Anything that appears there works: storage on the phone, and
 * cloud drives or file-manager apps (Google Drive, OneDrive, Dropbox, Nextcloud, a NAS mounted by a file manager...).
 */
class SafTarget(private val context: Context, private val treeUri: Uri, override val label: String) : BackupTarget {

    private fun folder(): DocumentFile =
        DocumentFile.fromTreeUri(context, treeUri)?.takeIf { it.exists() && it.isDirectory && it.canWrite() }
            ?: throw BackupException("The backup folder isn't available any more. Choose it again in Backup settings.")

    override suspend fun list(): List<RemoteBackup> = withContext(Dispatchers.IO) {
        try {
            folder().listFiles().mapNotNull { f ->
                val name = f.name ?: return@mapNotNull null
                if (f.isFile && BackupFormat.isBackupName(name)) RemoteBackup(name, f.length(), f.lastModified().takeIf { it > 0 }) else null
            }
        } catch (e: SecurityException) {
            throw BackupException("Permission to that folder was lost. Choose it again in Backup settings.", e)
        }
    }

    override suspend fun write(name: String, bytes: ByteArray) = withContext(Dispatchers.IO) {
        try {
            val dir = folder()
            dir.findFile(name)?.delete() // same minute twice: replace rather than end up with "(1)"
            val file = dir.createFile("application/json", name) ?: throw BackupException("Couldn't create a file in that folder.")
            context.contentResolver.openOutputStream(file.uri, "wt")?.use { it.write(bytes) }
                ?: throw BackupException("Couldn't write to that folder.")
        } catch (e: SecurityException) {
            throw BackupException("Permission to that folder was lost. Choose it again in Backup settings.", e)
        } catch (e: IOException) {
            throw BackupException("Couldn't write to that folder: ${e.message ?: "storage error"}", e)
        }
    }

    override suspend fun read(name: String): ByteArray = withContext(Dispatchers.IO) {
        try {
            val file = folder().findFile(name) ?: throw BackupException("That backup is no longer in the folder.")
            context.contentResolver.openInputStream(file.uri)?.use { it.readBytes() } ?: throw BackupException("Couldn't read that backup.")
        } catch (e: SecurityException) {
            throw BackupException("Permission to that folder was lost. Choose it again in Backup settings.", e)
        } catch (e: IOException) {
            throw BackupException("Couldn't read that backup: ${e.message ?: "storage error"}", e)
        }
    }

    override suspend fun delete(name: String) {
        withContext(Dispatchers.IO) { folder().findFile(name)?.takeIf { BackupFormat.isBackupName(name) }?.delete() }
    }
}
