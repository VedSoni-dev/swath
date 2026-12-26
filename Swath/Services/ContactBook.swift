import Contacts
import Foundation

protocol ContactBook: AnyObject, Sendable {
    var access: PhotoAccess { get }
    func requestAccess() async -> PhotoAccess
    func all() async throws -> [CNContact]
    func save(_ keeper: CNMutableContact, removing others: [CNContact]) async throws
}

final class SystemContactBook: ContactBook, @unchecked Sendable {
    private let store = CNContactStore()

    var access: PhotoAccess {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .notDetermined { return .unknown }
        if status == .authorized { return .full }
        if #available(iOS 18.0, macCatalyst 18.0, *), status == .limited { return .limited }
        return .denied
    }

    func requestAccess() async -> PhotoAccess {
        _ = try? await store.requestAccess(for: .contacts)
        return access
    }

    func all() async throws -> [CNContact] {
        try await Task.detached(priority: .userInitiated) { [store] in
            var out: [CNContact] = []
            try store.enumerateContacts(with: CNContactFetchRequest(keysToFetch: ContactMatching.keys)) { contact, _ in out.append(contact) }
            return out
        }.value
    }

    func save(_ keeper: CNMutableContact, removing others: [CNContact]) async throws {
        try await Task.detached { [store] in
            let request = CNSaveRequest()
            request.update(keeper)
            for other in others { request.delete(other.mutableCopy() as! CNMutableContact) }
            try store.execute(request)
        }.value
    }
}

#if DEBUG
final class SampleContactBook: ContactBook, @unchecked Sendable {
    private var cards: [CNContact] = SampleContacts.make()
    var access: PhotoAccess { .full }
    func requestAccess() async -> PhotoAccess { .full }
    func all() async throws -> [CNContact] { cards }
    func save(_ keeper: CNMutableContact, removing others: [CNContact]) async throws {
        let gone = Set(others.map(\.identifier))
        cards = cards.filter { !gone.contains($0.identifier) }.map { $0.identifier == keeper.identifier ? keeper : $0 }
    }
}
#endif

/// Contacts have no Recently Deleted, so every merge first writes the original cards to a .vcf file the person can open again.
enum ContactBackup {
    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Contact backups", isDirectory: true)
    }

    @discardableResult
    static func write(_ contacts: [CNContact], to folder: URL = folder, now: Date = Date()) throws -> URL {
        let data = try CNContactVCardSerialization.data(with: contacts)
        guard !data.isEmpty else { throw SwathError(message: "Swath could not back up these cards, so nothing was merged.") }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        var url = folder.appendingPathComponent("Before merge \(formatter.string(from: now)).vcf")
        if FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("Before merge \(formatter.string(from: now)) \(UUID().uuidString.prefix(4)).vcf")
        }
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
