import Foundation
import Security
import CryptoKit
import Network

/// TLS certificate inspection and SHA-256 leaf pinning for self-signed home WebDAV servers.
/// Port of Android `WebDavTls.kt` (commit `daf8adc`):
/// - Inspecting a server's certificate records the leaf certificate and ALWAYS rejects the TLS handshake
///   (never uses a trust-all manager and never transmits HTTP bytes or credentials).
/// - Normal connections trust system CAs, plus at most one exact user-approved SHA-256 leaf fingerprint.
public enum WebDavTls {
    /// Uppercase colon-separated SHA-256 hex string ("AB:CD:..."), matching servers and browsers.
    public static func fingerprint(derData: Data) -> String {
        let digest = SHA256.hash(data: derData)
        return digest.map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    public static func fingerprint(certificate: SecCertificate) -> String {
        let der = SecCertificateCopyData(certificate) as Data
        return fingerprint(derData: der)
    }

    /// Normalizes a SHA-256 fingerprint for comparison (uppercase colon-separated pairs).
    public static func normalizeFingerprint(_ raw: String) -> String {
        let hexOnly = raw.uppercased().filter { $0.isHexDigit }
        guard hexOnly.count == 64 else {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }
        var pairs: [String] = []
        pairs.reserveCapacity(32)
        var idx = hexOnly.startIndex
        while idx < hexOnly.endIndex {
            let next = hexOnly.index(idx, offsetBy: 2)
            pairs.append(String(hexOnly[idx..<next]))
            idx = next
        }
        return pairs.joined(separator: ":")
    }

    public static func matchesPin(derData: Data, pinnedSha256: String) -> Bool {
        let actual = fingerprint(derData: derData)
        let expected = normalizeFingerprint(pinnedSha256)
        guard !actual.isEmpty && actual.count == expected.count else { return false }
        // Constant-time byte comparison
        var diff: UInt8 = 0
        for (a, b) in zip(actual.utf8, expected.utf8) {
            diff |= (a ^ b)
        }
        return diff == 0
    }

    public static func matchesPin(certificate: SecCertificate, pinnedSha256: String) -> Bool {
        let der = SecCertificateCopyData(certificate) as Data
        return matchesPin(derData: der, pinnedSha256: pinnedSha256)
    }

    /// Evaluates a `SecTrust` using standard system trust first; if that fails, allows ONLY an exact
    /// leaf SHA-256 match against `pinnedSha256`. Never trusts unpinned self-signed certificates.
    public static func evaluateServerTrust(_ serverTrust: SecTrust, pinnedSha256: String?) -> Bool {
        var error: CFError?
        if SecTrustEvaluateWithError(serverTrust, &error) {
            return true
        }
        guard let pin = pinnedSha256, !pin.isEmpty else {
            return false
        }
        guard let leaf = leafCertificate(from: serverTrust) else {
            return false
        }
        return matchesPin(certificate: leaf, pinnedSha256: pin)
    }

    public static func leafCertificate(from trust: SecTrust) -> SecCertificate? {
        if let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate] {
            return chain.first
        }
        return nil
    }

    /// Extracts display details (`ServerCertificate`) from a `SecCertificate`.
    public static func certificateDetails(host: String, certificate: SecCertificate) -> ServerCertificate {
        let sha = fingerprint(certificate: certificate)
        let subjectSummary = (SecCertificateCopySubjectSummary(certificate) as String?) ?? host
        let subjectSeq = SecCertificateCopyNormalizedSubjectSequence(certificate) as Data?
        let issuerSeq = SecCertificateCopyNormalizedIssuerSequence(certificate) as Data?
        let selfSigned = (subjectSeq != nil && subjectSeq == issuerSeq)
        let issuerText = selfSigned ? subjectSummary : "Certificate Authority"
        return ServerCertificate(
            host: host,
            sha256: sha,
            subject: subjectSummary,
            issuer: issuerText,
            selfSigned: selfSigned
        )
    }

