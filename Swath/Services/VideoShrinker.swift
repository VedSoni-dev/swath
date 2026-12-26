import AVFoundation
import Foundation

enum VideoQuality: String, CaseIterable, Identifiable, Sendable {
    case same, hd, small
    var id: String { rawValue }
    var title: String {
        switch self {
        case .same: "Keep the resolution"
        case .hd: "1080p"
        case .small: "720p"
        }
    }
    var detail: String {
        switch self {
        case .same: "Re-encodes with HEVC. Best for older, bulky videos."
        case .hd: "Sharp on any phone. Good for 4K clips."
        case .small: "Smallest. Fine for sharing."
        }
    }
    var preset: String {
        switch self {
        case .same: AVAssetExportPresetHEVCHighestQuality
        case .hd: AVAssetExportPresetHEVC1920x1080
        case .small: AVAssetExportPreset1280x720
        }
    }
}

enum VideoShrinker {
    /// Writes a smaller copy to a temporary file and checks it before anyone relies on it. Changes nothing in the library.
    static func shrink(_ asset: AVAsset, quality: VideoQuality, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        guard await AVAssetExportSession.compatibility(ofExportPreset: quality.preset, with: asset, outputFileType: .mov),
              let session = AVAssetExportSession(asset: asset, presetName: quality.preset) else {
            throw SwathError(message: "This video can't be compressed at \(quality.title).")
        }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("smaller-\(UUID().uuidString).mov")
        session.outputURL = out
        session.outputFileType = .mov
        session.metadata = (try? await asset.load(.metadata)) ?? []
        let box = SessionBox(session)
        let ticker = Task { while !Task.isCancelled { progress(Double(box.session.progress)); try? await Task.sleep(for: .milliseconds(200)) } }
        defer { ticker.cancel() }
        await withTaskCancellationHandler { await box.session.export() } onCancel: { box.session.cancelExport() }
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: out)
            if session.status == .cancelled { throw CancellationError() }
            throw session.error ?? SwathError(message: "Compression stopped before it finished. Your video is unchanged.")
        }
        do { try await verify(out, against: asset) } catch { try? FileManager.default.removeItem(at: out); throw error }
        return out
    }

    /// The copy must have a picture, the same length, and sound if the original had sound.
    static func verify(_ copy: URL, against original: AVAsset) async throws {
        let made = AVURLAsset(url: copy)
        let (a, b) = (try await original.load(.duration).seconds, try await made.load(.duration).seconds)
        let hasPicture = try await !made.loadTracks(withMediaType: .video).isEmpty
        let hadSound = try await !original.loadTracks(withMediaType: .audio).isEmpty
        let hasSound = try await !made.loadTracks(withMediaType: .audio).isEmpty
        guard hasPicture, abs(a - b) < 0.5, hasSound || !hadSound else {
            throw SwathError(message: "The smaller copy did not match the original, so it was thrown away. Your video is unchanged.")
        }
    }

    static func size(_ url: URL) -> Int64 { Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }

    private final class SessionBox: @unchecked Sendable { let session: AVAssetExportSession; init(_ s: AVAssetExportSession) { session = s } }
}
