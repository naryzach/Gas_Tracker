import Foundation

/// Runs a backup across targets, skipping when unchanged on automatic runs and pruning old copies.
public struct BackupEngine: Sendable {
    public struct TargetResult: Equatable, Sendable {
        public let label: String
        public let error: String?

        public init(label: String, error: String?) {
            self.label = label
            self.error = error
        }
    }

    public struct Outcome: Equatable, Sendable {
        public let hash: String
        public let skippedUnchanged: Bool
        public let fileName: String?
        public let results: [TargetResult]

        public init(hash: String, skippedUnchanged: Bool, fileName: String?, results: [TargetResult]) {
            self.hash = hash
            self.skippedUnchanged = skippedUnchanged
            self.fileName = fileName
            self.results = results
        }

        public var attempted: Bool { !results.isEmpty }
        public var ok: Bool { !results.isEmpty && results.allSatisfy { $0.error == nil } }
        public var errorSummary: String? {
            let errs = results.compactMap { r -> String? in
                guard let e = r.error else { return nil }
                return "\(r.label): \(e)"
            }
            return errs.isEmpty ? nil : errs.joined(separator: "; ")
        }
    }

    private let nowProvider: @Sendable () -> Date

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.nowProvider = now
    }

    public func run(
        data: BackupData,
        targets: [any BackupTarget],
        keep: Int,
        force: Bool,
        lastHash: String?,
        hashes: [String: String] = [:]
    ) async -> Outcome {
        let hash = BackupFormat.contentHash(data)
        if targets.isEmpty {
            return Outcome(hash: hash, skippedUnchanged: false, fileName: nil, results: [])
        }
        if !force && hash == lastHash {
            return Outcome(hash: hash, skippedUnchanged: true, fileName: nil, results: [])
        }

        let name = BackupFormat.fileName(date: nowProvider())
        let bytes: Data
        do {
            let encoded = try BackupFormat.encode(data)
            bytes = Data(encoded.utf8)
        } catch {
            return Outcome(
                hash: hash,
                skippedUnchanged: false,
                fileName: nil,
                results: [TargetResult(label: "Backup", error: error.localizedDescription)]
            )
        }

        var results: [TargetResult] = []
        for target in targets {
            if !force, hashes[target.label] == hash {
                results.append(TargetResult(label: target.label, error: nil))
                continue
            }
            do {
                try await target.write(name: name, data: bytes)
                // Pruning old copies must never turn a good backup into a failed one.
                if let listed = try? await target.list() {
                    let oldNames = BackupFormat.namesToPrune(listed.map(\.name), keep: keep)
                    for old in oldNames {
                        try? await target.delete(name: old)
                    }
                }
                results.append(TargetResult(label: target.label, error: nil))
            } catch is CancellationError {
                results.append(TargetResult(label: target.label, error: "The backup was interrupted. Open the app to try again."))
            } catch {
                results.append(TargetResult(label: target.label, error: error.localizedDescription))
            }
        }

        return Outcome(hash: hash, skippedUnchanged: false, fileName: name, results: results)
    }
}
