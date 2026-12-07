import Foundation

/// Everything one probe run measured, exported as JSON. The schema is
/// versioned so later probes can read old runs or refuse them by name.
struct RunRecord: Codable, Sendable, Equatable, Identifiable {
    static let currentSchema = 1

    /// The only assurance this probe can give. Cache-aware read-back is card
    /// #0007, so a matching read-back is not evidence the bytes are on the
    /// media.
    static let assurance =
        "Copied and hash-checked. The read-back may have been served from the iPadOS cache; this run is not verification on the media (card #0007)."

    var schema: Int = RunRecord.currentSchema
    var runID: String
    var startedAt: Date
    var finishedAt: Date?
    var outcome: Outcome
    var assurance: String = RunRecord.assurance
    var device: DeviceInfo
    var app: AppInfo
    var settings: Settings
    var source: FolderRecord
    var destination: FolderRecord
    /// The run folder's path relative to the destination folder.
    var runFolder: String
    var files: [FileRecord]
    var note: String?

    var id: String { runID }

    enum Outcome: String, Codable, Sendable {
        case running
        case finished
        case cancelled
        case failed
    }

    struct DeviceInfo: Codable, Sendable, Equatable {
        /// The hardware identifier from `uname`, such as `iPad17,1`.
        var model: String
        var systemName: String
        var systemVersion: String
    }

    struct AppInfo: Codable, Sendable, Equatable {
        var version: String
        var build: String
    }

    struct Settings: Codable, Sendable, Equatable {
        var bufferBytes: Int
        /// `default`, or `noCache` when reads asked iPadOS not to cache
        /// (`F_NOCACHE`). Writes are never given that flag.
        var readCache: ReadCache
    }

    enum ReadCache: String, Codable, Sendable, CaseIterable {
        case `default`
        case noCache
    }

    struct FolderRecord: Codable, Sendable, Equatable {
        var identity: VolumeIdentity
        /// Free bytes on the volume before the first file and after the last,
        /// as iPadOS reported them.
        var availableBytesBefore: Int64?
        var availableBytesAfter: Int64?
    }

    struct FileRecord: Codable, Sendable, Equatable {
        var sourcePath: String
        var destinationName: String
        var bytes: UInt64
        var sourceSHA256: String?
        var readBackSHA256: String?
        /// Nil until both hashes exist.
        var hashesMatch: Bool?
        var readBackMayBeCached: Bool = true
        var sourceRead: Timing?
        var sourceHash: Timing?
        /// The read and hash of the source as one figure, which is what the
        /// card asks for.
        var sourceReadAndHash: Timing?
        var write: Timing?
        var fsync: FlushRecord?
        var fullFsync: FlushRecord?
        var rename: RenameRecord?
        var readBack: Timing?
        var sourceStatBefore: SourceStat?
        var sourceStatAfter: SourceStat?
        /// True when the source's size, modification time or access time
        /// changed while the probe read it. The probe itself only reads, so
        /// a change means iPadOS or the file system wrote to the source.
        var sourceMetadataChanged: Bool?
        var error: String?

        mutating func recordSourceStat(after: SourceStat?) {
            sourceStatAfter = after
            if let before = sourceStatBefore, let after {
                sourceMetadataChanged = before != after
            }
        }
    }

    struct Timing: Codable, Sendable, Equatable {
        var seconds: Double
        /// Megabytes (10^6 bytes) per second; nil when the time was zero.
        var megabytesPerSecond: Double?

        init(bytes: UInt64, seconds: Double) {
            self.seconds = seconds
            self.megabytesPerSecond = seconds > 0 ? Double(bytes) / 1_000_000 / seconds : nil
        }
    }

    struct FlushRecord: Codable, Sendable, Equatable {
        var seconds: Double
        /// `ok`, or the error the call returned, such as `ENOTSUP`.
        var result: String
    }

    struct RenameRecord: Codable, Sendable, Equatable {
        var seconds: Double
        /// `renamex_np(RENAME_EXCL)`, or the fallback used when the file
        /// system refused that flag.
        var method: String
        var result: String
    }

    struct SourceStat: Codable, Sendable, Equatable {
        var size: Int64
        var modified: Double
        var accessed: Double
    }
}

extension RunRecord {
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    func jsonData() throws -> Data {
        try Self.encoder().encode(self)
    }

    enum DecodeError: Error, Equatable {
        case unknownSchema(Int)
    }

    /// Decodes a run, refusing a schema this build does not understand
    /// rather than guessing.
    static func decode(_ data: Data) throws -> RunRecord {
        struct Header: Decodable { let schema: Int }
        let header = try decoder().decode(Header.self, from: data)
        guard header.schema == currentSchema else { throw DecodeError.unknownSchema(header.schema) }
        return try decoder().decode(RunRecord.self, from: data)
    }
}
