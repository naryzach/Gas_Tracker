import Foundation

public enum BackupInterval: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "OFF"
    case daily = "DAILY"
    case weekly = "WEEKLY"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .off: return "Off"
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        }
    }

    public var hours: Int64? {
        switch self {
        case .off: return nil
        case .daily: return 24
        case .weekly: return 168
        }
    }
}

/// A folder destination (local or iCloud Drive) stored with an optional security-scoped bookmark.
public struct FolderDestination: Codable, Equatable, Sendable {
    public var path: String
    public var label: String
    public var bookmarkData: Data?
    public var enabled: Bool

    public init(path: String, label: String, bookmarkData: Data? = nil, enabled: Bool = true) {
        self.path = path
        self.label = label
        self.bookmarkData = bookmarkData
        self.enabled = enabled
    }
}

/// A WebDAV server destination (NAS, Nextcloud, etc.). Password is stored separately in Keychain.
public struct WebDavDestination: Codable, Equatable, Sendable {
    public var url: String
    public var username: String
    public var pinnedSha256: String?
    public var enabled: Bool

    public init(url: String, username: String, pinnedSha256: String? = nil, enabled: Bool = true) {
        self.url = url
        self.username = username
        self.pinnedSha256 = pinnedSha256
        self.enabled = enabled
    }

    public var host: String {
        URL(string: url)?.host ?? url
    }

    public var displayName: String {
        guard let parsed = URL(string: url) else { return url }
        let trimmedPath = parsed.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let h = parsed.host ?? url
        return trimmedPath.isEmpty ? h : "\(h)/\(trimmedPath)"
    }
}

public struct BackupConfig: Codable, Equatable, Sendable {
    public var interval: BackupInterval
    public var keep: Int
    public var wifiOnly: Bool
    public var folder: FolderDestination?
    public var webdav: WebDavDestination?

    public init(
        interval: BackupInterval = .off,
        keep: Int = 10,
        wifiOnly: Bool = true,
        folder: FolderDestination? = nil,
        webdav: WebDavDestination? = nil
    ) {
        self.interval = interval
        self.keep = keep
        self.wifiOnly = wifiOnly
        self.folder = folder
        self.webdav = webdav
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            interval: c.value(.interval) ?? .off,
            keep: c.value(.keep) ?? 10,
            wifiOnly: c.value(.wifiOnly) ?? true,
            folder: c.value(.folder),
            webdav: c.value(.webdav)
        )
    }

    public var hasDestination: Bool {
        (folder?.enabled == true) || (webdav?.enabled == true)
    }
}

public struct BackupStatus: Codable, Equatable, Sendable {
    public var lastSuccessAt: Int64?
    public var lastCheckedAt: Int64?
    public var lastAttemptAt: Int64?
    public var lastError: String?
    public var lastHash: String?
    public var lastDestinations: String?
    /// What each destination has already, by its label, so that a server that is off doesn't fill the folder with copies.
    public var hashes: [String: String]?

    public init(
        lastSuccessAt: Int64? = nil,
        lastCheckedAt: Int64? = nil,
        lastAttemptAt: Int64? = nil,
        lastError: String? = nil,
        lastHash: String? = nil,
        lastDestinations: String? = nil,
        hashes: [String: String]? = nil
    ) {
        self.lastSuccessAt = lastSuccessAt
        self.lastCheckedAt = lastCheckedAt
        self.lastAttemptAt = lastAttemptAt
        self.lastError = lastError
        self.lastHash = lastHash
        self.lastDestinations = lastDestinations
        self.hashes = hashes
    }
}

public struct RemoteBackup: Equatable, Hashable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let sizeBytes: Int64?
    public let modifiedMillis: Int64?

    public init(name: String, sizeBytes: Int64? = nil, modifiedMillis: Int64? = nil) {
        self.name = name
        self.sizeBytes = sizeBytes
        self.modifiedMillis = modifiedMillis
    }
}

public enum BackupError: Error, LocalizedError, Equatable {
    case message(String)
    case certificateNotTrusted(String)

    public var errorDescription: String? {
        switch self {
        case .message(let m): return m
        case .certificateNotTrusted(let m): return m
        }
    }

