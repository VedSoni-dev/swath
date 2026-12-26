// dHash, mosaic and the feature-print fallback adapted from Sift (https://github.com/ModernAmusements/sift),
// MIT License, Copyright (c) 2026 Sift contributors. The tiled sharpness measure is new.
import CoreGraphics
import Foundation
import Vision

enum Analyzer {
    /// - Parameter isFull: false when `image` is only a low-resolution preview. Such a photo gets no sharpness, so it can
    ///   never be called blurry just because the original is in iCloud.
    static func signature(_ image: CGImage, isFull: Bool) -> Signature {
        let (print, face) = vision(image, faces: isFull)
        return Signature(hash: hash(image), sharpness: isFull ? sharpness(image) : nil, print: print, mosaic: mosaic(image), face: face)
    }

    /// Difference hash: 9×8 gray, one bit for each horizontal neighbour.
    static func hash(_ image: CGImage) -> UInt64 {
        guard let p = gray(image, 9, 8) else { return 0 }
        var hash: UInt64 = 0
        for y in 0..<8 { for x in 0..<8 where p[y * 9 + x] > p[y * 9 + x + 1] { hash |= 1 << UInt64(y * 8 + x) } }
        return hash
    }

    /// Mean edge strength in the sharpest tiles of a 6×6 grid, at a fixed 384 px long side. Looking at tiles instead of
    /// the whole frame keeps a sharp face on a soft background, or one gull in an empty sky, from being called blurry.
    static func sharpness(_ image: CGImage) -> Float {
        let scale = 384 / Double(max(image.width, image.height, 1))
        let w = max(Int(Double(image.width) * scale), 24), h = max(Int(Double(image.height) * scale), 24)
        guard let p = gray(image, w, h) else { return 0 }
        var tiles: [Float] = []
        for ty in 0..<6 { for tx in 0..<6 {
            var sum = 0, n = 0
            for y in max(ty * h / 6, 1)..<min((ty + 1) * h / 6, h - 1) {
                for x in max(tx * w / 6, 1)..<min((tx + 1) * w / 6, w - 1) {
                    let i = y * w + x
                    sum += abs(4 * Int(p[i]) - Int(p[i - 1]) - Int(p[i + 1]) - Int(p[i - w]) - Int(p[i + w]))
                    n += 1
                }
            }
            tiles.append(n > 0 ? Float(sum) / Float(n) : 0)
        } }
        tiles.sort(by: >)
        return (tiles[0] + tiles[1] + tiles[2]) / 3
    }

    static func mosaic(_ image: CGImage) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 8 * 8 * 4)
        out.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            context?.interpolationQuality = .high
            context?.draw(image, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        return out.enumerated().filter { $0.offset % 4 != 3 }.map(\.element)
    }

    private static func vision(_ image: CGImage, faces: Bool) -> ([Float], Float?) {
        let print = VNGenerateImageFeaturePrintRequest()
        print.imageCropAndScaleOption = .scaleFill
        let face = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: image)
        try? handler.perform([print])
        if faces { try? handler.perform([face]) }
        var values: [Float] = []
        if let result = print.results?.first, result.elementType == .float {
            values = result.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        }
        return (values, face.results?.compactMap(\.faceCaptureQuality).max())
    }

    private static func gray(_ image: CGImage, _ w: Int, _ h: Int) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: w * h)
        let ok = out.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? out : nil
    }
}

/// Remembers measurements between scans, keyed by photo and edit date. Lives in Caches; iOS may clear it at any time.
actor SignatureCache {
    private struct Entry: Codable { var modified: Date?; var signature: Signature }
    private var entries: [String: Entry] = [:]
    private let url: URL?

    init(url: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("signatures-v1.plist")) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url), let saved = try? PropertyListDecoder().decode([String: Entry].self, from: data) { entries = saved }
    }

    func signature(for item: MediaItem) -> Signature? {
        guard let entry = entries[item.id], entry.modified == item.modified else { return nil }
        // A low-resolution measurement is retried: the original may have been downloaded since.
        return entry.signature.sharpness == nil ? nil : entry.signature
    }
    func store(_ signature: Signature, for item: MediaItem) { entries[item.id] = Entry(modified: item.modified, signature: signature) }
    func save(keeping ids: Set<String>) {
        entries = entries.filter { ids.contains($0.key) }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        if let url, let data = try? encoder.encode(entries) { try? data.write(to: url, options: .atomic) }
    }
}
