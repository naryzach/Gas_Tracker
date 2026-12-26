import Foundation

/// Local or iCloud Drive folder backup target using security-scoped bookmarks when available.
public final class LocalFolderTarget: BackupTarget, @unchecked Sendable {
    public let label: String
    private let folderUrl: URL
    private let bookmarkData: Data?

    public init(destination: FolderDestination) {
        self.label = "folder “\(destination.label)”"
        self.folderUrl = URL(fileURLWithPath: destination.path, isDirectory: true)
        self.bookmarkData = destination.bookmarkData
    }

    public init(directoryUrl: URL, label: String) {
        self.label = label
        self.folderUrl = directoryUrl
        self.bookmarkData = nil
    }

    /// Opens the folder on a thread of its own: a file in iCloud Drive may have to be downloaded first.
    private func withFolder<T>(_ work: @escaping @Sendable (URL) throws -> T) async throws -> T {
        let folderUrl = folderUrl
        let bookmarkData = bookmarkData
        return try await withCheckedThrowingContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result<T, Error> {
                    var folder = folderUrl
                    if let bookmarkData {
                        var isStale = false
                        guard let url = try? URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
                            throw BackupError.message("The folder can't be opened any more. Choose it again in the backup settings.")
                        }
                        folder = url
                    }
                    let accessing = folder.startAccessingSecurityScopedResource()
                    defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
                    return try work(folder)
                }
                done.resume(with: result)
            }
        }
    }

    /// iCloud Drive shows a file that is not on the phone as `.name.icloud`.
    private static func realName(_ name: String) -> String {
        guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return name }
        return String(name.dropFirst().dropLast(".icloud".count))
    }

    public func list() async throws -> [RemoteBackup] {
        try await withFolder { folder in
            let files = FileManager.default
            guard files.fileExists(atPath: folder.path) else { return [] }
            let urls = try files.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
            )
            return urls.compactMap { url in
                let name = Self.realName(url.lastPathComponent)
                guard BackupFormat.isBackupName(name) else { return nil }
                let isHere = name == url.lastPathComponent
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
                if values?.isDirectory == true { return nil }
                return RemoteBackup(
                    name: name,
                    sizeBytes: isHere ? values?.fileSize.map(Int64.init) : nil,
                    modifiedMillis: values?.contentModificationDate.map { Int64($0.timeIntervalSince1970 * 1000) }
                )
            }
        }
    }

    public func write(name: String, data: Data) async throws {
        try await withFolder { folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(name)
            var problem: Error?
            var coordination: NSError?
            NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordination) { url in
                do { try data.write(to: url, options: .atomic) } catch { problem = error }
            }
            if let problem = problem ?? coordination { throw problem }
        }
    }

    public func read(name: String) async throws -> Data {
        try await withFolder { folder in
            let file = folder.appendingPathComponent(name)
            var result = Result<Data, Error>.failure(BackupError.message("The backup couldn't be opened."))
            var coordination: NSError?
            // This also waits until iCloud Drive has downloaded the file.
            NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &coordination) { url in
                result = Result { try Data(contentsOf: url) }
            }
            if let coordination { throw coordination }
            return try result.get()
        }
    }

    public func delete(name: String) async throws {
        guard BackupFormat.isBackupName(name) else { return }
        try await withFolder { folder in
            let file = folder.appendingPathComponent(name)
            var problem: Error?
            var coordination: NSError?
            NSFileCoordinator().coordinate(writingItemAt: file, options: .forDeleting, error: &coordination) { url in
                do {
                    try FileManager.default.removeItem(at: url)
                } catch let error as CocoaError where error.code == .fileNoSuchFile {
                    // It is gone already.
                } catch {
                    problem = error
                }
            }
            if let problem = problem ?? coordination { throw problem }
        }
    }
}
