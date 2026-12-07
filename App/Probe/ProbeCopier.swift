import Darwin
import Foundation

/// A file the user chose from the source folder.
struct SourceFile: Sendable, Hashable, Identifiable {
    /// Relative to the source folder, with `/` separators.
    var relativePath: String
    var size: Int64
    var id: String { relativePath }
}

/// What one run will do. Built on the main actor, run off it.
struct ProbePlan: Sendable {
    var runID: String
    var sourceFolder: URL
    var destinationFolder: URL
    var files: [SourceFile]
    var bufferBytes: Int
    var readCache: RunRecord.ReadCache

    static let bufferChoices = [256 * 1024, 1024 * 1024, 4 * 1024 * 1024, 16 * 1024 * 1024]
    static let defaultBuffer = 4 * 1024 * 1024
    /// Space kept free beyond the files themselves: one 1 MiB exFAT cluster
    /// per file plus a margin.
    static let headroomBytes: Int64 = 64 * 1024 * 1024

    var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }
    var requiredBytes: Int64 { totalBytes + Int64(files.count) * 1024 * 1024 + Self.headroomBytes }
}

struct ProbeProgress: Sendable, Equatable {
    enum Phase: String, Sendable {
        case preparing = "Preparing the run folder"
        case copying = "Copying and hashing"
        case flushing = "Flushing to the drive"
        case renaming = "Giving the file its final name"
        case readingBack = "Reading back and hashing"
        case done = "Done"
    }

    var fileIndex: Int
    var fileCount: Int
    var fileName: String
    var phase: Phase
    var bytesDone: UInt64
    var bytesTotal: UInt64

    var fraction: Double {
        bytesTotal == 0 ? 1 : min(1, Double(bytesDone) / Double(bytesTotal))
    }
}

enum ProbeError: Error, Equatable, CustomStringConvertible {
    case posix(String, Int32)
    case refused(String)

    var description: String {
        switch self {
        case .posix(let call, let code): "\(call) failed: \(POSIXErrorText.name(code))"
        case .refused(let why): why
        }
    }
}

/// Reasons a plan MUST NOT run. Empty means it may.
enum ProbePreflight {
    static func problems(
        plan: ProbePlan,
        source: VolumeIdentity,
        destination: VolumeIdentity
    ) -> [String] {
        var problems: [String] = []
        if plan.files.isEmpty {
            problems.append("Choose at least one source file.")
        }
        if !ProbePlan.bufferChoices.contains(plan.bufferBytes) {
            problems.append("The buffer size is not one of the offered sizes.")
        }
        if ProbePaths.overlaps(plan.sourceFolder, plan.destinationFolder) {
            problems.append("The source and destination folders overlap. Choose a destination outside the source.")
        }
        switch source.sameVolume(as: destination) {
        case .same:
            problems.append("The destination is on the source's volume. The probe never writes to the source volume.")
        case .unknown:
            problems.append("iPadOS did not report enough to tell whether the source and destination share a volume, so the probe refuses to write.")
        case .different:
            break
        }
        if destination.isReadOnly == true {
            problems.append("iPadOS reports the destination volume as read-only.")
        }
        if let free = destination.availableCapacity {
            if free < plan.requiredBytes {
                problems.append("The destination has \(Format.bytes(free)) free; the run needs \(Format.bytes(plan.requiredBytes)).")
            }
        } else {
            problems.append("iPadOS did not report the destination's free space.")
        }
        return problems
    }
}

/// The probe's copy engine. It reads the source only through descriptors
/// opened `O_RDONLY`, and writes only to files it creates with `O_EXCL`
/// inside the run folder it creates. It deletes nothing.
struct ProbeCopier: Sendable {
    let plan: ProbePlan

