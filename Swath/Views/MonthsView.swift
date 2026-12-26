import SwiftUI

struct MonthsView: View {
    @Environment(Library.self) private var library
    @State var path: [String] = []

    var body: some View {
        let piles = Months.piles(library.report.items)
        NavigationStack(path: $path) {
            List {
                if library.hasResults {
                    Section {
                        ForEach(piles) { pile in
                            NavigationLink(value: pile.id) { row(pile) }.accessibilityIdentifier("month-\(pile.id)")
                        }
                    } footer: { Text("Go through a month one photo at a time. Swath remembers where you stopped.") }
                }
            }
            .meadow()
            .overlay {
                if !library.hasResults {
                    ContentUnavailableView {
                        Label("Your months go here", systemImage: "calendar")
                    } description: { Text(library.isScanning ? "Swath is still looking through your photos." : "Look through your photos once, then sort them month by month.") } actions: {
                        if !library.isScanning { Button("Look through my photos") { library.scan() } }
                    }
                } else if piles.isEmpty { ContentUnavailableView("No photos yet", systemImage: "calendar") }
            }
            .navigationTitle("Months")
            .navigationDestination(for: String.self) { DeckView(monthID: $0) }
        }
    }

    private func row(_ pile: MonthPile) -> some View {
        let left = library.decisions.next(in: pile.items).count
        let aside = library.decisions.setAside(in: pile.items).count
        let done = pile.items.count - left
        return HStack(spacing: 14) {
            Thumb(item: pile.items[0], pixels: 200).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(pile.start.formatted(.dateTime.month(.wide).year())).font(.headline)
                Text(aside > 0 ? "\(Format.count(aside, "photo", "photos")) set aside" : "\(Format.count(pile.items.count, "item", "items")), \(Format.total(pile.items.reduce(0) { $0 + $1.bytes }))")
                    .font(.subheadline).foregroundStyle(aside > 0 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            Spacer()
            if left == 0 { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).accessibilityLabel("Sorted") }
            else if done > 0 { Text("\(done)/\(pile.items.count)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit().accessibilityLabel("\(done) of \(pile.items.count) sorted") }
        }
        .padding(.vertical, 2)
    }
}

/// One photo at a time. Right keeps, left sets aside. Nothing leaves the library until the review at the end.
struct DeckView: View {
    let monthID: String
    @Environment(Library.self) private var library
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var drag = CGSize.zero
    @State private var leaving: (item: MediaItem, side: CGFloat)?
    @State private var reviewing = false
    @State private var taps = 0

    private var pile: MonthPile? { Months.piles(library.report.items).first { $0.id == monthID } }

    var body: some View {
        let items = pile?.items ?? []
        let next = library.decisions.next(in: items)
        let aside = library.decisions.setAside(in: items)
        VStack(spacing: 16) {
            if next.isEmpty { finished(aside, items) } else {
                GeometryReader { geo in
                    ZStack {
                        ForEach(Array(next.prefix(3).enumerated().reversed()), id: \.element.id) { depth, item in
                            card(item, in: geo.size)
                                .scaleEffect(1 - CGFloat(depth) * 0.05).offset(y: CGFloat(depth) * 14)
                                .opacity(depth == 2 ? 0.6 : 1)
                                .modifier(Dragged(offset: depth == 0 ? drag : .zero, calm: calm))
                                .overlay { if depth == 0, drag != .zero { stamp } }
                                .allowsHitTesting(depth == 0)
                                .accessibilityHidden(depth != 0)
                        }
                        if let leaving {
                            card(leaving.item, in: geo.size).modifier(Dragged(offset: CGSize(width: leaving.side * geo.size.width * 1.5, height: drag.height), calm: calm))
                                .transition(.identity).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { end in
                        // Judge by where the flick is heading, not only where the finger stopped.
                        let x = end.predictedEndTranslation.width
                        if abs(x) > geo.size.width * 0.45, abs(end.translation.width) > 30 { decide(next[0], x > 0 ? .keep : .remove) }
                        else { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { drag = .zero } }
                    })
                }
                caption(next[0], left: next.count, of: items.count)
                controls(next[0], items)
            }
        }
        .padding(16)
        .background { MeadowBackground() }
        .navigationTitle(pile?.start.formatted(.dateTime.month(.wide).year()) ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbar { if !aside.isEmpty, !next.isEmpty { Button("Review \(aside.count)") { reviewing = true } } }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: taps)
        .sheet(isPresented: $reviewing) { ReviewSheet(items: aside, onKeep: { library.decisions.decide($0.id, .keep) }) }
    }

    private func card(_ item: MediaItem, in size: CGSize) -> some View {
        Thumb(item: item, pixels: 1200, fill: false)
            .background(Color(.secondarySystemGroupedBackground))
            .aspectRatio(CGFloat(max(item.width, 1)) / CGFloat(max(item.height, 1)), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if item.kind == .video { Label(Format.duration(item.duration), systemImage: "video.fill").font(.caption.weight(.semibold)).padding(8).background(.ultraThinMaterial, in: Capsule()).padding(12) }
            }
            .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
            .frame(maxWidth: size.width, maxHeight: size.height - 28)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(item.kind == .video ? "Video" : "Photo"), \(item.created?.formatted(date: .long, time: .shortened) ?? "no date")")
            .accessibilityIdentifier("card")
    }

    private var stamp: some View {
        let keep = drag.width > 0
        return Label(keep ? "Keep" : "Set aside", systemImage: keep ? "checkmark" : "trash.fill")
            .font(.title3.bold()).foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 11)
            .background(keep ? Theme.meadow : Theme.removing, in: Capsule())
            .opacity(min(abs(drag.width) / 90, 1)).accessibilityHidden(true)
    }

    private func caption(_ item: MediaItem, left: Int, of total: Int) -> some View {
        VStack(spacing: 8) {
            Text("\(item.created?.formatted(.dateTime.weekday(.wide).month().day().hour().minute()) ?? "No date"), \(Format.bytes(item.bytes))").font(.subheadline)
            ProgressView(value: Double(total - left), total: Double(max(total, 1)))
            Text("\(left) left").font(.footnote).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
        }
    }

    private func controls(_ item: MediaItem, _ items: [MediaItem]) -> some View {
        HStack(spacing: 12) {
            Button { decide(item, .remove) } label: { Label("Set Aside", systemImage: "trash") }.buttonStyle(.main(Theme.removing)).accessibilityIdentifier("aside")
            Button {
                taps += 1
                withAnimation(calm ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { _ = library.decisions.undo(in: Set(items.map(\.id))) }
            } label: { Image(systemName: "arrow.uturn.backward").font(.body.weight(.semibold)).frame(width: 50, height: 50).background(.regularMaterial, in: Circle()) }
                .buttonStyle(.plain).disabled(library.decisions.next(in: items).count == items.count).accessibilityLabel("Undo").accessibilityIdentifier("undo")
            Button { decide(item, .keep) } label: { Label("Keep", systemImage: "checkmark") }.buttonStyle(.main).accessibilityIdentifier("keep")
        }
    }

    private func decide(_ item: MediaItem, _ choice: Decisions.Choice) {
        taps += 1
        guard !calm else { drag = .zero; library.decisions.decide(item.id, choice); return }
        // The next card is ready at once; the old one finishes its flight on its own layer, so fast flicks never wait.
        let side: CGFloat = choice == .keep ? 1 : -1
        let start = drag
        drag = .zero
        library.decisions.decide(item.id, choice)
        flying(item, from: start, side: side)
    }
    private func flying(_ item: MediaItem, from start: CGSize, side: CGFloat) {
        leaving = (item, start.width / 600)
        withAnimation(.easeOut(duration: 0.25)) { leaving = (item, side) } completion: { if leaving?.item.id == item.id { leaving = nil } }
    }

    private func finished(_ aside: [MediaItem], _ items: [MediaItem]) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(Theme.meadow).accessibilityHidden(true)
            Text(items.isEmpty ? "This month is clear" : "Month sorted").font(.title.bold()).accessibilityIdentifier("sorted")
            Text(aside.isEmpty ? "Nothing is waiting to be removed." : "\(Format.count(aside.count, "photo", "photos")) set aside, \(Format.total(aside.reduce(0) { $0 + $1.bytes })).").foregroundStyle(.secondary)
            Spacer()
            if !aside.isEmpty { Button("Review what's set aside") { reviewing = true }.buttonStyle(.main).accessibilityIdentifier("review") }
            if !items.isEmpty { Button("Undo the last one") { _ = library.decisions.undo(in: Set(items.map(\.id))) }.padding(.vertical, 6) }
        }
    }
}

private struct Dragged: ViewModifier {
    let offset: CGSize
    let calm: Bool
    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(calm ? 0 : Double(offset.width) / 24), anchor: .bottom).offset(x: offset.width, y: offset.height * 0.4)
    }
}
