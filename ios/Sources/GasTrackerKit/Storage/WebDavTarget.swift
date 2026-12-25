import Foundation

/// A WebDAV backup target (NAS, Nextcloud, etc.) using HTTPS-only Basic Auth and optional leaf SHA-256 pinning.
public final class WebDavTarget: BackupTarget, @unchecked Sendable {
    public let label: String
    private let baseUrl: URL
    private let authHeader: String
    private let pinnedSha256: String?
    private let session: URLSession

    private static let propfindBody = """
    <?xml version="1.0" encoding="utf-8"?><d:propfind xmlns:d="DAV:"><d:prop><d:getcontentlength/><d:getlastmodified/><d:resourcetype/></d:prop></d:propfind>
    """

    public init(
        folderUrl: String,
        username: String,
        password: String,
        pinnedSha256: String?,
        label: String
    ) throws {
        let normalized = folderUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let withSlash = normalized.hasSuffix("/") ? normalized : normalized + "/"
        guard let url = URL(string: withSlash),
              url.scheme?.lowercased() == "https",
              url.host != nil
        else {
            throw BackupError.message("The server address must start with https:// so your password is protected.")
        }
        self.baseUrl = url
        self.label = label
        self.pinnedSha256 = pinnedSha256
        let creds = Data("\(username):\(password)".utf8).base64EncodedString()
        self.authHeader = "Basic \(creds)"
        self.session = WebDavTls.makeSession(pinnedSha256: pinnedSha256)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    private func makeRequest(url: URL, method: String, contentType: String? = nil, body: Data? = nil, headers: [String: String] = [:]) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(authHeader, forHTTPHeaderField: "Authorization")
        if let ct = contentType {
            req.setValue(ct, forHTTPHeaderField: "Content-Type")
        }
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = body
        return req
    }

    private func execute(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw BackupError.message("Unexpected response from server.")
            }
            return (data, http)
        } catch let err as BackupError {
            throw err
        } catch let err as URLError {
            switch err.code {
            case .serverCertificateUntrusted,
                 .serverCertificateHasBadDate,
                 .serverCertificateHasUnknownRoot,
                 .serverCertificateNotYetValid,
                 .secureConnectionFailed,
                 .cancelled:
                // When our PinnedSessionDelegate cancels a TLS challenge, URLSession reports .cancelled or .serverCertificateUntrusted
                if err.code == .cancelled || err.code == .secureConnectionFailed ||
                   err.code == .serverCertificateUntrusted || err.code == .serverCertificateHasUnknownRoot ||
                   err.code == .serverCertificateHasBadDate || err.code == .serverCertificateNotYetValid {
                    throw BackupError.certificateNotTrusted("This server's security certificate isn't trusted by your device.")
                }
                throw BackupError.message("Network problem: \(err.localizedDescription)")
            case .cannotFindHost, .dnsLookupFailed:
                throw BackupError.message("Can't find that server. Check the address and that you're on the right network.")
            case .timedOut:
                throw BackupError.message("The server took too long to answer.")
            case .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet:
                throw BackupError.message("Couldn't connect to the server. Is it on, and is the port right?")
            default:
                throw BackupError.message("Network problem: \(err.localizedDescription)")
            }
        } catch {
            throw BackupError.message("Network problem: \(error.localizedDescription)")
        }
    }

    private func failure(code: Int) -> BackupError {
        switch code {
        case 401: return .message("The server didn't accept that username and password.")
        case 403: return .message("That user isn't allowed to use this folder.")
        case 404: return .message("The folder wasn't found on the server.")
        case 405, 501: return .message("This address doesn't look like a WebDAV folder.")
        case 507: return .message("The server is out of space.")
        default: return .message("The server answered \(code).")
        }
    }

    private func ensureFolder() async throws {
        let segments = baseUrl.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard var comps = URLComponents(url: baseUrl, resolvingAgainstBaseURL: false) else { return }
        for i in 1...max(1, segments.count) {
            if segments.isEmpty { break }
            comps.path = "/" + segments.prefix(i).joined(separator: "/") + "/"
            if let folderUrl = comps.url {
                let req = makeRequest(url: folderUrl, method: "MKCOL")
                _ = try await execute(req)
            }
        }
    }

    /// Checks the address, login, and certificate. Returns how many backups exist in the folder.
    public func test() async throws -> Int {
        let req = makeRequest(
            url: baseUrl,
            method: "PROPFIND",
            contentType: "application/xml",
            body: Data(Self.propfindBody.utf8),
            headers: ["Depth": "0"]
        )
        let (_, http) = try await execute(req)
        switch http.statusCode {
        case 200, 207:
            break
        case 404:
            try await ensureFolder()
        default:
            throw failure(code: http.statusCode)
        }
        return try await list().count
    }

    public func list() async throws -> [RemoteBackup] {
        let req = makeRequest(
            url: baseUrl,
            method: "PROPFIND",
            contentType: "application/xml",
            body: Data(Self.propfindBody.utf8),
            headers: ["Depth": "1"]
        )
        let (data, http) = try await execute(req)
        if http.statusCode == 404 {
            return []
        }
        guard http.statusCode == 207 || http.statusCode == 200 else {
            throw failure(code: http.statusCode)
        }
        let body = String(data: data, encoding: .utf8) ?? ""
        let entries = try WebDavXml.parse(body)
        return entries
            .filter { !$0.isFolder && BackupFormat.isBackupName($0.name) }
            .map { RemoteBackup(name: $0.name, sizeBytes: $0.size, modifiedMillis: $0.modifiedMillis) }
    }

    public func write(name: String, data: Data) async throws {
        let fileUrl = baseUrl.appendingPathComponent(name)
        let putReq = makeRequest(url: fileUrl, method: "PUT", contentType: "application/json", body: data)
        var (_, http) = try await execute(putReq)
        if http.statusCode == 409 || http.statusCode == 404 {
            try await ensureFolder()
            (_, http) = try await execute(putReq)
        }
        guard (200...299).contains(http.statusCode) else {
            throw failure(code: http.statusCode)
        }
    }

    public func read(name: String) async throws -> Data {
        let fileUrl = baseUrl.appendingPathComponent(name)
        let req = makeRequest(url: fileUrl, method: "GET")
        let (data, http) = try await execute(req)
        guard (200...299).contains(http.statusCode) else {
            throw failure(code: http.statusCode)
        }
        guard !data.isEmpty else {
            throw BackupError.message("The server sent an empty file.")
        }
        return data
    }

    public func delete(name: String) async throws {
        guard BackupFormat.isBackupName(name) else { return }
        let fileUrl = baseUrl.appendingPathComponent(name)
        let req = makeRequest(url: fileUrl, method: "DELETE")
        let (_, http) = try await execute(req)
        guard (200...299).contains(http.statusCode) || http.statusCode == 404 else {
            throw failure(code: http.statusCode)
        }
    }
}
