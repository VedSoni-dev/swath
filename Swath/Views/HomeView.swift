import SwiftUI

enum Pile: String, Hashable { case duplicates, similar, screenshots, blurry, videos }

struct HomeView: View {
    @Environment(Library.self) private var library
    @State var path: [Pile] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section { StorageCard() }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                switch library.phase {
                case .idle: start
                case .ready: results
                default: ScanProgress()
                }
            }
            .meadow()
            .navigationTitle("Swath")
            .toolbar {
                if library.hasResults { Button("Look again", systemImage: "arrow.clockwise") { library.scan() } }
            }
            .navigationDestination(for: Pile.self) { pile in
                switch pile {
                case .duplicates: GroupsView(kind: .duplicate)
                case .similar: GroupsView(kind: .similar)
                case .screenshots: GridView(pile: .screenshots)
                case .blurry: GridView(pile: .blurry)
                case .videos: VideosView()
                }
            }
        }
    }

    private var start: some View {
        Section {
            if library.access == .denied { AccessOff(what: "Photos") } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("See what's taking up room").font(.title3.bold())
                    Text("Swath looks through your photos and videos on this iPhone and sorts out copies, retakes and blurry shots. Nothing is removed until you say so.")
                        .foregroundStyle(.secondary)
                    Button("Look through my photos") { library.scan() }.buttonStyle(.main).accessibilityIdentifier("scan")
                }
                .padding(.vertical, 8)
            }
        }
    }

    @ViewBuilder private var results: some View {
        let r = library.report
        if library.access == .limited {
            Section {
                Label("Swath can only see the photos you picked. Allow all photos in Settings to look through everything.", systemImage: "photo.badge.exclamationmark")
                    .font(.subheadline)
                SettingsLink()
            }
        }
        if r.items.isEmpty {
            ContentUnavailableView("No photos yet", systemImage: "photo.on.rectangle", description: Text("There is nothing here to clean up."))
        } else {
            Section {
                row(.duplicates, "Copies", r.duplicates.flatMap(\.items), r.duplicates.isEmpty ? "None found" : Format.count(r.duplicates.count, "picture saved more than once", "pictures saved more than once"),
                    r.duplicates.reduce(0) { $0 + $1.suggestedBytes })
                row(.similar, "Retakes", r.similar.flatMap(\.items), r.similar.isEmpty ? "None found" : Format.count(r.similar.count, "moment with extra shots", "moments with extra shots"),
                    r.similar.reduce(0) { $0 + $1.suggestedBytes })
            } header: { Text("Suggested") } footer: {
                if r.suggestedBytes > 0 { Text("Up to \(Format.total(r.suggestedBytes)) if you keep the best of each.") }
            }
            Section("Worth a look") {
                row(.blurry, "Blurry", r.blurry, count(r.blurry, "photo", "photos"), r.blurry.reduce(0) { $0 + $1.bytes })
                row(.screenshots, "Screenshots", r.screenshots, count(r.screenshots, "screenshot", "screenshots"), r.screenshots.reduce(0) { $0 + $1.bytes })
                row(.videos, "Videos", r.videos, count(r.videos, "video", "videos"), r.videos.reduce(0) { $0 + $1.bytes })
            }
            Section { NavigationLink { LimitsView() } label: { Label("What no app can clear", systemImage: "hand.raised") } }
        }
    }

    private func count(_ items: [MediaItem], _ one: String, _ many: String) -> String { items.isEmpty ? "None found" : Format.count(items.count, one, many) }

    private func row(_ pile: Pile, _ title: String, _ items: [MediaItem], _ detail: String, _ bytes: Int64) -> some View {
        NavigationLink(value: pile) {
            HStack(spacing: 14) {
                Stack(items: Array(items.prefix(3)), symbol: symbol(pile))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if bytes > 0 { Text(Format.total(bytes)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit() }
            }
            .padding(.vertical, 4)
        }
        .disabled(items.isEmpty)
        .accessibilityIdentifier("pile-\(pile.rawValue)")
    }

    private func symbol(_ pile: Pile) -> String {
        switch pile {
        case .duplicates: "square.on.square"
        case .similar: "square.stack.3d.down.right"
        case .screenshots: "iphone"
        case .blurry: "drop.halffull"
        case .videos: "video"
        }
    }
}