    /// Creates `MobileFlow-probe/` if it is missing, then the run folder,
    /// which MUST be new.
    func prepareRunFolder() throws -> URL {
        let probe = ProbePaths.probeFolderURL(destinationRoot: plan.destinationFolder)
        if mkdir(probe.path, 0o755) != 0 {
            let code = errno
            guard code == EEXIST else { throw ProbeError.posix("mkdir \(ProbePaths.probeFolderName)", code) }
            var st = stat()
            guard lstat(probe.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else {
                throw ProbeError.refused("\(ProbePaths.probeFolderName) exists on the destination but is not a folder. The probe will not touch it.")
            }
        }
        let run = try ProbePaths.runFolderURL(destinationRoot: plan.destinationFolder, runID: plan.runID)
        if mkdir(run.path, 0o755) != 0 {
            let code = errno
            if code == EEXIST {
                throw ProbeError.refused("The run folder \(plan.runID) already exists. The probe will not write into a folder it did not create.")
            }
            throw ProbeError.posix("mkdir \(plan.runID)", code)
        }
        return run
    }

    /// Runs every file in order. A failure on one file is recorded and the
    /// run moves on; cancellation stops it.
    func run(
        into record: RunRecord,
        progress: @Sendable (ProbeProgress) -> Void,
        isCancelled: () -> Bool
    ) -> RunRecord {
        var record = record
        record.source.availableBytesBefore = VolumeIdentity.availableBytes(folder: plan.sourceFolder)
        record.destination.availableBytesBefore = VolumeIdentity.availableBytes(folder: plan.destinationFolder)

        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: plan.bufferBytes, alignment: 16 * 1024)
        defer { buffer.deallocate() }

        do {
            progress(ProbeProgress(fileIndex: 0, fileCount: plan.files.count, fileName: "", phase: .preparing, bytesDone: 0, bytesTotal: 0))
            let runFolder = try prepareRunFolder()
            record.outcome = .finished
            for (offset, file) in plan.files.enumerated() {
                if isCancelled() {
                    record.outcome = .cancelled
                    break
                }
                let result = copyFile(
                    index: offset + 1,
                    file: file,
                    runFolder: runFolder,
                    buffer: buffer,
                    progress: progress,
                    isCancelled: isCancelled
                )
                record.files.append(result)
                if result.error == ProbeRunText.cancelled {
                    record.outcome = .cancelled
                    break
                }
            }
        } catch {
            record.outcome = .failed
            record.note = String(describing: error)
        }

        record.source.availableBytesAfter = VolumeIdentity.availableBytes(folder: plan.sourceFolder)
        record.destination.availableBytesAfter = VolumeIdentity.availableBytes(folder: plan.destinationFolder)
        record.finishedAt = Date()
        return record
    }

