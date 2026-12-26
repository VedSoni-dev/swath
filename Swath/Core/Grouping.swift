// Portions adapted from Sift (https://github.com/ModernAmusements/sift), MIT License,
// Copyright (c) 2026 Sift contributors. See THIRD_PARTY_NOTICES.md.
import Foundation

struct UnionFind {
    private var parent: [Int]
    private var rank: [Int]

    init(count: Int) {
        parent = Array(0..<count)
        rank = Array(repeating: 0, count: count)
    }

    mutating func find(_ value: Int) -> Int {
        var value = value
        while parent[value] != value {
            parent[value] = parent[parent[value]]
            value = parent[value]
        }
        return value
    }

    mutating func union(_ a: Int, _ b: Int) {
        let a = find(a), b = find(b)
        guard a != b else { return }
        if rank[a] < rank[b] { parent[a] = b } else {
            parent[b] = a
            if rank[a] == rank[b] { rank[a] += 1 }
        }
    }

    /// Sets with two or more members, in index order.
    mutating func groups() -> [[Int]] {
        var sets: [Int: [Int]] = [:]
        for index in parent.indices { sets[find(index), default: []].append(index) }
        return sets.values.filter { $0.count > 1 }.sorted { $0[0] < $1[0] }
    }
}

/// How alike photos must be, set from measurements on the sample library (Tests/RealImageTests): retakes of one scene
/// measure 0.14…0.48, different scenes 0.73 and up; clearly blurred photos score under 3, the softest good one 10.8.
/// One choice in Settings moves `similar`; `duplicate` is fixed and strict.
struct Thresholds: Equatable, Sendable {
    /// Largest feature-print distance for "the same picture".
    var duplicate: Float = 0.12
    /// Largest feature-print distance for "the same moment".
    var similar: Float = 0.52
    /// Below this edge energy a photo is called blurry.
    var blur: Float = 6
    /// Photos further apart in time than this are never "similar".
    var window: TimeInterval = 10 * 60

    enum Level: String, CaseIterable, Identifiable, Sendable {
        case strict, balanced, loose
        var id: String { rawValue }
    }
    static func level(_ level: Level) -> Thresholds {
        var t = Thresholds()
        switch level {
        case .strict: t.similar = 0.36; t.blur = 4
        case .balanced: break
        case .loose: t.similar = 0.62; t.blur = 9
        }
        return t
    }
}

enum Grouping {
    static func hamming(_ a: UInt64, _ b: UInt64) -> Int { (a ^ b).nonzeroBitCount }

    /// Euclidean distance between two feature prints, or nil when they cannot be compared.
    static func distance(_ a: [Float], _ b: [Float]) -> Float? {
        guard !a.isEmpty, a.count == b.count else { return nil }
        var sum: Float = 0
        for i in a.indices { let d = a[i] - b[i]; sum += d * d }
        return sum.squareRoot()
    }

    /// Mean RGB difference across the mosaic, 0…1.
    static func mosaicDistance(_ a: [UInt8], _ b: [UInt8]) -> Float {
        guard !a.isEmpty, a.count == b.count else { return 1 }
        var total = 0
        for i in a.indices { total += abs(Int(a[i]) - Int(b[i])) }
        return Float(total) / Float(a.count * 255)
    }

    /// The same picture, possibly saved again at another size. Both the hash and the content must agree: a dark frame
    /// and another dark frame can share a hash.
    static func isDuplicate(_ a: Signature, _ b: Signature, _ t: Thresholds) -> Bool {
        guard hamming(a.hash, b.hash) <= 3, mosaicDistance(a.mosaic, b.mosaic) <= 0.02 else { return false }
        if let d = distance(a.print, b.print) { return d <= t.duplicate }
        return a.hash == b.hash && mosaicDistance(a.mosaic, b.mosaic) <= 0.008
    }

    static func isSimilar(_ a: Signature, _ b: Signature, _ t: Thresholds) -> Bool {
        if let d = distance(a.print, b.print) { return d <= t.similar }
        return mosaicDistance(a.mosaic, b.mosaic) <= t.similar * 0.12
    }

    static func duplicates(_ items: [MediaItem], _ signatures: [String: Signature], _ t: Thresholds = .init()) -> [PhotoGroup] {
        let pool = items.filter { $0.kind == .photo && $0.width > 0 && $0.height > 0 && signatures[$0.id] != nil }.sorted(by: byDate)
        let sigs = pool.map { signatures[$0.id]! }
        // Copies keep their shape, so only photos with nearly the same aspect ratio are compared.
        var buckets: [Int: [Int]] = [:]
        for (i, item) in pool.enumerated() {
            buckets[Int((Double(item.width) / Double(item.height) * 50).rounded()), default: []].append(i)
        }
        var sets = UnionFind(count: pool.count)
        for (key, members) in buckets {
            let neighbours = members + (buckets[key + 1] ?? [])
            for x in members.indices {
                let i = members[x]
                for y in (x + 1)..<max(neighbours.count, x + 1) {
                    let j = neighbours[y]
                    if isDuplicate(sigs[i], sigs[j], t) { sets.union(i, j) }
                }
            }
        }
        return sets.groups().map { make(.duplicate, $0.map { pool[$0] }, signatures) }.sorted { $0.suggestedBytes > $1.suggestedBytes }
    }

