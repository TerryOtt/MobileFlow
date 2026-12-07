import Foundation

enum FolderRole: String, Sendable, CaseIterable {
    case source
    case destination

    var title: String {
        switch self {
        case .source: "Source folder"
        case .destination: "Destination folder"
        }
    }
}

/// Holds a picked folder's security scope for exactly the span of `body`.
extension URL {
    func withSecurityScope<T>(_ body: () throws -> T) rethrows -> T {
        let started = startAccessingSecurityScopedResource()
        defer { if started { stopAccessingSecurityScopedResource() } }
        return try body()
    }
}

/// Bookmarks for the two picked folders, so a relaunch can reopen them. They
/// live in the app's own settings on the iPad, never on a drive.
enum FolderBookmarks {
    private static func key(_ role: FolderRole) -> String { "probe.bookmark.\(role.rawValue)" }

    /// Saves a bookmark. The caller holds the folder's security scope.
    static func save(_ url: URL, role: FolderRole, defaults: UserDefaults = .standard) throws {
        let data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: key(role))
    }

    enum Restored {
        case none
        case folder(URL)
        case failed(String)
    }

    static func restore(role: FolderRole, defaults: UserDefaults = .standard) -> Restored {
        guard let data = defaults.data(forKey: key(role)) else { return .none }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            if stale {
                try url.withSecurityScope { try save(url, role: role, defaults: defaults) }
            }
            return .folder(url)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    static func clear(role: FolderRole, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(role))
    }
}

/// The last runs, kept as JSON in the app's Application Support folder on
/// the iPad. Only the newest `limit` are kept; older ones are removed from
/// that folder (never from a drive).
struct RunStore: Sendable {
    static let limit = 20
    let folder: URL

    init(folder: URL? = nil) {
        self.folder = folder ?? URL.applicationSupportDirectory.appendingPathComponent("ProbeRuns", isDirectory: true)
    }

    func fileURL(runID: String) -> URL {
        folder.appendingPathComponent("\(runID).json", isDirectory: false)
    }

    func save(_ record: RunRecord) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try record.jsonData().write(to: fileURL(runID: record.runID), options: .atomic)
        try prune()
    }

    /// Newest first. Files that fail to decode are counted, not hidden.
    func load() -> (runs: [RunRecord], unreadable: Int) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var runs: [RunRecord] = []
        var unreadable = 0
        for name in names where name.hasSuffix(".json") {
            let url = folder.appendingPathComponent(name)
            if let data = try? Data(contentsOf: url), let run = try? RunRecord.decode(data) {
                runs.append(run)
            } else {
                unreadable += 1
            }
        }
        runs.sort { $0.startedAt > $1.startedAt }
        return (runs, unreadable)
    }

    private func prune() throws {
        let runs = load().runs
        guard runs.count > Self.limit else { return }
        for run in runs.dropFirst(Self.limit) {
            try FileManager.default.removeItem(at: fileURL(runID: run.runID))
        }
    }
}

/// Lists the source folder's files without writing to it.
enum SourceListing {
    static let limit = 5000

    struct Result: Sendable {
        var files: [SourceFile]
        var errors: [String]
        var truncated: Bool
    }

    /// Regular, non-hidden files below `folder`, sorted by path. Errors are
    /// returned, not skipped silently.
    static func list(folder: URL) -> Result {
        let base = folder.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let errors = ErrorBox()
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, error in
                errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
                return true
            }
        ) else {
            return Result(files: [], errors: ["The folder could not be listed."], truncated: false)
        }

        var files: [SourceFile] = []
        var truncated = false
        for case let url as URL in walker {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else {
                errors.append("\(url.lastPathComponent): Its size could not be read.")
                continue
            }
            guard values.isRegularFile == true else { continue }
            let parts = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
            guard parts.count > base.count, Array(parts.prefix(base.count)) == base else {
                errors.append("\(url.lastPathComponent): Listed outside the chosen folder, so it was left out.")
                continue
            }
            if files.count >= limit {
                truncated = true
                break
            }
            files.append(SourceFile(
                relativePath: parts.dropFirst(base.count).joined(separator: "/"),
                size: Int64(values.fileSize ?? 0)
            ))
        }
        files.sort { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        return Result(files: files, errors: errors.all, truncated: truncated)
    }

    private final class ErrorBox: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String] = []
        func append(_ s: String) { lock.withLock { items.append(s) } }
        var all: [String] { lock.withLock { items } }
    }
}