/// The person's own pictures, fanned like prints on a table.
private struct Stack: View {
    let items: [MediaItem]
    let symbol: String
    var body: some View {
        ZStack {
            if items.isEmpty {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.quaternary).frame(width: 44, height: 44)
                    .overlay { Image(systemName: symbol).foregroundStyle(.secondary) }
            }
            ForEach(Array(items.enumerated().reversed()), id: \.element.id) { index, item in
                Thumb(item: item, pixels: 160).frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 1.5) }
                    .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
                    .rotationEffect(.degrees(Double(index) * 7)).offset(x: CGFloat(index) * 5)
            }
        }
        .frame(width: 58, height: 52, alignment: .leading)
        .accessibilityHidden(true)
    }
}

struct StorageCard: View {
    @Environment(Library.self) private var library

    var body: some View {
        let disk = library.disk, r = library.report
        let photos = min(r.items.filter { $0.kind == .photo }.reduce(0) { $0 + $1.bytes }, disk.used)
        let videos = min(r.videos.reduce(0) { $0 + $1.bytes }, disk.used - photos)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.total(disk.free)).font(.system(.largeTitle, weight: .bold)).monospacedDigit()
                Text("free of \(Format.total(disk.total))").foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                let part = { (bytes: Int64) -> CGFloat in disk.total > 0 ? geo.size.width * CGFloat(Double(bytes) / Double(disk.total)) : 0 }
                HStack(spacing: 2) {
                    if photos > 0 { Rectangle().fill(Theme.meadow).frame(width: max(part(photos), 3)) }
                    if videos > 0 { Rectangle().fill(Theme.sprout).frame(width: max(part(videos), 3)) }
                    Rectangle().fill(Color(.systemGray2)).frame(width: max(part(disk.used - photos - videos), 3))
                    ZStack { Rectangle().fill(.quaternary); Stripes(width: 5).fill(.quaternary) }.clipped()
                }
            }
            .frame(height: 16).clipShape(Capsule())
            if library.hasResults, photos + videos > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) { legend(photos, videos, disk.used) }
                    VStack(alignment: .leading, spacing: 6) { legend(photos, videos, disk.used) }
                }
            }
        }
        .padding(.horizontal, 4).padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func legend(_ photos: Int64, _ videos: Int64, _ used: Int64) -> some View {
        key(Theme.meadow, "Photos", photos)
        key(Theme.sprout, "Videos", videos)
        key(Color(.systemGray2), "Everything else", used - photos - videos)
    }
    private func key(_ color: Color, _ name: String, _ bytes: Int64) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9).padding(.top, 4)
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                Text(Format.total(bytes)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .font(.caption).lineLimit(1).fixedSize()
    }
}

private struct ScanProgress: View {
    @Environment(Library.self) private var library
    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.headline)
                ProgressView(value: fraction).tint(Theme.meadow)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                Button("Stop", role: .cancel) { library.cancelScan() }
            }
            .padding(.vertical, 8)
        }
    }
    private var title: String {
        switch library.phase {
        case .reading: "Reading your library"
        case .looking: "Looking at each photo"
        default: "Sorting"
        }
    }
    private var detail: String {
        if case let .looking(done, total) = library.phase { return "\(done.formatted()) of \(total.formatted()). The first time is the slowest." }
        return "Everything stays on this iPhone."
    }
    private var fraction: Double {
        switch library.phase {
        case .reading(let f): f * 0.15
        case let .looking(done, total): 0.15 + 0.8 * (total > 0 ? Double(done) / Double(total) : 1)
        default: 0.97
        }
    }
}

struct AccessOff: View {
    let what: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(what) access is off").font(.headline)
            Text("Turn it on for Swath in Settings. It is only used on this iPhone.").foregroundStyle(.secondary)
            SettingsLink()
        }
        .padding(.vertical, 6)
    }
}

struct SettingsLink: View {
    @Environment(\.openURL) private var openURL
    var body: some View { Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) } }
}
