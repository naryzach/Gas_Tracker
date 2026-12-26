package com.naryzach.gastracker.data.backup

import java.io.File
import java.net.InetAddress
import java.security.KeyStore
import java.security.cert.X509Certificate
import javax.net.ssl.KeyManagerFactory
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLServerSocket

/** A fresh self-signed certificate for a test server on this computer, made with the JDK's own keytool. */
class SelfSigned private constructor(private val keys: KeyStore) {
    val fingerprint: String get() = WebDavTls.fingerprint(keys.getCertificate("nas") as X509Certificate)

    fun listen(): SSLServerSocket {
        val kmf = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm()).apply { init(keys, PASSWORD.toCharArray()) }
        val ssl = SSLContext.getInstance("TLS").apply { init(kmf.keyManagers, null, null) }
        return ssl.serverSocketFactory.createServerSocket(0, 10, InetAddress.getLoopbackAddress()) as SSLServerSocket
    }

    companion object {
        private const val PASSWORD = "changeit"

        fun make(dir: File): SelfSigned {
            val store = File(dir, "server.p12")
            val keytool = File(System.getProperty("java.home"), "bin/keytool" + if (System.getProperty("os.name").orEmpty().startsWith("Windows")) ".exe" else "")
            val made = ProcessBuilder(
                keytool.path, "-genkeypair", "-alias", "nas", "-keyalg", "RSA", "-keysize", "2048", "-validity", "2",
                "-storetype", "PKCS12", "-keystore", store.path, "-storepass", PASSWORD, "-dname", "CN=localhost",
                "-ext", "san=dns:localhost,ip:127.0.0.1",
            ).redirectErrorStream(true).start().also { it.inputStream.readBytes() }.waitFor()
            check(made == 0) { "keytool failed" }
            return SelfSigned(KeyStore.getInstance("PKCS12").apply { store.inputStream().use { load(it, PASSWORD.toCharArray()) } })
        }
    }
}
