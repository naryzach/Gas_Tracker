import Foundation

/// A WebDAV backup target (NAS, Nextcloud, etc.) using HTTPS-only Basic Auth and optional leaf SHA-256 pinning.
public final class WebDavTarget: BackupTarget, @unchecked Sendable {
    public let label: String
    private let baseUrl: URL
    private let authHeader: String
    private let session: URLSession
    private let trust: WebDavTls.PinnedSessionDelegate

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
        let address = try Self.parse(folderUrl)
        self.baseUrl = address
        self.label = label
        let creds = Data("\(username):\(password)".utf8).base64EncodedString()
        self.authHeader = "Basic \(creds)"
        let connection = WebDavTls.makeSession(pinnedSha256: pinnedSha256, origin: address)
        self.session = connection.session
        self.trust = connection.trust
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    /// The folder's address, ending with a slash. `https://` is added when it was left out.
    public static func parse(_ raw: String) throws -> URL {
        let typed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { throw BackupError.message("Enter the address of the server.") }
        let full = typed.contains("://") ? typed : "https://\(typed)"
        let encoded = full.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed.union(CharacterSet(charactersIn: "%[]"))) ?? full
        guard var parts = URLComponents(string: full) ?? URLComponents(string: encoded), let host = parts.host, !host.isEmpty else {
            throw BackupError.message("That isn't a server address. It looks like https://nas.example.com:8443/backups.")
        }
        guard parts.scheme?.lowercased() == "https" else {
            throw BackupError.message("The server address must start with https:// so your password is protected.")
        }
        parts.scheme = "https"
        parts.user = nil
        parts.password = nil
        parts.query = nil
        parts.fragment = nil
        if !parts.path.hasSuffix("/") { parts.path += "/" }
        guard let url = parts.url else { throw BackupError.message("That isn't a server address.") }
        return url
    }

    // MARK: - Requests

    private func request(_ method: String, _ url: URL, contentType: String? = nil, headers: [String: String] = [:]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(authHeader, forHTTPHeaderField: "Authorization")
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    private func readable(_ error: Error) -> Error {
        if error is BackupError || error is CancellationError { return error }
        if trust.refusedCertificate {
            return BackupError.certificateNotTrusted("This server's security certificate isn't trusted by your device.")
        }
        guard let problem = error as? URLError else { return BackupError.message("Network problem: \(error.localizedDescription)") }
        let host = baseUrl.host ?? "the server"
        switch problem.code {
        case .cancelled:
            return CancellationError()
        case .notConnectedToInternet:
            return BackupError.message("The phone is offline.")
        case .cannotFindHost, .dnsLookupFailed:
            return BackupError.message("Can't find \(host). Check the address and that you're on the right network.")
        case .timedOut:
            return BackupError.message("\(host) took too long to answer.")
        case .cannotConnectToHost:
            return BackupError.message("Couldn't connect to \(host). Is it on, and is the port right?")
        case .networkConnectionLost:
            return BackupError.message("The connection to \(host) broke off.")
        default:
            return BackupError.message(problem.localizedDescription)
        }
    }

    /// Sends a request, and throws when the answer is none of the expected ones.
    @discardableResult
    private func send(_ request: URLRequest, body: Data? = nil, ok: Set<Int>) async throws -> (data: Data, status: Int) {
        do {
            let answer: (Data, URLResponse)
            if let body {
                answer = try await session.upload(for: request, from: body)
            } else {
                answer = try await session.data(for: request)
            }
            guard let status = (answer.1 as? HTTPURLResponse)?.statusCode else {
                throw BackupError.message("Unexpected response from server.")
            }
            guard ok.contains(status) else { throw Self.failure(status) }
            return (answer.0, status)
        } catch {
            throw readable(error)
        }
    }

    private static func failure(_ status: Int) -> BackupError {
        switch status {
        case 401: return .message("The server didn't accept that username and password.")
        case 403: return .message("That user isn't allowed to use this folder.")
        case 404, 409: return .message("The folder wasn't found on the server. Check the part after the server name.")
        case 405, 501: return .message("This address doesn't look like a WebDAV folder.")
        case 413: return .message("The backup is bigger than the server allows.")
        case 507: return .message("The server is out of space.")
        default: return .message("The server answered with error \(status).")
        }
    }

    private static let written: Set<Int> = [200, 201, 204]
    private static let deleted: Set<Int> = [200, 202, 204, 404]
    private static let refused = Set(400..<500)
    private static let anyAnswer = Set(200..<600)

    private func url(_ name: String) -> URL { baseUrl.appendingPathComponent(name, isDirectory: false) }

    private func ensureFolder() async throws {
        guard var parts = URLComponents(url: baseUrl, resolvingAgainstBaseURL: false) else { return }
        let names = parts.path.split(separator: "/")
        guard !names.isEmpty else { return }
        for depth in 1...names.count {
            parts.path = "/" + names.prefix(depth).joined(separator: "/") + "/"
            guard let folder = parts.url else { return }
            let isLast = depth == names.count
            // 405 means that it is there already. The folders above often belong to somebody else, so only the last one counts.
            let others: Set<Int> = isLast ? [] : [401, 403, 404, 409, 500, 501]
            try await send(request("MKCOL", folder), ok: Self.written.union([301, 302, 405]).union(others))
        }
    }

    private func entries(depth: String) async throws -> [WebDavXml.Entry]? {
        let ask = request("PROPFIND", baseUrl, contentType: "application/xml", headers: ["Depth": depth])
        let answer = try await send(ask, body: Data(Self.propfindBody.utf8), ok: [200, 207, 404])
        guard answer.status != 404 else { return nil }
        return try WebDavXml.parse(String(decoding: answer.data, as: UTF8.self))
    }

    // MARK: - BackupTarget

    /// Checks the address, login, certificate and that a file can be written. Returns how many backups exist in the folder.
    public func test() async throws -> Int {
        if try await entries(depth: "0") == nil { try await ensureFolder() }
        let probe = url(".gas-tracker-write-test")
        try await send(request("PUT", probe, contentType: "text/plain"), body: Data("ok".utf8), ok: Self.written)
        _ = try? await send(request("DELETE", probe), ok: Self.deleted)
        return try await list().count
    }

    public func list() async throws -> [RemoteBackup] {
        (try await entries(depth: "1") ?? [])
            .filter { !$0.isFolder && BackupFormat.isBackupName($0.name) }
            .map { RemoteBackup(name: $0.name, sizeBytes: $0.size, modifiedMillis: $0.modifiedMillis) }
    }

    /// Not `.part`: Nextcloud refuses names that end like that.
    private static func unfinished(_ name: String) -> String { ".\(name).tmp" }
    private static func isUnfinished(_ name: String) -> Bool { name.hasPrefix(".gas-tracker-backup-") && name.hasSuffix(".tmp") }

    public func write(name: String, data: Data) async throws {
        if try await entries(depth: "0") == nil { try await ensureFolder() }
        let part = url(Self.unfinished(name))
        let target = url(name)
        // The backup gets its real name only when all of it has arrived. An upload that breaks off ends here.
        let sent = try await send(
            request("PUT", part, contentType: "application/json"), body: data, ok: Self.written.union(Self.refused)
        ).status
        var isDone = false
        if Self.written.contains(sent) {
            let move = request("MOVE", part, headers: ["Destination": target.absoluteString, "Overwrite": "T"])
            isDone = Self.written.contains(try await send(move, ok: Self.anyAnswer).status)
        }
        if !isDone {
            // Some servers don't take such a name, and some can't rename, for example behind a proxy that changes their address.
            _ = try? await send(request("DELETE", part), ok: Self.deleted)
            try await send(request("PUT", target, contentType: "application/json"), body: data, ok: Self.written)
        }
        // What broke off earlier is of no use to anyone.
        for old in (try? await entries(depth: "1")) ?? [] where !old.isFolder && Self.isUnfinished(old.name) {
            _ = try? await send(request("DELETE", url(old.name)), ok: Self.deleted)
        }
    }

    public func read(name: String) async throws -> Data {
        guard BackupFormat.isBackupName(name) else { throw BackupError.message("That is not a backup.") }
        let data = try await send(request("GET", url(name)), ok: [200]).data
        guard !data.isEmpty else { throw BackupError.message("The server sent an empty file.") }
        return data
    }

    public func delete(name: String) async throws {
        guard BackupFormat.isBackupName(name) else { return }
        try await send(request("DELETE", url(name)), ok: Self.deleted)
    }
}
