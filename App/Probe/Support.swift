import Foundation

/// Text formats for what people read on screen.
enum Format {
    /// `1.23 GB`, in powers of ten like Files.
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }

    static func bytes(_ value: UInt64) -> String {
        bytes(Int64(clamping: value))
    }

    /// `5:19pm` in the iPad's current time zone (Terry's standing format).
    static func time(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "h:mma"
        f.amSymbol = "am"
        f.pmSymbol = "pm"
        return f.string(from: date)
    }

    /// `Dec 7, 5:19pm`.
    static func dayAndTime(_ date: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "MMM d"
        return f.string(from: date) + ", " + time(date, timeZone: timeZone)
    }

    static func seconds(_ value: Double) -> String {
        String(format: "%.3f s", value)
    }

    static func rate(_ timing: RunRecord.Timing?) -> String {
        guard let timing else { return "Not measured" }
        guard let mbps = timing.megabytesPerSecond else { return Format.seconds(timing.seconds) }
        return String(format: "%.3f s, %.1f MB/s", timing.seconds, mbps)
    }

    static func flush(_ flush: RunRecord.FlushRecord?) -> String {
        guard let flush else { return "Not run" }
        return flush.result == "ok" ? Format.seconds(flush.seconds) : "\(Format.seconds(flush.seconds)), \(flush.result)"
    }

    static func bufferName(_ bytes: Int) -> String {
        bytes >= 1024 * 1024 ? "\(bytes / (1024 * 1024)) MiB" : "\(bytes / 1024) KiB"
    }
}

extension RunRecord.DeviceInfo {
    /// The hardware model from `uname`, such as `iPad17,1`. The simulator
    /// reports its host's architecture instead.
    static func hardwareModel() -> String {
        var info = utsname()
        guard uname(&info) == 0 else { return "Unknown" }
        return withUnsafeBytes(of: info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
