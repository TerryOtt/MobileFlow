import Foundation
import Testing
@testable import MobileFlow

extension RunRecord {
    static func sample() -> RunRecord {
        var identity = VolumeIdentity(folderName: "Probe", folderPath: "/private/var/mobile/OWC/Probe")
        identity.volumeName = "OWC"
        identity.fileSystemType = "exfat"
        var file = FileRecord(sourcePath: "DCIM/100CANON/_DOO0001.CR3", destinationName: "001-_DOO0001.CR3", bytes: 50_000_000)
        file.sourceSHA256 = String(repeating: "a", count: 64)
        file.readBackSHA256 = String(repeating: "a", count: 64)
        file.hashesMatch = true
        file.sourceReadAndHash = Timing(bytes: 50_000_000, seconds: 0.5)
        file.write = Timing(bytes: 50_000_000, seconds: 0.25)
        file.fsync = FlushRecord(seconds: 0.01, result: "ok")
        file.fullFsync = FlushRecord(seconds: 0.2, result: "errno 45 (Operation not supported)")
        file.rename = RenameRecord(seconds: 0.001, method: "renamex_np(RENAME_EXCL)", result: "ok")
        file.readBack = Timing(bytes: 50_000_000, seconds: 0.1)
        file.sourceStatBefore = SourceStat(size: 50_000_000, modified: 1, accessed: 2)
        file.recordSourceStat(after: SourceStat(size: 50_000_000, modified: 1, accessed: 3))
        return RunRecord(
            runID: "20261207T221530Z-3fa2",
            startedAt: Date(timeIntervalSince1970: 1_796_681_730),
            finishedAt: Date(timeIntervalSince1970: 1_796_681_790),
            outcome: .finished,
            device: DeviceInfo(model: "iPad17,1", systemName: "iPadOS", systemVersion: "27.2.1"),
            app: AppInfo(version: "0.1.0", build: "9.1"),
            settings: Settings(bufferBytes: 4_194_304, readCache: .default),
            source: FolderRecord(identity: identity, availableBytesBefore: 10, availableBytesAfter: 10),
            destination: FolderRecord(identity: identity),
            runFolder: "MobileFlow-probe/20261207T221530Z-3fa2",
            files: [file],
            note: nil
        )
    }
}

struct RunRecordTests {
    @Test func roundTripsThroughJSON() throws {
        let record = RunRecord.sample()
        let decoded = try RunRecord.decode(record.jsonData())
        #expect(decoded == record)
    }

    @Test func jsonIsStableAndCarriesTheAssurance() throws {
        let data = try RunRecord.sample().jsonData()
        #expect(try RunRecord.sample().jsonData() == data)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains(#""schema" : 1"#))
        #expect(text.contains(#""startedAt" : "2026-12-07T22:15:30Z""#))
        #expect(text.contains(#""readBackMayBeCached" : true"#))
        #expect(text.contains("not verification on the media"))
        #expect(text.contains(#""sourceMetadataChanged" : true"#))
    }

    @Test func unknownSchemaIsRefusedByName() throws {
        var object = try #require(JSONSerialization.jsonObject(with: RunRecord.sample().jsonData()) as? [String: Any])
        object["schema"] = 2
        let data = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: RunRecord.DecodeError.unknownSchema(2)) {
            _ = try RunRecord.decode(data)
        }
    }

    @Test func megabytesPerSecondUsesPowersOfTen() {
        #expect(RunRecord.Timing(bytes: 50_000_000, seconds: 0.5).megabytesPerSecond == 100)
        #expect(RunRecord.Timing(bytes: 50_000_000, seconds: 0).megabytesPerSecond == nil)
    }

    @Test func sourceMetadataFlagNeedsBothStats() {
        var file = RunRecord.FileRecord(sourcePath: "a", destinationName: "001-a", bytes: 0)
        file.recordSourceStat(after: .init(size: 1, modified: 1, accessed: 1))
        #expect(file.sourceMetadataChanged == nil)
        file.sourceStatBefore = .init(size: 1, modified: 1, accessed: 1)
        file.recordSourceStat(after: .init(size: 1, modified: 1, accessed: 1))
        #expect(file.sourceMetadataChanged == false)
    }

    @Test func timesUseLowercaseAmPmWithoutLeadingZero() {
        let utc = TimeZone(identifier: "UTC")!
        #expect(Format.time(Date(timeIntervalSince1970: 1_796_681_730), timeZone: utc) == "10:15pm")
        #expect(Format.time(Date(timeIntervalSince1970: 1_796_620_740), timeZone: utc) == "5:19am")
        #expect(Format.dayAndTime(Date(timeIntervalSince1970: 1_796_681_730), timeZone: utc) == "Dec 7, 10:15pm")
    }

    @Test func storeKeepsTheNewestRunsOnly() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("RunStore-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = RunStore(folder: folder)
        for i in 0..<(RunStore.limit + 3) {
            var record = RunRecord.sample()
            record.runID = ProbePaths.makeRunID(date: Date(timeIntervalSince1970: 1_796_681_730 + Double(i)), random: 1)
            record.startedAt = Date(timeIntervalSince1970: 1_796_681_730 + Double(i))
            try store.save(record)
        }
        let loaded = store.load()
        #expect(loaded.runs.count == RunStore.limit)
        #expect(loaded.unreadable == 0)
        #expect(loaded.runs.first?.startedAt == Date(timeIntervalSince1970: 1_796_681_730 + Double(RunStore.limit + 2)))
    }
}
