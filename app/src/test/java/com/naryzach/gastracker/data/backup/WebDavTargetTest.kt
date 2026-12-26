package com.naryzach.gastracker.data.backup

import com.naryzach.gastracker.data.BackupData
import com.naryzach.gastracker.data.BackupFormat
import com.naryzach.gastracker.domain.FillUp
import com.naryzach.gastracker.domain.Vehicle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.InputStream
import java.util.concurrent.ConcurrentSkipListMap
import java.util.concurrent.CopyOnWriteArrayList
import javax.net.ssl.SSLServerSocket
import javax.net.ssl.SSLSocket
import kotlin.concurrent.thread

/** What is on a server after each kind of upload. */
class WebDavTargetTest {
    @get:Rule val tmp = TemporaryFolder()

    private lateinit var server: TinyWebDav
    private lateinit var target: WebDavTarget
    private val name = "gas-tracker-backup-2026-10-10-0900.json"
    private val content = ByteArray(200_000) { (it % 90 + 32).toByte() }

    @Before fun start() {
        val certificate = SelfSigned.make(tmp.root)
        server = TinyWebDav(certificate.listen())
        target = WebDavTarget("https://127.0.0.1:${server.port}/dav/Gas", "me", "pw", certificate.fingerprint, "NAS")
    }

    @After fun stop() = server.close()

    @Test fun `a backup gets its name when all of it has arrived`() = runBlocking {
        target.write(name, content)
        assertEquals(listOf("PUT .$name.tmp", "MOVE .$name.tmp"), server.requests)
        assertEquals(setOf(name), server.files.keys)
        assertArrayEquals(content, target.read(name))
    }

    @Test fun `an upload that breaks off is never taken for a backup`() = runBlocking {
        server.breakOffAfter = 70_000
        try {
            target.write(name, content)
            fail("the connection was closed halfway")
        } catch (e: BackupException) {
            assertTrue(e.message!!.startsWith("Network problem"))
        }
        assertEquals(setOf(".$name.tmp"), server.files.keys)
        assertTrue(target.list().isEmpty())
    }

    @Test fun `an upload ends at once when its job is stopped`() = runBlocking {
        server.isStuck = true
        val job = launch(Dispatchers.Default) { target.write(name, content) }
        withTimeout(10_000) { while (server.files.isEmpty()) delay(10) } // the file is there, and the server says nothing
        withTimeout(5_000) { job.cancelAndJoin() }
        assertEquals(listOf("PUT .$name.tmp"), server.requests)
    }

    @Test fun `the next good backup clears away what a broken one left`() = runBlocking {
        server.files[".$name.tmp"] = ByteArray(10)
        server.files["notes.txt"] = ByteArray(10)
        val data = BackupData("t", "2.0", listOf(Vehicle(1, "Honda")), listOf(FillUp(0, 1, "2026-08-04", 10.0, 5.0, 300.0)))
        val outcome = BackupEngine().run(data, listOf(target), keep = 10, force = true, lastHash = null)
        assertTrue(outcome.ok)
        assertEquals(setOf(outcome.fileName, "notes.txt"), server.files.keys)
        assertEquals(data.fillUps, BackupFormat.decode(String(target.read(outcome.fileName!!), Charsets.UTF_8)).fillUps)
    }

    @Test fun `a server that can't rename gets the file under its own name`() = runBlocking {
        server.canRename = false
        target.write(name, content)
        assertEquals(listOf("PUT .$name.tmp", "MOVE .$name.tmp", "DELETE .$name.tmp", "PUT $name"), server.requests)
        assertEquals(setOf(name), server.files.keys)
    }

    @Test fun `a server that refuses the temporary name gets the file under its own name`() = runBlocking {
        server.refuses = { it.startsWith(".") }
        target.write(name, content)
        assertEquals(listOf("PUT .$name.tmp", "DELETE .$name.tmp", "PUT $name"), server.requests)
        assertEquals(setOf(name), server.files.keys)
    }