    /// Performs a TLS handshake with `(host, port)`, records the leaf certificate, and ALWAYS rejects
    /// the handshake inside the verify callback so no certificate is ever trusted and zero HTTP bytes
    /// (or credentials) are ever sent to the server.
    public static func fetchCertificate(host: String, port: Int, timeoutSeconds: Double = 10.0) async throws -> ServerCertificate {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)), port > 0 && port <= 65535 else {
            throw BackupError.message("Invalid port number.")
        }

        return try await withCheckedThrowingContinuation { continuation in
            let queue = DispatchQueue(label: "com.gastracker.webdav.tls.inspect")
            let tlsOptions = NWProtocolTLS.Options()

            // Set SNI so multi-hosted servers return the right certificate.
            host.withCString { cStr in
                sec_protocol_options_set_tls_server_name(tlsOptions.securityProtocolOptions, cStr)
            }

            final class InspectState: @unchecked Sendable {
                var captured: ServerCertificate?
                var finished = false
            }
            let state = InspectState()

            // Verify block: record leaf certificate and ALWAYS refuse trust (commit daf8adc).
            sec_protocol_options_set_verify_block(tlsOptions.securityProtocolOptions, { _, secTrust, verifyComplete in
                let trust = sec_trust_copy_ref(secTrust).takeRetainedValue()
                if let leaf = WebDavTls.leafCertificate(from: trust) {
                    state.captured = WebDavTls.certificateDetails(host: host, certificate: leaf)
                }
                // Always refuse: handshake aborts immediately, nothing is trusted, no bytes are sent.
                verifyComplete(false)
            }, queue)

            let params = NWParameters(tls: tlsOptions)
            let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)

            let finish: (Result<ServerCertificate, Error>) -> Void = { result in
                guard !state.finished else { return }
                state.finished = true
                connection.cancel()
                continuation.resume(with: result)
            }

            connection.stateUpdateHandler = { connState in
                switch connState {
                case .failed(let err):
                    if let cert = state.captured {
                        finish(.success(cert))
                    } else {
                        finish(.failure(BackupError.message("Couldn't read the server's certificate: \(err.localizedDescription)")))
                    }
                case .waiting(let err):
                    if let cert = state.captured {
                        finish(.success(cert))
                    } else {
                        // In waiting state for refused connections (e.g. closed port), fail quickly
                        if case .posix(let code) = err, code == .ECONNREFUSED || code == .EHOSTUNREACH || code == .ENETUNREACH {
                            finish(.failure(BackupError.message("Couldn't connect to the server: \(err.localizedDescription)")))
                        }
                    }
                case .ready:
                    // Should not happen because verifyComplete(false) always refuses,
                    // but close immediately without sending anything if it ever did.
                    if let cert = state.captured {
                        finish(.success(cert))
                    } else {
                        finish(.failure(BackupError.message("The server didn't present a certificate.")))
                    }
                case .cancelled:
                    if let cert = state.captured {
                        finish(.success(cert))
                    }
                default:
                    break
                }
            }

            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                if let cert = state.captured {
                    finish(.success(cert))
                } else {
                    finish(.failure(BackupError.message("Timed out waiting for the server's certificate.")))
                }
            }

            connection.start(queue: queue)
        }
    }

    /// Creates a `URLSession` that trusts system CAs plus at most one exact pinned leaf certificate.
    static func makeSession(pinnedSha256: String?, origin: URL) -> (session: URLSession, trust: PinnedSessionDelegate) {
        let config = URLSessionConfiguration.ephemeral
        // Without an answer for a minute it gives up. An upload over a slow line may still take as long as it needs.
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 3600
        config.httpCookieStorage = nil
        let delegate = PinnedSessionDelegate(pinnedSha256: pinnedSha256, origin: origin)
        return (URLSession(configuration: config, delegate: delegate, delegateQueue: nil), delegate)
    }

    final class PinnedSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let pinnedSha256: String?
        private let origin: URL
        private let lock = NSLock()
        private var refused = false

        init(pinnedSha256: String?, origin: URL) {
            self.pinnedSha256 = pinnedSha256
            self.origin = origin
        }

        /// The certificate was the reason why a connection failed.
        var refusedCertificate: Bool {
            lock.lock()
            defer { lock.unlock() }
            return refused
        }

        func urlSession(
            _ session: URLSession,
            didReceive challenge: URLAuthenticationChallenge,
            completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
        ) {
            guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
                  let trust = challenge.protectionSpace.serverTrust
            else {
                completionHandler(.performDefaultHandling, nil)
                return
            }

            let isTrusted = WebDavTls.evaluateServerTrust(trust, pinnedSha256: pinnedSha256)
            lock.lock()
            refused = !isTrusted
            lock.unlock()
            if isTrusted {
                completionHandler(.useCredential, URLCredential(trust: trust))
            } else {
                completionHandler(.cancelAuthenticationChallenge, nil)
            }
        }

        /// The password only goes to the server that the user typed in, so a redirect to another one is not followed.
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping (URLRequest?) -> Void
        ) {
            let same = request.url?.host == origin.host && request.url?.port == origin.port
                && request.url?.scheme?.lowercased() == origin.scheme?.lowercased()
            completionHandler(same ? request : nil)
        }
    }
}