    public var isCertificateNotTrusted: Bool {
        if case .certificateNotTrusted = self { return true }
        return false
    }
}

/// Server certificate info presented to the user before they choose to pin it.
public struct ServerCertificate: Equatable, Sendable {
    public let host: String
    public let sha256: String
    public let subject: String
    public let issuer: String
    public let selfSigned: Bool

    public init(host: String, sha256: String, subject: String, issuer: String, selfSigned: Bool) {
        self.host = host
        self.sha256 = sha256
        self.subject = subject
        self.issuer = issuer
        self.selfSigned = selfSigned
    }
}

/// A backup destination (local/iCloud folder or WebDAV server).
public protocol BackupTarget: Sendable {
    var label: String { get }
    func list() async throws -> [RemoteBackup]
    func write(name: String, data: Data) async throws
    func read(name: String) async throws -> Data
    func delete(name: String) async throws
}

public struct BackupCandidate: Identifiable, Sendable {
    public var id: String { "\(target.label)|\(file.name)" }
    public let target: any BackupTarget
    public let file: RemoteBackup

    public init(target: any BackupTarget, file: RemoteBackup) {
        self.target = target
        self.file = file
    }
}

public enum BackupHealth: Equatable, Sendable {
    case notSetUp
    case waiting
    case problem
    case overdue
    case ok

    private static let hourMs: Int64 = 3_600_000

    public static func of(config: BackupConfig, status: BackupStatus, nowMillis: Int64) -> BackupHealth {
        guard config.hasDestination else { return .notSetUp }
        if status.lastError != nil { return .problem }
        let last = [status.lastCheckedAt, status.lastSuccessAt].compactMap { $0 }.max()
        guard let lastTime = last else { return .waiting }
        if let hours = config.interval.hours {
            if nowMillis - lastTime > (hours * 2 + 24) * hourMs {
                return .overdue
            }
        }
        return .ok
    }
}

public enum BackupText {
    public static func whenText(millis: Int64, now: Date = Date(), locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let nowMillis = Int64(now.timeIntervalSince1970 * 1000)
        if millis >= nowMillis - 60_000 {
            return "Just now"
        }
        let then = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone

        // "14:30" or "2:30 PM", as it is set on the phone
        let timeStr = text(then, date: .none, time: .short, locale: locale, timeZone: timeZone)

        if cal.isDate(then, inSameDayAs: now) {
            return "Today at \(timeStr)"
        }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
           cal.isDate(then, inSameDayAs: yesterday) {
            return "Yesterday at \(timeStr)"
        }
        if cal.component(.year, from: then) == cal.component(.year, from: now) {
            let day = DateFormatter()
            day.locale = locale
            day.timeZone = timeZone
            day.setLocalizedDateFormatFromTemplate("MMMd")
            return "\(day.string(from: then)) at \(timeStr)"
        }
        return text(then, date: .medium, time: .none, locale: locale, timeZone: timeZone)
    }

    public static func fileTitle(_ name: String, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        guard let date = BackupFormat.timeOf(name, timeZone: timeZone) else { return name }
        return text(date, date: .medium, time: .none, locale: locale, timeZone: timeZone)
            + " at " + text(date, date: .none, time: .short, locale: locale, timeZone: timeZone)
    }

    private static func text(_ moment: Date, date: DateFormatter.Style, time: DateFormatter.Style, locale: Locale, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = date
        formatter.timeStyle = time
        return formatter.string(from: moment)
    }

    public static func size(_ bytes: Int64?) -> String? {
        guard let bytes = bytes else { return nil }
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return "\((bytes + 512) / 1024) KB" }
        return String(format: "%.1f MB", Double(bytes) / 1_048_576.0)
    }

    /// Splits a SHA-256 fingerprint into 4 lines of 8 hex pairs for easy comparison.
    public static func fingerprintLines(_ sha256: String) -> [String] {
        let pairs = sha256.split(separator: ":").map(String.init).filter { !$0.isEmpty }
        var lines: [String] = []
        var idx = 0
        while idx < pairs.count {
            let end = min(idx + 8, pairs.count)
            lines.append(pairs[idx..<end].joined(separator: ":"))
            idx = end
        }
        return lines
    }
}
