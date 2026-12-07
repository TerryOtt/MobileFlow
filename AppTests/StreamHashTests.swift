import CryptoKit
import Foundation
import Testing
@testable import MobileFlow

/// In-memory source that can hand back fewer bytes than asked, like a pipe or
/// a slow drive.
struct DataSource: ByteSource {
    let data: Data
    var offset = 0
    var maxChunk = Int.max

    init(_ data: Data, maxChunk: Int = .max) {
        self.data = data
        self.maxChunk = maxChunk
    }

    mutating func read(into buffer: UnsafeMutableRawBufferPointer) throws -> Int {
        let n = min(buffer.count, data.count - offset, maxChunk)
        guard n > 0 else { return 0 }
        let copied = data.copyBytes(
            to: UnsafeMutableRawBufferPointer(rebasing: buffer[0..<n]),
            from: offset..<(offset + n)
        )
        offset += copied
        return copied
    }
}

struct DataSink: ByteSink {
    var data = Data()
    var largestWrite = 0

    mutating func write(_ bytes: UnsafeRawBufferPointer) throws {
        largestWrite = max(largestWrite, bytes.count)
        data.append(contentsOf: Array(bytes))
    }
}

private func withBuffer<T>(_ size: Int, _ body: (UnsafeMutableRawBufferPointer) throws -> T) rethrows -> T {
    let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: size, alignment: 16)
    defer { buffer.deallocate() }
    return try body(buffer)
}

private func randomData(_ count: Int, seed: UInt64) -> Data {
    var state = seed
    var data = Data(count: count)
    for i in 0..<count {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        data[i] = UInt8(truncatingIfNeeded: state >> 33)
    }
    return data
}

struct StreamHashTests {
    @Test func emptyInputHasTheKnownDigest() throws {
        var source = DataSource(Data())
        let result = try withBuffer(64) { try StreamHasher.hash(&source, buffer: $0) }
        #expect(result.sha256 == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(result.bytes == 0)
        #expect(result.chunks == 0)
    }

    @Test func abcHasTheKnownDigest() throws {
        var source = DataSource(Data("abc".utf8))
        let result = try withBuffer(2) { try StreamHasher.hash(&source, buffer: $0) }
        #expect(result.sha256 == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(result.chunks == 2)
    }

    @Test(arguments: [1, 7, 4096, 65_536, 1_048_576])
    func streamedHashEqualsOneShotHash(bufferSize: Int) throws {
        let data = randomData(300_001, seed: UInt64(bufferSize))
        var source = DataSource(data)
        let result = try withBuffer(bufferSize) { try StreamHasher.hash(&source, buffer: $0) }
        #expect(result.sha256 == StreamHasher.hex(SHA256.hash(data: data)))
        #expect(result.bytes == UInt64(data.count))
        #expect(result.largestChunk <= bufferSize)
    }

    @Test func copyWritesEveryByteInChunksNoLargerThanTheBuffer() throws {
        let data = randomData(1_000_003, seed: 42)
        var source = DataSource(data, maxChunk: 50_000)
        var sink = DataSink()
        let result = try withBuffer(65_536) { try StreamHasher.copy(from: &source, to: &sink, buffer: $0) }
        #expect(sink.data == data)
        #expect(sink.largestWrite <= 50_000)
        #expect(result.largestChunk <= 65_536)
        #expect(result.sha256 == StreamHasher.hex(SHA256.hash(data: data)))
    }

    @Test func progressReachesTheTotal() throws {
        let data = randomData(10_000, seed: 7)
        var source = DataSource(data)
        var seen: [UInt64] = []
        _ = try withBuffer(1_000) { try StreamHasher.hash(&source, buffer: $0, onProgress: { seen.append($0) }) }
        #expect(seen.last == 10_000)
        #expect(seen == seen.sorted())
    }

    @Test func cancellationStopsTheStream() throws {
        let data = randomData(10_000, seed: 9)
        var source = DataSource(data)
        var sink = DataSink()
        var calls = 0
        #expect(throws: CancellationError.self) {
            _ = try withBuffer(1_000) {
                try StreamHasher.copy(from: &source, to: &sink, buffer: $0, isCancelled: {
                    calls += 1
                    return calls > 3
                })
            }
        }
        #expect(sink.data.count == 3_000)
    }
}
