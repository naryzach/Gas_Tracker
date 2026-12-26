package com.naryzach.gastracker.data.backup

import com.naryzach.gastracker.data.BackupFormat
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.awaitCancellation
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Credentials
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.IOException
import java.net.ConnectException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import javax.net.ssl.SSLException

/**
 * A WebDAV folder, such as one on a NAS (Synology, QNAP, TrueNAS, OpenMediaVault...) or Nextcloud.
 * [folderUrl] is the full https address of the folder backups go in; it is created if it doesn't exist.
 */
class WebDavTarget(
    folderUrl: String,
    private val username: String,
    private val password: String,
    pinnedSha256: String?,
    override val label: String,
) : BackupTarget {
    private val base: HttpUrl = (folderUrl.trimEnd('/') + "/").toHttpUrlOrNull()
        ?.takeIf { it.isHttps }
        ?: throw BackupException("The server address must start with https:// so your password is protected.")
    private val client = WebDavTls.client(pinnedSha256)

    private val propfindBody = """<?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:getcontentlength/><d:getlastmodified/><d:resourcetype/></d:prop></d:propfind>"""

    private fun request(url: HttpUrl) = Request.Builder().url(url).header("Authorization", Credentials.basic(username, password, Charsets.UTF_8))

    /** Talks to the server, and hangs up at once when the job or the screen that asked for it has ended. */
    private suspend fun <T> call(request: Request, use: (Response) -> T): T = coroutineScope {
        val call = client.newCall(request)
        val hangUp = launch(start = CoroutineStart.UNDISPATCHED) { try { awaitCancellation() } finally { call.cancel() } }
        try {
            withContext(Dispatchers.IO) { translateErrors { call.execute().use(use) } }
        } catch (e: BackupException) {
            ensureActive() // what fails because of hanging up is not an error
            throw e
        } finally {
            hangUp.cancel()
        }
    }

    /** Turns network and certificate problems into messages a person can act on. */
    private fun <T> translateErrors(block: () -> T): T =
        try {
            block()
        } catch (e: UnknownHostException) {
            throw BackupException("Can't find that server. Check the address and that you're on the right network.", e)
        } catch (e: SocketTimeoutException) {
            throw BackupException("The server took too long to answer.", e)
        } catch (e: ConnectException) {
            throw BackupException("Couldn't connect to the server. Is it on, and is the port right?", e)
        } catch (e: SSLException) {
            throw CertificateNotTrustedException("This server's security certificate isn't trusted by your phone.", e)
        } catch (e: IOException) {
            throw BackupException("Network problem: ${e.message ?: "connection failed"}", e)
        }

    private fun failure(code: Int, message: String = ""): BackupException = when (code) {
        401 -> BackupException("The server didn't accept that username and password.")
        403 -> BackupException("That user isn't allowed to use this folder.")
        404 -> BackupException("The folder wasn't found on the server.")
        405, 501 -> BackupException("This address doesn't look like a WebDAV folder.")
        507 -> BackupException("The server is out of space.")
        else -> BackupException("The server answered $code $message".trim())
    }

    private fun failure(r: Response): BackupException = failure(r.code, r.message)

    /** Creates the folder and any missing parents (a folder that already exists is fine). */
    private suspend fun ensureFolder() {
        val segments = base.pathSegments.filter { it.isNotEmpty() }
        for (i in 1..segments.size) {
            val url = HttpUrl.Builder().scheme("https").host(base.host).port(base.port).apply {
                segments.take(i).forEach { addPathSegment(it) }
                addPathSegment("") // trailing slash: this is a folder
            }.build()
            call(request(url).method("MKCOL", null).build()) { /* 201 created, 405 already there: both fine */ }
        }
    }

    /** Checks the address, login and certificate. Returns how many backups are already there. */
    suspend fun test(): Int {
        val (code, message) = call(request(base).method("PROPFIND", propfindBody.toRequestBody("application/xml".toMediaType())).header("Depth", "0").build()) { it.code to it.message }
        when (code) {
            200, 207 -> Unit
            404 -> ensureFolder()
            else -> throw failure(code, message)
        }
        return list().size
    }

    private fun fileUrl(name: String): HttpUrl = base.newBuilder().addPathSegment(name).build()

    override suspend fun list(): List<RemoteBackup> =
        files().filter { BackupFormat.isBackupName(it.name) }.map { RemoteBackup(it.name, it.size, it.modifiedMillis) }

    private suspend fun files(): List<WebDavXml.Entry> {
        val request = request(base).method("PROPFIND", propfindBody.toRequestBody("application/xml".toMediaType())).header("Depth", "1").build()
        val body = call(request) { r ->
            when {
                r.code == 404 -> null
                r.code == 207 || r.code == 200 -> r.body?.string() ?: ""
                else -> throw failure(r)
            }
        } ?: return emptyList()
        return try {
            WebDavXml.parse(body).filter { !it.isFolder }
        } catch (e: Exception) {
            throw BackupException("The server's folder listing couldn't be read.", e)
        }
    }

    /** Sends the file under another name and gives it its own when all of it is there: servers keep what they have got of an upload that breaks off. */
    override suspend fun write(name: String, bytes: ByteArray) {
        suspend fun put(url: HttpUrl) = call(request(url).put(bytes.toRequestBody("application/json".toMediaType())).build()) { it.code }
        val unfinished = fileUrl(BackupFormat.unfinishedName(name))
        var code = put(unfinished)
        if (code == 409 || code == 404) { // a folder in the path is missing
            ensureFolder()
            code = put(unfinished)
        }
        if (code in 200..299) {
            val move = request(unfinished).method("MOVE", null).header("Destination", fileUrl(name).toString()).header("Overwrite", "T").build()
            if (call(move) { it.code } in listOf(200, 201, 204)) return
        } else if (code !in 400..499) {
            throw failure(code)
        }
        // some servers don't take a name like that, and some can't rename, for example behind a proxy that changes their address
        call(request(unfinished).delete().build()) { }
        code = put(fileUrl(name))
        if (code !in 200..299) throw failure(code)
    }

    override suspend fun removeUnfinished() {
        files().filter { BackupFormat.isUnfinishedName(it.name) }.forEach { call(request(fileUrl(it.name)).delete().build()) { } }
    }

    override suspend fun read(name: String): ByteArray {
        return call(request(fileUrl(name)).get().build()) { r ->
            if (!r.isSuccessful) throw failure(r)
            r.body?.bytes() ?: throw BackupException("The server sent an empty file.")
        }
    }

    override suspend fun delete(name: String) {
        if (!BackupFormat.isBackupName(name)) return
        call(request(fileUrl(name)).delete().build()) { r -> if (!r.isSuccessful && r.code != 404) throw failure(r) }
    }
}
