import AVKit
import SwiftUI

struct VideosView: View {
    @Environment(Library.self) private var library
    @State private var picked = Set<String>()
    @State private var picking = false
    @State private var reviewing = false

    private var items: [MediaItem] { library.report.videos.filter { picked.contains($0.id) } }

    var body: some View {
        List {
            Section {
                ForEach(library.report.videos) { video in
                    if picking {
                        Button { picked.formSymmetricDifference([video.id]) } label: {
                            HStack {
                                Image(systemName: picked.contains(video.id) ? "checkmark.circle.fill" : "circle").font(.title2)
                                    .foregroundStyle(picked.contains(video.id) ? AnyShapeStyle(Theme.removing) : AnyShapeStyle(.tertiary))
                                VideoRow(video: video)
                            }
                        }
                        .tint(.primary).accessibilityAddTraits(picked.contains(video.id) ? .isSelected : [])
                    } else {
                        NavigationLink { ShrinkView(video: video) } label: { VideoRow(video: video) }.accessibilityIdentifier("video")
                    }
                }
            } footer: { Text(picking ? "Pick the ones you don't need." : "Largest first. Open one to make it smaller without losing it.") }
        }
        .meadow()
        .overlay { if library.report.videos.isEmpty { ContentUnavailableView("No videos", systemImage: "video") } }
        .navigationTitle("Videos")
        .toolbar { Button(picking ? "Done" : "Pick") { withAnimation { picking.toggle(); picked = [] } } }
        .safeAreaInset(edge: .bottom) { if !items.isEmpty { PickBar(items: items) { reviewing = true } } }
        .animation(.snappy, value: items.isEmpty)
        .sensoryFeedback(.selection, trigger: picked)
        .sheet(isPresented: $reviewing) { ReviewSheet(items: items, onKeep: { picked.remove($0.id) }, onMoved: { picked.subtract($0) }) }
    }
}

private struct VideoRow: View {
    let video: MediaItem
    var body: some View {
        HStack(spacing: 14) {
            Thumb(item: video, pixels: 240).frame(width: 84, height: 60).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Format.bytes(video.bytes)).font(.headline).monospacedDigit()
                Text("\(Format.duration(video.duration)), \(min(video.width, video.height))p").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                if let date = video.created { Text(date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Makes a smaller copy, shows the real result, and only then offers to replace the original.
struct ShrinkView: View {
    let video: MediaItem
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var quality = VideoQuality.hd
    @State private var stage = Stage.choosing
    @State private var job: Task<Void, Never>?
    @State private var player: AVPlayer?
    @State private var note: String?

    enum Stage: Equatable { case choosing, fetching(Double), working(Double), made(URL, Shrink), saving, finished(kept: Bool, saved: Int64) }

    var body: some View {
        List {
            Section {
                ZStack {
                    if let player { VideoPlayer(player: player) } else {
                        Thumb(item: video, pixels: 1000)
                        Button { play() } label: { Image(systemName: "play.fill").font(.title).foregroundStyle(.white).padding(20).background(.ultraThinMaterial, in: Circle()) }
                            .buttonStyle(.plain).accessibilityLabel("Play")
                    }
                }
                .frame(height: 220).clipped()
            }
            .listRowInsets(EdgeInsets())
            content
        }
        .meadow()
        .navigationTitle("Make it smaller").navigationBarTitleDisplayMode(.inline)
        .onDisappear { job?.cancel(); player?.pause(); discard() }
        .sensoryFeedback(.success, trigger: stage) { _, now in if case .made = now { true } else { false } }
    }

    @ViewBuilder private var content: some View {
        switch stage {
        case .choosing:
            Section("\(Format.bytes(video.bytes)) now") {
                Picker("Quality", selection: $quality) {
                    ForEach(VideoQuality.allCases) { q in
                        VStack(alignment: .leading, spacing: 2) { Text(q.title); Text(q.detail).font(.subheadline).foregroundStyle(.secondary) }.tag(q)
                    }
                }
                .pickerStyle(.inline).labelsHidden()
            }
            Section {
                if let note { Label(note, systemImage: "info.circle").font(.subheadline) }
                Button("Make a smaller copy") { start() }.buttonStyle(.main).accessibilityIdentifier("shrink")
            } footer: { Text("Your video isn't touched. You'll see the new size before anything is saved. If the original is in iCloud, your iPhone downloads it first.") }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)).listRowSeparator(.hidden)
        case .fetching(let f): progress("Getting the original from iCloud", f)
        case .working(let f): progress("Making a smaller copy", f)
        case .saving: progress("Saving", nil)
        case let .made(url, result):
            Section {
                bar("Now", result.before, of: result.before, .init(.systemGray2))
                bar("Smaller copy", result.after, of: result.before, Theme.meadow)
                Button("Play the copy", systemImage: "play.circle") { player = AVPlayer(url: url); player?.play() }
            } header: { Text("Saves \(Format.total(result.saved))").accessibilityIdentifier("made") }
            Section {
                Button("Save it and remove the original") { save(url, result, removing: true) }.buttonStyle(.main).accessibilityIdentifier("replace")
                Button("Save it, keep both") { save(url, result, removing: false) }.frame(maxWidth: .infinity)
                Button("Throw the copy away", role: .destructive) { discard(); stage = .choosing }.frame(maxWidth: .infinity)
            } footer: { Text("The copy keeps the date, place, favorite and albums. Edits you could undo in Photos and slow-motion controls stay with the original.") }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
        case let .finished(kept, saved):
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(Theme.meadow)
                    Text(kept ? "Both versions are in Photos" : "\(Format.total(saved)) set to clear").font(.title3.bold()).accessibilityIdentifier("finished")
                    Text(kept ? "Remove the original later to get the space back." : "The original is in Recently Deleted for up to 30 days. The smaller copy is in your library.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button("Done") { dismiss(); library.scan() }.buttonStyle(.main).padding(.top, 6)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
        }
    }

    private func progress(_ title: String, _ value: Double?) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                if let value { ProgressView(value: min(max(value, 0), 1)) } else { ProgressView() }
                if value != nil { Button("Stop") { job?.cancel(); stage = .choosing } }
            }
            .padding(.vertical, 8)
        }
    }

