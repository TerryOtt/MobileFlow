import CryptoKit
import Foundation

/// Something the probe reads in chunks: a source file, a destination file
/// being read back, or test data.
protocol ByteSource {
    /// Fills up to `buffer.count` bytes and returns how many; 0 means the end.
    mutating func read(into buffer: UnsafeMutableRawBufferPointer) throws -> Int
}

/// Something the probe writes chunks to. A write either takes every byte or
/// throws.
protocol ByteSink {
    mutating func write(_ bytes: UnsafeRawBufferPointer) throws
}

/// Time spent in each part of one streaming pass, measured around each call.
struct PhaseTimes: Sendable, Equatable {
    var read: Duration = .zero
    var hash: Duration = .zero
    var write: Duration = .zero
}

struct StreamResult: Sendable, Equatable {
    let bytes: UInt64
    let sha256: String
    let times: PhaseTimes
    /// The most bytes handed to the hasher (and sink) at once. Never more than
    /// the buffer, which the tests check.
    let largestChunk: Int
    let chunks: Int
}

/// One bounded-buffer pass over a source, hashing every byte with SHA-256
/// and, when a sink is given, writing every byte to it. Nothing reads a whole
/// file into memory: the caller's buffer is the only one.
enum StreamHasher {
    static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    static func hash<S: ByteSource>(
        _ source: inout S,
        buffer: UnsafeMutableRawBufferPointer,
        onProgress: (UInt64) -> Void = { _ in },
        isCancelled: () -> Bool = { false }
    ) throws -> StreamResult {
        var none: NullSink? = nil
        return try stream(&source, sink: &none, buffer: buffer, onProgress: onProgress, isCancelled: isCancelled)
    }

    static func copy<S: ByteSource, K: ByteSink>(
        from source: inout S,
        to sink: inout K,
        buffer: UnsafeMutableRawBufferPointer,
        onProgress: (UInt64) -> Void = { _ in },
        isCancelled: () -> Bool = { false }
    ) throws -> StreamResult {
        var some: K? = sink
        defer { sink = some! }
        return try stream(&source, sink: &some, buffer: buffer, onProgress: onProgress, isCancelled: isCancelled)
    }

    private static func stream<S: ByteSource, K: ByteSink>(
        _ source: inout S,
        sink: inout K?,
        buffer: UnsafeMutableRawBufferPointer,
        onProgress: (UInt64) -> Void,
        isCancelled: () -> Bool
    ) throws -> StreamResult {
        precondition(buffer.count > 0, "The stream buffer must not be empty")
        let clock = ContinuousClock()
        var hasher = SHA256()
        var times = PhaseTimes()
        var total: UInt64 = 0
        var largest = 0
        var chunks = 0

        while true {
            if isCancelled() { throw CancellationError() }

            let readStart = clock.now
            let count = try source.read(into: buffer)
            times.read += readStart.duration(to: clock.now)
            if count == 0 { break }
            precondition(count <= buffer.count, "A source returned more bytes than the buffer holds")

            let chunk = UnsafeRawBufferPointer(rebasing: buffer[0..<count])

            let hashStart = clock.now
            hasher.update(bufferPointer: chunk)
            times.hash += hashStart.duration(to: clock.now)

            if sink != nil {
                let writeStart = clock.now
                try sink!.write(chunk)
                times.write += writeStart.duration(to: clock.now)
            }

            total += UInt64(count)
            largest = max(largest, count)
            chunks += 1
            onProgress(total)
        }

        return StreamResult(
            bytes: total,
            sha256: hex(hasher.finalize()),
            times: times,
            largestChunk: largest,
            chunks: chunks
        )
    }
}

private struct NullSink: ByteSink {
    mutating func write(_ bytes: UnsafeRawBufferPointer) throws {}
}

extension Duration {
    var seconds: Double {
        let c = components
        return Double(c.seconds) + Double(c.attoseconds) / 1e18
    }
}
