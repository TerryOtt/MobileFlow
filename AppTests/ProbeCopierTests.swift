import CryptoKit
import Foundation
import Testing
@testable import MobileFlow

/// End-to-end runs of the copy engine on the simulator's own file system.
/// They prove the engine's rules (read-only source, new run folder, no
/// overwrite, matching read-back); they say nothing about exFAT drives on the
/// iPad, which only the rig can show.
struct ProbeCopierTests {
    private struct Sandbox {
        let root: URL
        let source: URL
        let destination: URL

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("ProbeCopier-\(UUID().uuidString)", isDirectory: true)
            source = root.appendingPathComponent("card", isDirectory: true)
            destination = root.appendingPathComponent("ssd", isDirectory: true)
            try FileManager.default.createDirectory(at: source.appendingPathComponent("DCIM/100CANON"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    private func bytes(_ count: Int, seed: UInt8) -> Data {
        Data((0..<count).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ Int(seed)) })
    }

    private func plan(_ box: Sandbox, files: [SourceFile], runID: String = "20261207T221530Z-3fa2", buffer: Int = 256 * 1024, cache: RunRecord.ReadCache = .default) -> ProbePlan {
        ProbePlan(runID: runID, sourceFolder: box.source, destinationFolder: box.destination, files: files, bufferBytes: buffer, readCache: cache)
    }

    private func emptyRecord(_ plan: ProbePlan) -> RunRecord {
        let identity = VolumeIdentity(folderName: "x", folderPath: "/x")
        return RunRecord(
            runID: plan.runID, startedAt: Date(), finishedAt: nil, outcome: .running,
            device: .init(model: "test", systemName: "test", systemVersion: "0"),
            app: .init(version: "0", build: "0"),
            settings: .init(bufferBytes: plan.bufferBytes, readCache: plan.readCache),
            source: .init(identity: identity), destination: .init(identity: identity),
            runFolder: "", files: [], note: nil
        )
    }

    @Test(arguments: [RunRecord.ReadCache.default, .noCache])
    func copiesHashesAndLeavesTheSourceAlone(cache: RunRecord.ReadCache) throws {
        let box = try Sandbox()
        defer { box.remove() }
        let a = bytes(3 * 1024 * 1024 + 17, seed: 1)
        let b = bytes(1000, seed: 2)
        let aURL = box.source.appendingPathComponent("DCIM/100CANON/_DOO0001.CR3")
        let bURL = box.source.appendingPathComponent("DCIM/100CANON/_DOO0001.xmp")
        try a.write(to: aURL)
        try b.write(to: bURL)
        let aBefore = try FileManager.default.attributesOfItem(atPath: aURL.path)[.modificationDate] as? Date

        let p = plan(box, files: [
            SourceFile(relativePath: "DCIM/100CANON/_DOO0001.CR3", size: Int64(a.count)),
            SourceFile(relativePath: "DCIM/100CANON/_DOO0001.xmp", size: Int64(b.count)),
        ], cache: cache)
        let result = ProbeCopier(plan: p).run(into: emptyRecord(p), progress: { _ in }, isCancelled: { false })

        #expect(result.outcome == .finished)
        #expect(result.note == nil)
        #expect(result.files.count == 2)
        for file in result.files {
            #expect(file.error == nil)
            #expect(file.hashesMatch == true)
            #expect(file.rename?.result == "ok")
            #expect(file.fsync?.result == "ok")
            #expect(file.readBackMayBeCached)
        }
        #expect(result.files[0].sourceSHA256 == StreamHasher.hex(SHA256.hash(data: a)))
        #expect(result.files[0].bytes == UInt64(a.count))

        let run = box.destination.appendingPathComponent("MobileFlow-probe/20261207T221530Z-3fa2")
        let names = try FileManager.default.contentsOfDirectory(atPath: run.path).sorted()
        #expect(names == ["001-_DOO0001.CR3", "002-_DOO0001.xmp"])
        #expect(try Data(contentsOf: run.appendingPathComponent("001-_DOO0001.CR3")) == a)

        // The source is byte-for-byte and timestamp-for-timestamp unchanged.
        #expect(try Data(contentsOf: aURL) == a)
        #expect(try Data(contentsOf: bURL) == b)
        #expect(try FileManager.default.attributesOfItem(atPath: aURL.path)[.modificationDate] as? Date == aBefore)
        #expect(try FileManager.default.contentsOfDirectory(atPath: box.source.appendingPathComponent("DCIM/100CANON").path).sorted() == ["_DOO0001.CR3", "_DOO0001.xmp"])
    }

    @Test func anExistingRunFolderIsNeverWrittenInto() throws {
        let box = try Sandbox()
        defer { box.remove() }
        try bytes(10, seed: 3).write(to: box.source.appendingPathComponent("a.CR3"))
        let run = box.destination.appendingPathComponent("MobileFlow-probe/20261207T221530Z-3fa2")
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true)
        let theirs = run.appendingPathComponent("001-a.CR3")
        try Data("not ours".utf8).write(to: theirs)

        let p = plan(box, files: [SourceFile(relativePath: "a.CR3", size: 10)])
        let result = ProbeCopier(plan: p).run(into: emptyRecord(p), progress: { _ in }, isCancelled: { false })

        #expect(result.outcome == .failed)
        #expect(result.files.isEmpty)
        #expect(try Data(contentsOf: theirs) == Data("not ours".utf8))
    }

