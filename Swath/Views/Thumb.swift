import SwiftUI

@MainActor
final class ThumbCache {
    static let shared = ThumbCache()
    private let cache = NSCache<NSString, UIImage>()
    private init() { cache.totalCostLimit = 150 << 20 }

    func cached(_ id: String, _ size: Int) -> UIImage? { cache.object(forKey: "\(size)-\(id)" as NSString) }
    func load(_ id: String, _ size: Int, from source: PhotoSource) async -> UIImage? {
        if let hit = cached(id, size) { return hit }
        guard let loaded = await source.image(id, maxPixel: CGFloat(size)) else { return nil }
        let image = UIImage(cgImage: loaded.image)
        let ready = await image.byPreparingForDisplay() ?? image
        cache.setObject(ready, forKey: "\(size)-\(id)" as NSString, cost: loaded.image.width * loaded.image.height * 4)
        return ready
    }
}

/// A photo or a video's first frame. Shows a quiet placeholder when the picture is only in iCloud.
struct Thumb: View {
    let item: MediaItem
    var pixels = 360
    var fill = true
    @Environment(Library.self) private var library
    @State private var image: UIImage?
    @State private var missing = false

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fill ? .fill : .fit).transition(.opacity)
            } else if missing {
                Image(systemName: "icloud").font(.title3).foregroundStyle(.secondary).accessibilityLabel("Stored in iCloud")
            }
        }
        .task(id: item.id) {
            if let hit = ThumbCache.shared.cached(item.id, pixels) { image = hit; return }
            let loaded = await ThumbCache.shared.load(item.id, pixels, from: library.photos)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.15)) { image = loaded; missing = loaded == nil }
        }
    }
}

/// A square cell that can be picked. Tap picks; touch and hold shows it large.
struct PickCell: View {
    let item: MediaItem
    let picked: Bool
    var best = false
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay { Thumb(item: item) }
                .clipped()
                .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom).frame(height: 44) }
                .overlay { if picked { Color.black.opacity(0.28) } }
                .overlay(alignment: .topLeading) {
                    if best {
                        Label("Best", systemImage: "star.fill")
                            .font(.caption2.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 4)
                            .background(Theme.meadow, in: Capsule()).padding(6)
                    } else if item.isFavorite {
                        Image(systemName: "heart.fill").font(.caption).foregroundStyle(.white).shadow(radius: 2).padding(8)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, picked ? AnyShapeStyle(Theme.removing) : AnyShapeStyle(.white.opacity(0.85)))
                        .shadow(color: .black.opacity(0.35), radius: 2)
                        .padding(6)
                        .contentTransition(.symbolEffect(.replace))
                }
                .overlay(alignment: .bottomLeading) {
                    Text(item.kind == .video ? Format.duration(item.duration) : Format.bytes(item.bytes))
                        .font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.7), radius: 2).padding(7)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu { Button(picked ? "Keep" : "Pick to remove", systemImage: picked ? "checkmark" : "trash", action: tap) } preview: {
            Thumb(item: item, pixels: 1200, fill: false)
                .frame(width: 340, height: 340 * CGFloat(max(item.height, 1)) / CGFloat(max(item.width, 1)))
        }
        .accessibilityLabel(label)
        .accessibilityValue(picked ? "Picked to remove" : "Keeping")
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("cell")
    }

    private var label: String {
        var parts = [item.kind == .video ? "Video" : item.isScreenshot ? "Screenshot" : "Photo"]
        if let date = item.created { parts.append(date.formatted(date: .abbreviated, time: .shortened)) }
        parts.append(Format.bytes(item.bytes))
        if best { parts.append("suggested best shot") }
        if item.isFavorite { parts.append("favorite") }
        return parts.joined(separator: ", ")
    }
}