    func copyFile(
        index: Int,
        file: SourceFile,
        runFolder: URL,
        buffer: UnsafeMutableRawBufferPointer,
        progress: @Sendable (ProbeProgress) -> Void,
        isCancelled: () -> Bool
    ) -> RunRecord.FileRecord {
        var out = RunRecord.FileRecord(sourcePath: file.relativePath, destinationName: "", bytes: 0)
        let clock = ContinuousClock()
        let total = UInt64(max(0, file.size))
        let name = (file.relativePath as NSString).lastPathComponent
        var last = clock.now

        func report(_ phase: ProbeProgress.Phase, _ done: UInt64, force: Bool = false) {
            let now = clock.now
            guard force || last.duration(to: now) >= .milliseconds(100) else { return }
            last = now
            progress(ProbeProgress(fileIndex: index, fileCount: plan.files.count, fileName: name, phase: phase, bytesDone: done, bytesTotal: total))
        }

        var sourceFD: Int32 = -1
        var destFD: Int32 = -1
        defer {
            if sourceFD >= 0 { close(sourceFD) }
            if destFD >= 0 { close(destFD) }
        }

        do {
            let finalName = try ProbePaths.destinationFileName(index: index, sourceRelativePath: file.relativePath)
            out.destinationName = finalName
            let finalURL = try ProbePaths.fileURL(in: runFolder, fileName: finalName)
            let partialURL = try ProbePaths.fileURL(in: runFolder, fileName: ProbePaths.partialFileName(for: finalName))
            let sourceURL = plan.sourceFolder.appendingPathComponent(file.relativePath, isDirectory: false)

            out.sourceStatBefore = Self.sourceStat(sourceURL.path)

            // Source: read-only, never follow a link, never create.
            sourceFD = open(sourceURL.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            guard sourceFD >= 0 else { throw ProbeError.posix("open source", errno) }
            var st = stat()
            guard fstat(sourceFD, &st) == 0 else { throw ProbeError.posix("fstat source", errno) }
            guard (st.st_mode & S_IFMT) == S_IFREG else { throw ProbeError.refused("The source is not a regular file.") }
            try applyReadCache(sourceFD, what: "source")

            // Destination: a new file inside the run folder; O_EXCL refuses
            // to open anything that already exists.
            destFD = open(partialURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o644)
            guard destFD >= 0 else { throw ProbeError.posix("create destination", errno) }

            report(.copying, 0, force: true)
            var source = FileDescriptorSource(fd: sourceFD)
            var sink = FileDescriptorSink(fd: destFD)
            let copied = try StreamHasher.copy(
                from: &source, to: &sink, buffer: buffer,
                onProgress: { report(.copying, $0) },
                isCancelled: isCancelled
            )
            out.bytes = copied.bytes
            out.sourceSHA256 = copied.sha256
            out.sourceRead = RunRecord.Timing(bytes: copied.bytes, seconds: copied.times.read.seconds)
            out.sourceHash = RunRecord.Timing(bytes: copied.bytes, seconds: copied.times.hash.seconds)
            out.sourceReadAndHash = RunRecord.Timing(bytes: copied.bytes, seconds: (copied.times.read + copied.times.hash).seconds)
            out.write = RunRecord.Timing(bytes: copied.bytes, seconds: copied.times.write.seconds)
            close(sourceFD)
            sourceFD = -1
            out.recordSourceStat(after: Self.sourceStat(sourceURL.path))

            report(.flushing, copied.bytes, force: true)
            out.fsync = Self.timed { fsync(destFD) }
            out.fullFsync = Self.timed { fcntl(destFD, F_FULLFSYNC) }
            let closeResult = close(destFD)
            destFD = -1
            if closeResult != 0 { throw ProbeError.posix("close destination", errno) }

            report(.renaming, copied.bytes, force: true)
            let rename = Self.renameExclusive(from: partialURL, to: finalURL)
            out.rename = rename
            let readBackURL = rename.result == "ok" ? finalURL : partialURL

            report(.readingBack, 0, force: true)
            var readFD = open(readBackURL.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
            guard readFD >= 0 else { throw ProbeError.posix("open for read-back", errno) }
            defer { if readFD >= 0 { close(readFD) } }
            try applyReadCache(readFD, what: "read-back")
            var readBack = FileDescriptorSource(fd: readFD)
            let check = try StreamHasher.hash(
                &readBack, buffer: buffer,
                onProgress: { report(.readingBack, $0) },
                isCancelled: isCancelled
            )
            close(readFD)
            readFD = -1
            out.readBackSHA256 = check.sha256
            out.readBack = RunRecord.Timing(bytes: check.bytes, seconds: (check.times.read + check.times.hash).seconds)
            out.hashesMatch = check.sha256 == copied.sha256 && check.bytes == copied.bytes
            report(.done, check.bytes, force: true)
        } catch is CancellationError {
            out.error = ProbeRunText.cancelled
        } catch {
            out.error = String(describing: error)
        }
        return out
    }

    private func applyReadCache(_ fd: Int32, what: String) throws {
        guard plan.readCache == .noCache else { return }
        if fcntl(fd, F_NOCACHE, 1) == -1 {
            throw ProbeError.posix("F_NOCACHE on \(what)", errno)
        }
    }

    static func timed(_ call: () -> Int32) -> RunRecord.FlushRecord {
        let clock = ContinuousClock()
        let start = clock.now
        let rc = call()
        let code = errno
        let seconds = start.duration(to: clock.now).seconds
        return RunRecord.FlushRecord(seconds: seconds, result: rc == -1 ? POSIXErrorText.name(code) : "ok")
    }

    /// Renames without replacing anything. `renamex_np(RENAME_EXCL)` first;
    /// if the file system refuses the flag, a plain `rename` only after
    /// `lstat` shows the final name is free. The run folder is new and only
    /// this probe writes in it, so that check is not racing another writer.
    static func renameExclusive(from: URL, to: URL) -> RunRecord.RenameRecord {
        let clock = ContinuousClock()
        let start = clock.now
        if renamex_np(from.path, to.path, UInt32(RENAME_EXCL)) == 0 {
            return .init(seconds: start.duration(to: clock.now).seconds, method: "renamex_np(RENAME_EXCL)", result: "ok")
        }
        let code = errno
        guard code == ENOTSUP || code == EINVAL else {
            return .init(seconds: start.duration(to: clock.now).seconds, method: "renamex_np(RENAME_EXCL)", result: POSIXErrorText.name(code))
        }
        let method = "rename after lstat; RENAME_EXCL refused with \(POSIXErrorText.name(code))"
        var st = stat()
        if lstat(to.path, &st) == 0 {
            return .init(seconds: start.duration(to: clock.now).seconds, method: method, result: "Refused: the final name already exists")
        }
        let rc = Darwin.rename(from.path, to.path)
        let renameCode = errno
        return .init(seconds: start.duration(to: clock.now).seconds, method: method, result: rc == 0 ? "ok" : POSIXErrorText.name(renameCode))
    }

    static func sourceStat(_ path: String) -> RunRecord.SourceStat? {
        var st = stat()
        guard stat(path, &st) == 0 else { return nil }
        func seconds(_ t: timespec) -> Double { Double(t.tv_sec) + Double(t.tv_nsec) / 1e9 }
        return .init(size: Int64(st.st_size), modified: seconds(st.st_mtimespec), accessed: seconds(st.st_atimespec))
    }
}

enum ProbeRunText {
    static let cancelled = "Cancelled"
}

struct FileDescriptorSource: ByteSource {
    let fd: Int32

    mutating func read(into buffer: UnsafeMutableRawBufferPointer) throws -> Int {
        while true {
            let n = Darwin.read(fd, buffer.baseAddress, buffer.count)
            if n >= 0 { return n }
            if errno == EINTR { continue }
            throw ProbeError.posix("read", errno)
        }
    }
}

struct FileDescriptorSink: ByteSink {
    let fd: Int32

    mutating func write(_ bytes: UnsafeRawBufferPointer) throws {
        guard let base = bytes.baseAddress else { return }
        var offset = 0
        while offset < bytes.count {
            let n = Darwin.write(fd, base + offset, bytes.count - offset)
            if n < 0 {
                if errno == EINTR { continue }
                throw ProbeError.posix("write", errno)
            }
            offset += n
        }
    }
}
