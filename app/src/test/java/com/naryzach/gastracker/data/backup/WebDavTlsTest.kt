package com.naryzach.gastracker.data.backup

import okhttp3.OkHttpClient
import okhttp3.Request
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.net.InetAddress
import java.security.KeyStore
import java.security.cert.X509Certificate
import java.util.concurrent.atomic.AtomicInteger
import javax.net.ssl.KeyManagerFactory
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLException
import javax.net.ssl.SSLServerSocket
import javax.net.ssl.SSLSocket
import kotlin.concurrent.thread

/** A home server with a self-signed certificate: the one situation the certificate-pinning code exists for. */
class WebDavTlsTest {
    @get:Rule val tmp = TemporaryFolder()

    private lateinit var listener: SSLServerSocket
    private lateinit var fingerprint: String
    private val bytesFromClients = AtomicInteger()

    @Before fun startHttpsServer() {
        val store = File(tmp.root, "server.p12")
        val keytool = File(System.getProperty("java.home"), "bin/keytool" + if (System.getProperty("os.name").orEmpty().startsWith("Windows")) ".exe" else "")
        val made = ProcessBuilder(
            keytool.path, "-genkeypair", "-alias", "nas", "-keyalg", "RSA", "-keysize", "2048", "-validity", "2",
            "-storetype", "PKCS12", "-keystore", store.path, "-storepass", "changeit", "-dname", "CN=localhost",
            "-ext", "san=dns:localhost,ip:127.0.0.1",
        ).redirectErrorStream(true).start().also { it.inputStream.readBytes() }.waitFor()
        assertEquals("keytool failed", 0, made)

        val keys = KeyStore.getInstance("PKCS12").apply { store.inputStream().use { load(it, "changeit".toCharArray()) } }
        fingerprint = WebDavTls.fingerprint(keys.getCertificate("nas") as X509Certificate)
        val kmf = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm()).apply { init(keys, "changeit".toCharArray()) }
        val ssl = SSLContext.getInstance("TLS").apply { init(kmf.keyManagers, null, null) }
        listener = ssl.serverSocketFactory.createServerSocket(0, 10, InetAddress.getLoopbackAddress()) as SSLServerSocket

        thread(isDaemon = true) {
            while (!listener.isClosed) {
                try {
                    val client = listener.accept() as SSLSocket
                    try {
                        client.soTimeout = 2_000
                        client.startHandshake()
                        // Read the request head, count what arrived, answer with a tiny page.
                        val input = client.inputStream
                        var tail = 0
                        while (true) {
                            val b = input.read()
                            if (b < 0) break
                            bytesFromClients.incrementAndGet()
                            tail = if (b == '\r'.code || b == '\n'.code) tail + 1 else 0
                            if (tail >= 4) break
                        }
                        client.outputStream.write("HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nhi".toByteArray())
                        client.outputStream.flush()
                    } catch (_: Exception) {
                        // a client that walks away mid-handshake is exactly what some of these tests do
                    } finally {
                        runCatching { client.close() }
                    }
                } catch (_: Exception) {
                    // listener closed
                }
            }
        }
    }

    @After fun stop() { runCatching { listener.close() } }

    private val port get() = listener.localPort
    // 127.0.0.1, not "localhost": the test server listens on IPv4 only and OkHttp would try ::1 first
    private fun httpsUrl() = "https://127.0.0.1:$port/"

    @Test fun `the certificate shown to the user is the server's real certificate`() {
        assertEquals(fingerprint, WebDavTls.fingerprint(WebDavTls.fetchCertificate("localhost", port)))
    }

    @Test fun `looking at the certificate sends nothing to the server`() {
        WebDavTls.fetchCertificate("localhost", port)
        Thread.sleep(300)
        assertEquals("no request bytes may reach the server while only inspecting", 0, bytesFromClients.get())
    }

    @Test fun `an unreachable address is an error not a crash`() {
        listener.close()
        try {
            WebDavTls.fetchCertificate("localhost", port, timeoutMs = 2_000)
            fail("expected an exception")
        } catch (e: java.io.IOException) {
            assertFalse(e.message.isNullOrBlank())
        }
    }

    @Test fun `without a pin a self-signed server is refused`() {
        try {
            WebDavTls.client(null).newCall(Request.Builder().url(httpsUrl()).build()).execute().close()
            fail("a self-signed certificate must not be trusted by default")
        } catch (e: SSLException) {
            // refused, as it should be
        }
    }

    @Test fun `the approved certificate is accepted and any other is refused`() {
        val pinned: OkHttpClient = WebDavTls.client(fingerprint)
        pinned.newCall(Request.Builder().url(httpsUrl()).build()).execute().use { assertEquals("hi", it.body.string()) }

        val wrong = WebDavTls.client("00:" + fingerprint.substring(3))
        try {
            wrong.newCall(Request.Builder().url(httpsUrl()).build()).execute().close()
            fail("a different fingerprint must be refused")
        } catch (e: SSLException) {
            assertFalse(e.message.isNullOrBlank())
        }
    }
}