    /// Bursts and retakes. Photos are walked in time order; one joins a group only when it matches at least half of the
    /// group, so a slow pan cannot chain unrelated photos together.
    static func similar(_ items: [MediaItem], _ signatures: [String: Signature], _ t: Thresholds = .init(),
                        excluding excluded: Set<String> = []) -> [PhotoGroup] {
        let pool = items.filter {
            $0.kind == .photo && !$0.isScreenshot && $0.created != nil && !excluded.contains($0.id) && signatures[$0.id] != nil
        }.sorted(by: byDate)
        var open: [[MediaItem]] = []
        var closed: [[MediaItem]] = []
        for item in pool {
            let date = item.created!, sig = signatures[item.id]!
            open.removeAll { group in
                guard date.timeIntervalSince(group.last!.created!) > t.window else { return false }
                closed.append(group)
                return true
            }
            var best: (index: Int, share: Double)?
            for (index, group) in open.enumerated() {
                let matches = group.filter { isSimilar(signatures[$0.id]!, sig, t) }.count
                let share = Double(matches) / Double(group.count)
                if share >= 0.5, share > (best?.share ?? 0) { best = (index, share) }
            }
            if let best { open[best.index].append(item) } else { open.append([item]) }
        }
        return (closed + open).filter { $0.count > 1 }.map { make(.similar, $0, signatures) }
            .sorted { ($0.items[0].created ?? .distantPast) > ($1.items[0].created ?? .distantPast) }
    }

    /// Photos whose sharpest area is still soft, softest first. Photos with no usable preview are left out, not guessed at.
    static func blurry(_ items: [MediaItem], _ signatures: [String: Signature], _ t: Thresholds = .init()) -> [String] {
        items.compactMap { item -> (String, Float)? in
            guard item.kind == .photo, !item.isScreenshot, let s = signatures[item.id]?.sharpness, s < t.blur else { return nil }
            return (item.id, s)
        }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    static func report(_ items: [MediaItem], _ signatures: [String: Signature], _ t: Thresholds = .init()) -> LibraryReport {
        let duplicates = duplicates(items, signatures, t)
        let taken = Set(duplicates.flatMap { $0.items.map(\.id) })
        return LibraryReport(items: items, duplicates: duplicates,
                             similar: similar(items, signatures, t, excluding: taken),
                             blurryIDs: blurry(items, signatures, t))
    }

    private static func make(_ kind: PhotoGroup.Kind, _ items: [MediaItem], _ signatures: [String: Signature]) -> PhotoGroup {
        let best = kind == .duplicate ? BestShot.ofDuplicates(items) : BestShot.ofSimilar(items, signatures)
        return PhotoGroup(id: "\(kind.rawValue)-\(items[0].id)", kind: kind, items: items, bestID: best.id)
    }

    private static func byDate(_ a: MediaItem, _ b: MediaItem) -> Bool {
        let x = a.created ?? .distantPast, y = b.created ?? .distantPast
        return x == y ? a.id < b.id : x < y
    }
}

enum BestShot {
    /// Copies of one picture: a favorite, then the most pixels, then the largest file, then the oldest.
    static func ofDuplicates(_ items: [MediaItem]) -> MediaItem {
        items.max { a, b in
            if a.isFavorite != b.isFavorite { return b.isFavorite }
            if a.pixels != b.pixels { return a.pixels < b.pixels }
            if a.bytes != b.bytes { return a.bytes < b.bytes }
            return (a.created ?? .distantFuture) > (b.created ?? .distantFuture)
        }!
    }

    /// Retakes: a favorite always wins. Then sharpness and faces, measured against the rest of the group, with resolution as a tie-break.
    static func ofSimilar(_ items: [MediaItem], _ signatures: [String: Signature]) -> MediaItem {
        let topSharpness = max(items.compactMap { signatures[$0.id]?.sharpness }.max() ?? 0, 0.001)
        let topPixels = max(items.map(\.pixels).max() ?? 0, 1)
        func score(_ item: MediaItem) -> Float {
            let s = signatures[item.id]
            return (item.isFavorite ? 100 : 0) + (s?.sharpness ?? 0) / topSharpness + (s?.face ?? 0) * 1.5
                + 0.4 * Float(item.pixels) / Float(topPixels)
        }
        return items.max { score($0) < score($1) }!
    }

    static func fallback(_ items: [MediaItem]) -> MediaItem { ofDuplicates(items) }
}