    @Test func aProbeFolderThatIsAFileIsLeftAlone() throws {
        let box = try Sandbox()
        defer { box.remove() }
        try bytes(10, seed: 4).write(to: box.source.appendingPathComponent("a.CR3"))
        let squatter = box.destination.appendingPathComponent("MobileFlow-probe")
        try Data("file".utf8).write(to: squatter)

        let p = plan(box, files: [SourceFile(relativePath: "a.CR3", size: 10)])
        let result = ProbeCopier(plan: p).run(into: emptyRecord(p), progress: { _ in }, isCancelled: { false })

        #expect(result.outcome == .failed)
        #expect(try Data(contentsOf: squatter) == Data("file".utf8))
    }

    @Test func anEarlierRunsFolderIsKept() throws {
        let box = try Sandbox()
        defer { box.remove() }
        try bytes(10, seed: 5).write(to: box.source.appendingPathComponent("a.CR3"))
        let earlier = box.destination.appendingPathComponent("MobileFlow-probe/20261206T000000Z-0001")
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data("earlier".utf8).write(to: earlier.appendingPathComponent("001-a.CR3"))

        let p = plan(box, files: [SourceFile(relativePath: "a.CR3", size: 10)])
        let result = ProbeCopier(plan: p).run(into: emptyRecord(p), progress: { _ in }, isCancelled: { false })

        #expect(result.outcome == .finished)
        #expect(try Data(contentsOf: earlier.appendingPathComponent("001-a.CR3")) == Data("earlier".utf8))
    }

    @Test func aMissingSourceFileIsRecordedAndTheRunGoesOn() throws {
        let box = try Sandbox()
        defer { box.remove() }
        try bytes(10, seed: 6).write(to: box.source.appendingPathComponent("b.CR3"))

        let p = plan(box, files: [
            SourceFile(relativePath: "gone.CR3", size: 10),
            SourceFile(relativePath: "b.CR3", size: 10),
        ])
        let result = ProbeCopier(plan: p).run(into: emptyRecord(p), progress: { _ in }, isCancelled: { false })

        #expect(result.files.count == 2)
        #expect(result.files[0].error != nil)
        #expect(result.files[0].hashesMatch == nil)
        #expect(result.files[1].hashesMatch == true)
    }

    @Test func cancellationStopsTheRunAndLeavesAPartialName() throws {
        let box = try Sandbox()
        defer { box.remove() }
        try bytes(1024 * 1024, seed: 7).write(to: box.source.appendingPathComponent("a.CR3"))

        let p = plan(box, files: [SourceFile(relativePath: "a.CR3", size: 1024 * 1024)], buffer: 256 * 1024)
        let calls = Counter()
        let result = ProbeCopier(plan: p).run(into: emptyRecord(p), progress: { _ in }, isCancelled: { calls.next() > 3 })

        #expect(result.outcome == .cancelled)
        #expect(result.files.first?.error == ProbeRunText.cancelled)
        let run = box.destination.appendingPathComponent("MobileFlow-probe/20261207T221530Z-3fa2")
        #expect(try FileManager.default.contentsOfDirectory(atPath: run.path) == ["001-a.CR3.mobileflow-partial"])
    }

    @Test func renameNeverReplacesAnExistingFile() throws {
        let box = try Sandbox()
        defer { box.remove() }
        let from = box.destination.appendingPathComponent("x.mobileflow-partial")
        let to = box.destination.appendingPathComponent("x")
        try Data("new".utf8).write(to: from)
        try Data("old".utf8).write(to: to)

        let rename = ProbeCopier.renameExclusive(from: from, to: to)

        #expect(rename.result != "ok")
        #expect(try Data(contentsOf: to) == Data("old".utf8))
        #expect(try Data(contentsOf: from) == Data("new".utf8))
    }

    @Test func preflightRefusesTheSourceVolumeAndOverlap() throws {
        let box = try Sandbox()
        defer { box.remove() }
        let source = VolumeIdentity.read(folder: box.source)
        let destination = VolumeIdentity.read(folder: box.destination)
        #expect(source.fileSystemType != nil)
        #expect(source.sameVolume(as: destination) == .same)

        let p = plan(box, files: [SourceFile(relativePath: "a.CR3", size: 10)])
        let problems = ProbePreflight.problems(plan: p, source: source, destination: destination)
        #expect(problems.contains { $0.contains("source's volume") })

        var inside = p
        inside.destinationFolder = box.source.appendingPathComponent("DCIM")
        #expect(ProbePreflight.problems(plan: inside, source: source, destination: destination).contains { $0.contains("overlap") })
    }

    @Test func preflightPassesForSeparateVolumesWithRoom() {
        var source = VolumeIdentity(folderName: "card", folderPath: "/V/card")
        source.fileSystemID = "00000001:00000000"
        source.mountedOn = "/V/card"
        var destination = VolumeIdentity(folderName: "ssd", folderPath: "/V/ssd")
        destination.fileSystemID = "00000002:00000000"
        destination.mountedOn = "/V/ssd"
        destination.availableCapacity = 10_000_000_000
        let p = ProbePlan(
            runID: "20261207T221530Z-3fa2",
            sourceFolder: URL(fileURLWithPath: "/V/card"), destinationFolder: URL(fileURLWithPath: "/V/ssd"),
            files: [SourceFile(relativePath: "a.CR3", size: 50_000_000)],
            bufferBytes: ProbePlan.defaultBuffer, readCache: .default
        )
        #expect(ProbePreflight.problems(plan: p, source: source, destination: destination) == [])

        destination.availableCapacity = 1_000
        #expect(ProbePreflight.problems(plan: p, source: source, destination: destination).count == 1)
        destination.availableCapacity = nil
        destination.mountedOn = nil
        #expect(ProbePreflight.problems(plan: p, source: source, destination: destination).count == 2)
    }
}

private final class Counter: @unchecked Sendable {
    private var value = 0
    func next() -> Int {
        value += 1
        return value
    }
}
