package com.naryzach.gastracker.data.backup

import android.annotation.SuppressLint
import okhttp3.OkHttpClient
import java.net.InetSocketAddress
import java.security.KeyStore
import java.security.MessageDigest
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import java.util.concurrent.TimeUnit
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SNIHostName
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket
import javax.net.ssl.TrustManagerFactory
import javax.net.ssl.X509TrustManager

/**
 * TLS for talking to a home server. Servers at home usually have a self-signed certificate that no authority vouches
 * for, so the user can choose to trust one exact certificate (shown by its SHA-256 fingerprint). Everything else is
 * checked the normal way, and a pinned certificate is trusted only for the server it was pinned for.
 */
object WebDavTls {
    /** "AB:CD:..." in capitals, the form servers and browsers show. */
    fun fingerprint(cert: X509Certificate): String =
        MessageDigest.getInstance("SHA-256").digest(cert.encoded).joinToString(":") { "%02X".format(it) }

    /**
     * Does the TLS handshake with [host] and returns the certificate it presents, without sending any request
     * (so no username or password ever goes to a server that hasn't been trusted yet).
     */
    @SuppressLint("CustomX509TrustManager", "TrustAllX509TrustManager") // only to read the certificate; nothing is ever sent over this connection
    fun fetchCertificate(host: String, port: Int, timeoutMs: Int = 10_000): X509Certificate {
        val acceptAnything = object : X509TrustManager {
            override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) {}
            override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {}
            override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
        }
        val context = SSLContext.getInstance("TLS").apply { init(null, arrayOf(acceptAnything), null) }
        val socket = context.socketFactory.createSocket() as SSLSocket
        socket.use {
            it.soTimeout = timeoutMs
            it.connect(InetSocketAddress(host, port), timeoutMs)
            runCatching {
                // Name the server in the handshake so a host with several sites hands over the right certificate.
                it.sslParameters = it.sslParameters.apply { serverNames = listOf(SNIHostName(host)) }
            }
            it.startHandshake()
            return it.session.peerCertificates.first() as X509Certificate
        }
    }

    @SuppressLint("CustomX509TrustManager") // defers to the system's own checks; adds only the one certificate the user chose to trust
    private class PinnedTrustManager(private val system: X509TrustManager, private val pinned: String) : X509TrustManager {
        override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) = system.checkClientTrusted(chain, authType)

        override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {
            try {
                system.checkServerTrusted(chain, authType)
            } catch (e: CertificateException) {
                if (chain.isNotEmpty() && fingerprint(chain[0]) == pinned) return
                throw e
            }
        }

        override fun getAcceptedIssuers(): Array<X509Certificate> = system.acceptedIssuers
    }

    /** An HTTP client that trusts the system's authorities, plus [pinned] if given. */
    fun client(pinned: String?): OkHttpClient {
        val builder = OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .writeTimeout(60, TimeUnit.SECONDS)
            .callTimeout(3, TimeUnit.MINUTES)
        if (pinned != null) {
            val system = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm()).run {
                init(null as KeyStore?)
                trustManagers.filterIsInstance<X509TrustManager>().first()
            }
            val trust = PinnedTrustManager(system, pinned)
            val context = SSLContext.getInstance("TLS").apply { init(null, arrayOf(trust), null) }
            builder.sslSocketFactory(context.socketFactory, trust)
            val normal = HttpsURLConnection.getDefaultHostnameVerifier()
            // A self-signed certificate rarely carries the address it is reached by, so for the pinned one the pin itself is the identity.
            builder.hostnameVerifier { host, session ->
                normal.verify(host, session) ||
                    (session.peerCertificates.firstOrNull() as? X509Certificate)?.let { fingerprint(it) == pinned } == true
            }
        }
        return builder.build()
    }
}
