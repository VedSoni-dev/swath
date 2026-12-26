import SwiftUI

/// Sits at the bottom of every picking screen. The only way forward is the review sheet.
struct PickBar: View {
    let items: [MediaItem]
    let review: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Format.count(items.count, "item", "items")).font(.headline)
                Text(Format.total(items.reduce(0) { $0 + $1.bytes })).font(.subheadline).foregroundStyle(.secondary)
            }
            .monospacedDigit().contentTransition(.numericText()).fixedSize()
            Button("Review", action: review).buttonStyle(.main).accessibilityIdentifier("review")
        }
        .padding(.leading, 22).padding([.trailing, .vertical], 10)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(.primary.opacity(0.08)) }
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .padding(.horizontal, 16).padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Last look before iOS asks. Everything here can still be put back.
struct ReviewSheet: View {
    @State var items: [MediaItem]
    /// Groups in play, to warn when every photo of one would go.
    var groups: [PhotoGroup] = []
    var onKeep: (MediaItem) -> Void = { _ in }
    var onMoved: (Set<String>) -> Void = { _ in }
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var working = false
    @State private var moved: (count: Int, bytes: Int64)?

    private var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }
    private var emptied: Int {
        let ids = Set(items.map(\.id))
        return groups.filter { $0.items.allSatisfy { ids.contains($0.id) } }.count
    }

    var body: some View {
        NavigationStack {
            Group { if let moved { done(moved) } else { list } }
                .toolbar {
                    if moved == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                }
        }
        .interactiveDismissDisabled(working)
        .sensoryFeedback(.success, trigger: moved != nil) { _, now in now }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Tap anything you'd rather keep.").foregroundStyle(.secondary)
                if emptied > 0 {
                    Label("This removes every photo in \(Format.count(emptied, "group", "groups")).", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.medium)).foregroundStyle(.orange)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 6)], spacing: 6) {
                    ForEach(items) { item in
                        PickCell(item: item, picked: true) { withAnimation(.snappy) { items.removeAll { $0.id == item.id } }; onKeep(item) }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("Remove \(Format.count(items.count, "item", "items"))?")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                Button {
                    working = true
                    Task {
                        let ids = Set(items.map(\.id)), amount = bytes
                        if await library.delete(ids) { withAnimation { moved = (ids.count, amount) }; onMoved(ids) }
                        working = false
                    }
                } label: { Text("Move to Recently Deleted") }
                    .buttonStyle(.main(Theme.removing)).disabled(items.isEmpty || working).accessibilityIdentifier("move")
                Text("\(Format.total(bytes)). iPhone asks you once more, and keeps them for up to 30 days in case you change your mind.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(16).background(.bar)
        }
    }

    private func done(_ moved: (count: Int, bytes: Int64)) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(Theme.meadow).accessibilityHidden(true)
            Text("\(Format.total(moved.bytes)) set to clear").font(.title.bold()).accessibilityIdentifier("moved")
            Text("\(Format.count(moved.count, "item is", "items are")) in Recently Deleted. The space comes back when you empty that album in Photos, or on its own within 30 days.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            Button("Done") { dismiss() }.buttonStyle(.main)
            Button("Open Photos") { openURL(URL(string: "photos-redirect://")!) }.padding(.vertical, 6)
            Text("In Photos: Collections, Utilities, Recently Deleted.").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(24)
    }
}
