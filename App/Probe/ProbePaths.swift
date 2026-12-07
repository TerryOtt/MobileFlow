import Foundation

/// Names and path rules for everything the probe writes on a destination.
///
/// The probe writes only inside `MobileFlow-probe/<run-id>/` under the chosen
/// destination folder. Every path it opens for writing comes from
/// `ProbePaths.fileURL(in:fileName:)`, which refuses a name that could leave
/// that folder.
enum ProbePaths {
    static let probeFolderName = "MobileFlow-probe"
    static let partialSuffix = ".mobileflow-partial"

    enum PathError: Error, Equatable, CustomStringConvertible {
        case invalidRunID(String)
        case invalidFileName(String)
        case escapesRunFolder(String)

        var description: String {
            switch self {
            case .invalidRunID(let id): "Invalid run ID: \(id)"
            case .invalidFileName(let name): "Invalid destination file name: \(name)"
            case .escapesRunFolder(let path): "Path escapes the run folder: \(path)"
            }
        }
    }

    /// A run ID such as `20261207T221530Z-3fa2`: the UTC start time, then four
    /// random hex digits so two runs in the same second still differ.
    static func makeRunID(date: Date, random: UInt16) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(
            format: "%04d%02d%02dT%02d%02d%02dZ",
            c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0
        )
        return stamp + "-" + String(format: "%04x", random)
    }

    static func isValidRunID(_ id: String) -> Bool {
        id.wholeMatch(of: #/[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}/#) != nil
    }

    /// The destination name for the `index`th selected file (from 1). The
    /// number prefix keeps names unique when two source folders hold files
    /// with the same name; only the source's last path component is kept.
    static func destinationFileName(index: Int, sourceRelativePath: String) throws -> String {
        let base = sourceRelativePath.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? ""
        guard index > 0, !base.isEmpty, base != ".", base != "..", !base.contains("\0") else {
            throw PathError.invalidFileName(sourceRelativePath)
        }
        let name = String(format: "%03d-", index) + base
        try validateFileName(name)
        return name
    }

    static func partialFileName(for finalName: String) -> String {
        finalName + partialSuffix
    }

    /// A single path component that names a new file, never a directory
    /// traversal or a hidden file.
    static func validateFileName(_ name: String) throws {
        guard !name.isEmpty,
              name != ".", name != "..",
              !name.hasPrefix("."),
              !name.contains("/"),
              !name.contains("\0"),
              name.utf8.count <= 255
        else {
            throw PathError.invalidFileName(name)
        }
    }

    /// `<destination>/MobileFlow-probe`.
    static func probeFolderURL(destinationRoot: URL) -> URL {
        destinationRoot.appendingPathComponent(probeFolderName, isDirectory: true)
    }

    /// `<destination>/MobileFlow-probe/<run-id>`.
    static func runFolderURL(destinationRoot: URL, runID: String) throws -> URL {
        guard isValidRunID(runID) else { throw PathError.invalidRunID(runID) }
        return probeFolderURL(destinationRoot: destinationRoot)
            .appendingPathComponent(runID, isDirectory: true)
    }

    /// A file directly inside the run folder. Throws rather than return a URL
    /// outside it.
    static func fileURL(in runFolder: URL, fileName: String) throws -> URL {
        try validateFileName(fileName)
        let url = runFolder.appendingPathComponent(fileName, isDirectory: false)
        guard isDirectChild(url, of: runFolder) else {
            throw PathError.escapesRunFolder(url.path)
        }
        return url
    }

    /// True when `url` is exactly one component below `folder`, after
    /// resolving `.` and `..` lexically.
    static func isDirectChild(_ url: URL, of folder: URL) -> Bool {
        let parent = folder.standardizedFileURL.pathComponents
        let child = url.standardizedFileURL.pathComponents
        return child.count == parent.count + 1 && Array(child.prefix(parent.count)) == parent
    }

    /// True when either path is the other or lies inside it. Compared on
    /// standardized components, so `/a/b` and `/a/bc` do not overlap.
    static func overlaps(_ a: URL, _ b: URL) -> Bool {
        let x = a.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let y = b.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let n = min(x.count, y.count)
        return Array(x.prefix(n)) == Array(y.prefix(n))
    }
}