    private func bar(_ name: String, _ bytes: Int64, of full: Int64, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(name); Spacer(); Text(Format.total(bytes)).monospacedDigit().foregroundStyle(.secondary) }
            GeometryReader { geo in Capsule().fill(color).frame(width: max(geo.size.width * CGFloat(Double(bytes) / Double(max(full, 1))), 6)) }.frame(height: 8)
        }
        .padding(.vertical, 4).accessibilityElement(children: .combine)
    }

    private func play() {
        Task { if let asset = try? await library.photos.video(video.id, progress: { _ in }) { player = AVPlayer(playerItem: AVPlayerItem(asset: asset)); player?.play() } }
    }

    private func start() {
        note = nil
        player?.pause(); player = nil
        stage = .fetching(0)
        job = Task {
            do {
                let asset = try await library.photos.video(video.id) { f in Task { @MainActor in if case .fetching = stage { stage = .fetching(f) } } }
                try Task.checkCancellation()
                stage = .working(0)
                let url = try await VideoShrinker.shrink(asset, quality: quality) { f in Task { @MainActor in if case .working = stage { stage = .working(f) } } }
                // Prefer the measured size of the real file; PhotoKit may not report one.
                let before = video.bytes > 0 ? video.bytes : (asset as? AVURLAsset).map { VideoShrinker.size($0.url) } ?? 0
                let result = Shrink(before: before, after: VideoShrinker.size(url))
                if result.isWorthIt, !Task.isCancelled { stage = .made(url, result) } else {
                    try? FileManager.default.removeItem(at: url)
                    if !Task.isCancelled { note = "This video is already efficient. A copy at this quality wouldn't save enough to be worth it."; stage = .choosing }
                }
            } catch is CancellationError { stage = .choosing } catch { note = error.localizedDescription; stage = .choosing }
        }
    }

    private func save(_ url: URL, _ result: Shrink, removing: Bool) {
        player?.pause(); player = nil
        stage = .saving
        Task {
            do {
                try await library.photos.saveCopy(url, of: video.id)
                try? FileManager.default.removeItem(at: url)
                // Only after the copy is safely in the library does iOS get asked about the original.
                let removed = removing ? await library.delete([video.id]) : false
                stage = .finished(kept: !removed, saved: result.saved)
            } catch { library.problem = error.localizedDescription; stage = .made(url, result) }
        }
    }

    private func discard() { if case let .made(url, _) = stage { try? FileManager.default.removeItem(at: url) }; player = nil }
}
