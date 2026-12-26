import Foundation

struct MonthPile: Identifiable, Equatable, Sendable {
    let id: String          // "2026-12", stable across launches
    let start: Date
    var items: [MediaItem]  // newest first
}

enum Months {
    static func piles(_ items: [MediaItem], calendar: Calendar = .current) -> [MonthPile] {
        var piles: [String: MonthPile] = [:]
        for item in items {
            guard let date = item.created, let start = calendar.dateInterval(of: .month, for: date)?.start else { continue }
            let parts = calendar.dateComponents([.year, .month], from: start)
            let id = String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
            piles[id, default: MonthPile(id: id, start: start, items: [])].items.append(item)
        }
        return piles.values.map { pile in
            var pile = pile
            pile.items.sort { ($0.created ?? .distantPast, $1.id) > ($1.created ?? .distantPast, $0.id) }
            return pile
        }.sorted { $0.start > $1.start }
    }
}

/// Keep/remove choices from sorting a month. Nothing here deletes anything; "remove" only sets a photo aside for review.
struct Decisions: Codable, Equatable, Sendable {
    enum Choice: String, Codable, Sendable { case keep, remove }
    private(set) var choices: [String: Choice] = [:]
    private(set) var history: [String] = []

    subscript(id: String) -> Choice? { choices[id] }

    mutating func decide(_ id: String, _ choice: Choice) {
        choices[id] = choice
        history.removeAll { $0 == id }
        history.append(id)
        if history.count > 200 { history.removeFirst(history.count - 200) }
    }

    /// Takes back the latest choice among `ids` and returns which photo it was.
    mutating func undo(in ids: Set<String>) -> String? {
        guard let index = history.lastIndex(where: { ids.contains($0) }) else { return nil }
        let id = history.remove(at: index)
        choices[id] = nil
        return id
    }

    mutating func forget(_ ids: some Sequence<String>) {
        let ids = Set(ids)
        choices = choices.filter { !ids.contains($0.key) }
        history.removeAll { ids.contains($0) }
    }

    func next(in items: [MediaItem]) -> [MediaItem] { items.filter { choices[$0.id] == nil } }
    func setAside(in items: [MediaItem]) -> [MediaItem] { items.filter { choices[$0.id] == .remove } }
}
