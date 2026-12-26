import SwiftUI

/// Copies and retakes: one block for each group, the best shot marked, the rest already picked.
struct GroupsView: View {
    let kind: PhotoGroup.Kind
    @Environment(Library.self) private var library
    @State private var picked = Set<String>()
    @State private var ready = false
    @State private var reviewing = false
    @State private var viewing: ViewerStart?

    private var groups: [PhotoGroup] { kind == .duplicate ? library.report.duplicates : library.report.similar }
    private var items: [MediaItem] { groups.flatMap(\.items).filter { picked.contains($0.id) } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                Text(kind == .duplicate ? "The largest version of each picture is kept." : "Swath marked the sharpest shot of each moment. Tap to change what goes.")
                    .foregroundStyle(.secondary)
                ForEach(groups) { group in block(group) }
            }
            .padding(16)
        }
        .overlay {
            if groups.isEmpty { ContentUnavailableView("All sorted", systemImage: "checkmark.circle", description: Text("Nothing left here.")) }
        }
        .navigationTitle(kind == .duplicate ? "Copies" : "Retakes")
        .toolbar {
            if !groups.isEmpty {
                Button(picked.isEmpty ? "Pick Suggested" : "Clear") { withAnimation(.snappy) { picked = picked.isEmpty ? suggested : [] } }
            }
        }
        .safeAreaInset(edge: .bottom) { if !items.isEmpty { PickBar(items: items) { reviewing = true } } }
        .animation(.snappy, value: items.isEmpty)
        .sensoryFeedback(.selection, trigger: picked)
        .onChange(of: library.hasResults, initial: true) { _, has in if has, !ready { picked = suggested; ready = true } }
        .sheet(isPresented: $reviewing) {
            ReviewSheet(items: items, groups: groups, onKeep: { picked.remove($0.id) }, onMoved: { picked.subtract($0) })
        }
        .fullScreenCover(item: $viewing) { start in ViewerView(items: start.items, current: start.id, picked: $picked) }
    }

    private var suggested: Set<String> { Set(groups.flatMap(\.suggestedIDs)) }

    private func block(_ group: PhotoGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.items.first?.created?.formatted(.dateTime.month(.abbreviated).day().year().hour().minute()) ?? "No date").font(.headline)
                Spacer()
                Button("Compare", systemImage: "arrow.up.left.and.arrow.down.right") { viewing = ViewerStart(id: group.bestID, items: group.items) }
                    .font(.subheadline).labelStyle(.titleOnly)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: group.items.count == 2 ? 2 : 3), spacing: 6) {
                ForEach(group.items) { item in
                    PickCell(item: item, picked: picked.contains(item.id), best: item.id == group.bestID) { picked.formSymmetricDifference([item.id]) }
                }
            }
        }
    }
}

/// Screenshots and blurry photos. Nothing is picked in advance: only the person knows which ones matter.
struct GridView: View {
    let pile: Pile
    @Environment(Library.self) private var library
    @State private var picked = Set<String>()
    @State private var reviewing = false

    private var all: [MediaItem] { pile == .screenshots ? library.report.screenshots : library.report.blurry }
    private var items: [MediaItem] { all.filter { picked.contains($0.id) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(pile == .screenshots ? "Newest first." : "Softest first. Some may be blurry on purpose, so none are picked for you.").foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], spacing: 6) {
                    ForEach(all) { item in PickCell(item: item, picked: picked.contains(item.id)) { picked.formSymmetricDifference([item.id]) } }
                }
            }
            .padding(16)
        }
        .overlay { if all.isEmpty { ContentUnavailableView("All sorted", systemImage: "checkmark.circle", description: Text("Nothing left here.")) } }
        .navigationTitle(pile == .screenshots ? "Screenshots" : "Blurry")
        .toolbar {
            if !all.isEmpty { Button(items.count == all.count ? "Clear" : "Pick All") { withAnimation(.snappy) { picked = items.count == all.count ? [] : Set(all.map(\.id)) } } }
        }
        .safeAreaInset(edge: .bottom) { if !items.isEmpty { PickBar(items: items) { reviewing = true } } }
        .animation(.snappy, value: items.isEmpty)
        .sensoryFeedback(.selection, trigger: picked)
        .sheet(isPresented: $reviewing) { ReviewSheet(items: items, onKeep: { picked.remove($0.id) }, onMoved: { picked.subtract($0) }) }
    }
}

struct ViewerStart: Identifiable { let id: String; let items: [MediaItem] }

/// Side to side at full size, to tell two near-identical shots apart.
struct ViewerView: View {
    let items: [MediaItem]
    @State var current: String
    @Binding var picked: Set<String>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TabView(selection: $current) {
                ForEach(items) { item in Thumb(item: item, pixels: 2000, fill: false).background(.black).tag(item.id) }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .background(.black).ignoresSafeArea(edges: .bottom)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    let going = picked.contains(current)
                    Button(going ? "Removing" : "Keeping", systemImage: going ? "trash.fill" : "checkmark.circle") { picked.formSymmetricDifference([current]) }
                        .labelStyle(.titleAndIcon).tint(going ? .red : .green)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: picked)
    }
}

/// Honest about the platform: what an iPhone app cannot do, and where to do it yourself.
struct LimitsView: View {
    var body: some View {
        List {
            Section {
                Text("iOS keeps every app in its own space. No cleaner on the App Store can do these, whatever its ads say. You can, for free.").foregroundStyle(.secondary)
            }
            Section("You can do these yourself") {
                item("App caches", "Settings, General, iPhone Storage. Pick an app, then Offload App: its data stays.", "square.stack.3d.up")
                item("Safari data", "Settings, Apps, Safari, Clear History and Website Data.", "safari")
                item("Messages attachments", "Settings, General, iPhone Storage, Messages, Review Large Attachments.", "message")
                item("System Data", "It shrinks on its own when iOS needs room. A restart sometimes helps.", "gearshape")
            }
            Section("Good to know") {
                item("Recently Deleted still takes space", "Photos stay there for up to 30 days. Empty the album in Photos to get the space back now.", "trash")
                item("With iCloud Photos", "Removing a photo here removes it on your other devices too. If Optimize iPhone Storage is on, the full-size file may already be off this phone, so you may get back less than the number shown.", "icloud")
                item("Speed, battery and viruses", "Deleting photos doesn't make an iPhone faster or safer. Swath only frees space.", "bolt.slash")
            }
        }
        .meadow().navigationTitle("What no app can clear").navigationBarTitleDisplayMode(.inline)
    }
    private func item(_ title: String, _ text: String, _ symbol: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 26).padding(.top, 2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 3).accessibilityElement(children: .combine)
    }
}
