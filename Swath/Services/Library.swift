import Contacts
import SwiftUI

struct DiskSpace: Equatable {
    var total: Int64 = 0
    var free: Int64 = 0
    var used: Int64 { max(total - free, 0) }

    static func read() -> DiskSpace {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys) else { return DiskSpace() }
        return DiskSpace(total: Int64(v.volumeTotalCapacity ?? 0), free: v.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}

/// The app's one source of truth: the scan, its results, and every change made to the library.
@MainActor @Observable
final class Library {
    enum Phase: Equatable { case idle, reading(Double), looking(done: Int, total: Int), sorting, ready }

    let photos: PhotoSource
    let book: ContactBook
    private(set) var phase: Phase = .idle
    private(set) var report = LibraryReport()
    private(set) var access: PhotoAccess
    private(set) var disk = DiskSpace.read()
    private(set) var contactGroups: [ContactGroup]?
    private(set) var contactAccess: PhotoAccess
    var decisions = Decisions() { didSet { saveDecisions() } }
    var problem: String?

    private let cache = SignatureCache()
    private var signatures: [String: Signature] = [:]
    private var scanTask: Task<Void, Never>?
    private let decisionsURL = URL.applicationSupportDirectory.appendingPathComponent("decisions.json")

    init(photos: PhotoSource, book: ContactBook) {
        self.photos = photos
        self.book = book
        access = photos.access
        contactAccess = book.access
        if let data = try? Data(contentsOf: decisionsURL), let saved = try? JSONDecoder().decode(Decisions.self, from: data) { decisions = saved }
    }

    var thresholds: Thresholds {
        .level(Thresholds.Level(rawValue: UserDefaults.standard.string(forKey: "matching") ?? "") ?? .balanced)
    }
    var isScanning: Bool { phase != .idle && phase != .ready }
    var hasResults: Bool { phase == .ready }

    func askForPhotos() async { access = await photos.requestAccess() }

    func scan() {
        guard scanTask == nil else { return }
        scanTask = Task { await runScan(); scanTask = nil }
    }
    func cancelScan() { scanTask?.cancel() }

    private func runScan() async {
        let before: Phase = phase == .ready ? .ready : .idle
        access = photos.access
        if access == .unknown { await askForPhotos() }
        guard access == .full || access == .limited else { return }
        phase = .reading(0)
        disk = .read()
        let items = await photos.items { value in Task { @MainActor in if case .reading = self.phase { self.phase = .reading(value) } } }
        if Task.isCancelled { phase = before; return }

        let stills = items.filter { $0.kind == .photo && !$0.isScreenshot }
        phase = .looking(done: 0, total: stills.count)
        var found: [String: Signature] = [:]
        var done = 0
        await withTaskGroup(of: (String, Signature?).self) { group in
            var queue = stills.makeIterator()
            func addNext() {
                guard let item = queue.next() else { return }
                group.addTask(priority: .userInitiated) { [photos, cache] in
                    if Task.isCancelled { return (item.id, nil) }
                    if let known = await cache.signature(for: item) { return (item.id, known) }
                    guard let loaded = await photos.image(item.id, maxPixel: 512) else { return (item.id, nil) }
                    let signature = autoreleasepool { Analyzer.signature(loaded.image, isFull: loaded.isFull) }
                    await cache.store(signature, for: item)
                    return (item.id, signature)
                }
            }
            for _ in 0..<4 { addNext() }
            for await (id, signature) in group {
                found[id] = signature
                done += 1
                if done % 8 == 0 || done == stills.count { phase = .looking(done: done, total: stills.count) }
                if !Task.isCancelled { addNext() }
            }
        }
        // Measurements made before a cancel are kept, so the next scan picks up where this one stopped.
        await cache.save(keeping: Set(items.map(\.id)))
        if Task.isCancelled { phase = before; return }

        phase = .sorting
        signatures = found
        await regroup(items)
        decisions.forget(Set(decisions.choices.keys).subtracting(items.map(\.id)))
        phase = .ready
        if contactAccess == .full || contactAccess == .limited { await loadContacts() }
    }

    private func regroup(_ items: [MediaItem]) async {
        let (signatures, thresholds) = (signatures, thresholds)
        report = await Task.detached(priority: .userInitiated) { Grouping.report(items, signatures, thresholds) }.value
    }

    /// After the matching level changes: the photos need no second look, only a new sort.
    func applyThresholds() { guard hasResults else { return }; Task { await regroup(report.items) } }

    /// True when iOS moved the items to Recently Deleted; false when the person said no, or it failed (`problem` says why).
    func delete(_ ids: Set<String>) async -> Bool {
        do {
            guard try await photos.delete(Array(ids)) else { return false }
            withAnimation { report = report.removing(ids) }
            decisions.forget(ids)
            disk = .read()
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }

    /// Photos may change while Swath is in the background.
    func refresh() async {
        disk = .read()
        access = photos.access
        contactAccess = book.access
        guard hasResults, !report.items.isEmpty else { return }
        let ids = report.items.map(\.id)
        let gone = Set(ids).subtracting(await photos.stillExisting(ids))
        if !gone.isEmpty { report = report.removing(gone); decisions.forget(gone) }
    }

    func loadContacts(asking: Bool = false) async {
        contactAccess = asking ? await book.requestAccess() : book.access
        guard contactAccess == .full || contactAccess == .limited else { return }
        do {
            let all = try await book.all()
            contactGroups = await Task.detached { ContactMatching.groups(all) }.value
        } catch { problem = error.localizedDescription }
    }

    func merge(_ groups: [ContactGroup]) async -> Int {
        var merged = 0
        do {
            try ContactBackup.write(groups.flatMap(\.contacts))
            for group in groups {
                try await book.save(ContactMatching.merged(group), removing: group.others)
                merged += 1
            }
        } catch { problem = "\(error.localizedDescription) \(merged) of \(groups.count) merged." }
        await loadContacts()
        return merged
    }

    private func saveDecisions() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(decisions) { try? data.write(to: decisionsURL, options: .atomic) }
    }
}