    @Test fun `a server that is full never sees the name of a backup`() = runBlocking {
        server.isFull = true
        try {
            target.write(name, content)
            fail("there was no room")
        } catch (e: BackupException) {
            assertEquals("The server is out of space.", e.message)
        }
        assertEquals(listOf("PUT .$name.tmp"), server.requests)
    }

    @Test fun `a missing folder is made first`() = runBlocking {
        server.hasFolder = false
        target.write(name, content)
        assertTrue(server.requests.any { it.startsWith("MKCOL") })
        assertEquals(setOf(name), server.files.keys)
        assertFalse(target.list().isEmpty())
    }
}

/** Just enough of a WebDAV server: one folder, one connection at a time. */
private class TinyWebDav(private val listener: SSLServerSocket) {
    val files = ConcurrentSkipListMap<String, ByteArray>()
    val requests = CopyOnWriteArrayList<String>()

    /** Closes the connection when this much of a file has arrived, and keeps that much, as real servers do. */
    @Volatile var breakOffAfter: Int? = null
    @Volatile var canRename = true
    @Volatile var hasFolder = true
    @Volatile var isFull = false

    /** Takes a file and never says that it has. */
    @Volatile var isStuck = false

    /** Nextcloud, for one, takes no files with names that end like this. */
    @Volatile var refuses: (String) -> Boolean = { it.endsWith(".part") }
    val port get() = listener.localPort

    init {
        thread(isDaemon = true) {
            while (!listener.isClosed) runCatching { (listener.accept() as SSLSocket).use(::answer) }
        }
    }

    fun close() { isStuck = false; runCatching { listener.close() } }

    private fun InputStream.line(): String = buildString {
        while (true) {
            val b = read()
            if (b < 0 || b == '\n'.code) break
            if (b != '\r'.code) append(b.toChar())
        }
    }

    private fun answer(client: SSLSocket) {
        client.soTimeout = 5_000
        val input = client.inputStream.buffered()
        val (method, path) = input.line().split(' ')
        val headers = generateSequence { input.line().ifEmpty { null } }.associate { it.substringBefore(':').lowercase() to it.substringAfter(':').trim() }
        val name = path.trimEnd('/').substringAfterLast('/')
        requests += "$method $name"
        breakOffAfter?.takeIf { method == "PUT" }?.let { files[name] = input.readNBytes(it); return }
        val body = input.readNBytes(headers["content-length"]?.toInt() ?: 0)
        var page = ""
        val status = when (method) {
            "PUT" -> when {
                !hasFolder -> "409 Conflict"
                refuses(name) -> "400 Bad Request"
                isFull -> "507 Insufficient Storage"
                else -> { files[name] = body; while (isStuck) Thread.sleep(20); "201 Created" }
            }
            "MKCOL" -> { hasFolder = true; "201 Created" }
            "MOVE" -> if (canRename) { files[headers.getValue("destination").substringAfterLast('/')] = files.remove(name)!!; "201 Created" } else "502 Bad Gateway"
            "DELETE" -> if (files.remove(name) != null) "204 No Content" else "404 Not Found"
            "PROPFIND" -> {
                page = files.keys.joinToString("", "<d:multistatus xmlns:d=\"DAV:\">", "</d:multistatus>") {
                    "<d:response><d:href>/dav/Gas/$it</d:href><d:propstat><d:prop><d:resourcetype/></d:prop></d:propstat></d:response>"
                }
                "207 Multi-Status"
            }
            else -> if (name in files) { page = String(files.getValue(name), Charsets.UTF_8); "200 OK" } else "404 Not Found"
        }
        client.outputStream.write("HTTP/1.1 $status\r\nContent-Length: ${page.toByteArray().size}\r\nConnection: close\r\n\r\n$page".toByteArray())
        client.outputStream.flush()
    }
}
