import Darwin
import Foundation

/// A selected folder and its volume as iPadOS reports them. Nothing here
/// identifies a physical device: a label, UUID or mount point can repeat or
/// change. Physical identity is card #0010.
struct VolumeIdentity: Codable, Sendable, Equatable {
    var folderName: String
    var folderPath: String

    // From URL resource values. Each is nil when iPadOS did not report it.
    var volumeName: String?
    var volumeUUID: String?
    var volumeIdentifier: String?
    var formatDescription: String?
    var typeName: String?
    var totalCapacity: Int64?
    var availableCapacity: Int64?
    var availableCapacityForImportantUsage: Int64?
    var isRemovable: Bool?
    var isEjectable: Bool?
    var isInternal: Bool?
    var isLocal: Bool?
    var isReadOnly: Bool?
    var volumePath: String?

    // From statfs(2) on the folder.
    var fileSystemType: String?
    var mountedOn: String?
    var mountedFrom: String?
    var fileSystemID: String?
    var blockSize: Int64?

    /// Errors met while reading the values above, so a missing value is
    /// explained rather than silent.
    var readErrors: [String] = []

    static func read(folder url: URL) -> VolumeIdentity {
        var identity = VolumeIdentity(folderName: url.lastPathComponent, folderPath: url.path)

        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeUUIDStringKey, .volumeIdentifierKey,
            .volumeLocalizedFormatDescriptionKey, .volumeTypeNameKey,
            .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsInternalKey,
            .volumeIsLocalKey, .volumeIsReadOnlyKey, .volumeURLKey,
        ]
        var fresh = url
        fresh.removeAllCachedResourceValues()
        do {
            let v = try fresh.resourceValues(forKeys: keys)
            identity.volumeName = v.volumeName
            identity.volumeUUID = v.volumeUUIDString
            identity.volumeIdentifier = v.volumeIdentifier.map { String(describing: $0) }
            identity.formatDescription = v.volumeLocalizedFormatDescription
            identity.typeName = v.volumeTypeName
            identity.totalCapacity = v.volumeTotalCapacity.map { Int64($0) }
            identity.availableCapacity = v.volumeAvailableCapacity.map { Int64($0) }
            identity.availableCapacityForImportantUsage = v.volumeAvailableCapacityForImportantUsage
            identity.isRemovable = v.volumeIsRemovable
            identity.isEjectable = v.volumeIsEjectable
            identity.isInternal = v.volumeIsInternal
            identity.isLocal = v.volumeIsLocal
            identity.isReadOnly = v.volumeIsReadOnly
            identity.volumePath = v.volume?.path
        } catch {
            identity.readErrors.append("Resource values: \(error.localizedDescription)")
        }

        var fs = statfs()
        if statfs(url.path, &fs) == 0 {
            identity.fileSystemType = cString(fs.f_fstypename)
            identity.mountedOn = cString(fs.f_mntonname)
            identity.mountedFrom = cString(fs.f_mntfromname)
            identity.fileSystemID = String(
                format: "%08x:%08x",
                UInt32(bitPattern: fs.f_fsid.val.0),
                UInt32(bitPattern: fs.f_fsid.val.1)
            )
            identity.blockSize = Int64(fs.f_bsize)
        } else {
            identity.readErrors.append("statfs: \(POSIXErrorText.name(errno))")
        }
        return identity
    }

    /// Free bytes on the folder's volume right now, or nil.
    static func availableBytes(folder url: URL) -> Int64? {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        return (try? fresh.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?
            .volumeAvailableCapacity.map { Int64($0) }
    }

    enum SameVolume: Equatable {
        case same
        case different
        case unknown
    }

    /// Whether two folders are on one mounted volume, judged by the
    /// file-system ID and mount point that statfs reports. This says nothing
    /// about physical devices; it is enough to keep destination writes off
    /// the source's volume.
    func sameVolume(as other: VolumeIdentity) -> SameVolume {
        if let a = fileSystemID, let b = other.fileSystemID, a == b { return .same }
        if let a = mountedOn, let b = other.mountedOn, a == b { return .same }
        if fileSystemID != nil, other.fileSystemID != nil, mountedOn != nil, other.mountedOn != nil {
            return .different
        }
        return .unknown
    }

    private static func cString<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

enum POSIXErrorText {
    /// `errno 45 (Operation not supported)`.
    static func name(_ code: Int32) -> String {
        "errno \(code) (\(String(cString: strerror(code))))"
    }
}
