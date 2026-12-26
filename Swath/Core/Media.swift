import Foundation

/// One photo or video, reduced to what the grouping logic needs.
struct MediaItem: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable { case photo, video }

    let id: String
    var created: Date?
    var modified: Date?
    var kind: Kind = .photo
    var isScreenshot = false
    var isFavorite = false
    var width = 0
    var height = 0
    var duration: TimeInterval = 0
    /// Size of the originals. 0 means iOS did not report one.
    var bytes: Int64 = 0

    var pixels: Int { max(width, 0) * max(height, 0) }
}

/// What the analyzer measured for one photo. Never contains the photo itself.
struct Signature: Codable, Sendable {
    /// 64-bit difference hash.
    var hash: UInt64
    /// Edge energy in the sharpest part of the frame. nil when only a low-resolution preview was on the phone.
    var sharpness: Float?
    /// Apple Vision feature print. Empty when Vision could not make one.
    var print: [Float]
    /// 8×8 RGB mosaic, the fallback when there is no feature print.
    var mosaic: [UInt8]
    /// 0…1, from Vision's face capture quality. nil when there is no face.
    var face: Float?
}

struct PhotoGroup: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable { case duplicate, similar }

    var id: String
    var kind: Kind
    var items: [MediaItem]
    var bestID: String

    /// What Swath suggests removing: everything but the best shot, and never a favorite.
    var suggestedIDs: [String] {
        items.filter { $0.id != bestID && !$0.isFavorite }.map(\.id)
    }
    var suggestedBytes: Int64 {
        items.filter { $0.id != bestID && !$0.isFavorite }.reduce(0) { $0 + $1.bytes }
    }
}

struct LibraryReport: Equatable, Sendable {
    var items: [MediaItem] = []
    var duplicates: [PhotoGroup] = []
    var similar: [PhotoGroup] = []
    var blurryIDs: [String] = []

    static let largeVideoBytes: Int64 = 20_000_000

    var photos: [MediaItem] { items.filter { $0.kind == .photo && !$0.isScreenshot } }
    var screenshots: [MediaItem] { items.filter { $0.kind == .photo && $0.isScreenshot } }
    var videos: [MediaItem] { items.filter { $0.kind == .video }.sorted { $0.bytes > $1.bytes } }
    var largeVideos: [MediaItem] { videos.filter { $0.bytes >= Self.largeVideoBytes } }
    var blurry: [MediaItem] {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return blurryIDs.compactMap { byID[$0] }
    }

    /// Bytes behind Swath's own suggestions. Screenshots, blurry shots and videos are a matter of taste, so they
    /// are never counted as "you can free this much".
    var suggestedBytes: Int64 {
        var seen = Set<String>()
        var total: Int64 = 0
        for group in duplicates + similar {
            let suggested = Set(group.suggestedIDs)
            for item in group.items where suggested.contains(item.id) && seen.insert(item.id).inserted { total += item.bytes }
        }
        return total
    }

    func bytes(of ids: Set<String>) -> Int64 { items.reduce(0) { ids.contains($1.id) ? $0 + $1.bytes : $0 } }

    /// The report after some items are gone. A group left with one photo is no longer a group.
    func removing(_ ids: Set<String>) -> LibraryReport {
        guard !ids.isEmpty else { return self }
        func prune(_ groups: [PhotoGroup]) -> [PhotoGroup] {
            groups.compactMap { group in
                var group = group
                group.items.removeAll { ids.contains($0.id) }
                guard group.items.count > 1 else { return nil }
                if ids.contains(group.bestID) { group.bestID = BestShot.fallback(group.items).id }
                return group
            }
        }
        var copy = self
        copy.items.removeAll { ids.contains($0.id) }
        copy.duplicates = prune(duplicates)
        copy.similar = prune(similar)
        copy.blurryIDs.removeAll { ids.contains($0) }
        return copy
    }
}
