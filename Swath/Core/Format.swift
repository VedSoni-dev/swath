import Foundation

enum Format {
    static func bytes(_ value: Int64) -> String {
        value <= 0 ? "Size unknown" : ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
    static func total(_ value: Int64) -> String { ByteCountFormatter.string(fromByteCount: max(value, 0), countStyle: .file) }
    static func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n.formatted()) \(n == 1 ? one : many)" }
    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded()).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}

/// The result of making a smaller copy of a video.
struct Shrink: Equatable, Sendable {
    let before: Int64
    let after: Int64
    var saved: Int64 { max(before - after, 0) }
    /// A copy that saves less than a tenth is not worth a second generation of quality loss.
    var isWorthIt: Bool { before > 0 && after > 0 && Double(after) <= Double(before) * 0.9 }
}
