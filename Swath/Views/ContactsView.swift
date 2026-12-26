import Contacts
import SwiftUI

struct ContactsView: View {
    @Environment(Library.self) private var library
    @State private var picked = Set<String>()
    @State private var confirming = false
    @State private var merged: Int?

    var body: some View {
        NavigationStack {
            List { content }
                .meadow()
                .navigationTitle("Contacts")
                .safeAreaInset(edge: .bottom) {
                    if !chosen.isEmpty {
                        Button("Merge \(Format.count(chosen.count, "person", "people"))") { confirming = true }.buttonStyle(.main)
                            .padding(.horizontal, 16).padding(.bottom, 8).accessibilityIdentifier("merge")
                    }
                }
                .confirmationDialog("Merge \(Format.count(chosen.count, "person", "people"))?", isPresented: $confirming, titleVisibility: .visible) {
                    Button("Merge and remove \(Format.count(chosen.reduce(0) { $0 + $1.others.count }, "extra card", "extra cards"))", role: .destructive) {
                        Task { let n = await library.merge(chosen); picked = []; withAnimation { merged = n } }
                    }
                } message: { Text("Contacts has no Recently Deleted. Swath first saves the original cards to Files, On My iPhone, Swath. Notes can't be read by apps, so check cards that have them.") }
                .sensoryFeedback(.success, trigger: merged) { _, now in (now ?? 0) > 0 }
                .task { if library.contactAccess != .unknown, library.contactGroups == nil { await library.loadContacts() } }
                .refreshable { await library.loadContacts() }
        }
    }

    private var chosen: [ContactGroup] { (library.contactGroups ?? []).filter { picked.contains($0.id) } }

    @ViewBuilder private var content: some View {
        if library.contactAccess == .denied { Section { AccessOff(what: "Contacts") } }
        else if let groups = library.contactGroups {
            if let merged, merged > 0 {
                Section { Label("\(Format.count(merged, "person", "people")) merged. The original cards are saved in Files.", systemImage: "checkmark.circle.fill").accessibilityIdentifier("merged") }
            }
            if groups.isEmpty {
                Section { ContentUnavailableView("No duplicates", systemImage: "person.crop.circle.badge.checkmark", description: Text("Everyone has one card.")) }
            }
            section("Same person", "They share a number or an email, and the names fit.", groups.filter { $0.confidence == .sure })
            section("Could be the same person", "Only the name matches, or a shared card links them. Look before you merge.", groups.filter { $0.confidence == .maybe })
        } else {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Text("One card for each person").font(.title3.bold())
                    Text("Swath finds people you've saved more than once and puts their numbers, emails and addresses on one card. It asks before it changes anything.").foregroundStyle(.secondary)
                    Button("Look through my contacts") { Task { await library.loadContacts(asking: true) } }.buttonStyle(.main).accessibilityIdentifier("contacts-scan")
                }
                .padding(.vertical, 8)
            }
        }
    }

    @ViewBuilder private func section(_ title: String, _ note: String, _ groups: [ContactGroup]) -> some View {
        if !groups.isEmpty {
            Section {
                ForEach(groups) { group in
                    HStack(spacing: 12) {
                        Button { picked.formSymmetricDifference([group.id]) } label: {
                            Image(systemName: picked.contains(group.id) ? "checkmark.circle.fill" : "circle").font(.title2)
                                .foregroundStyle(picked.contains(group.id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        }
                        .buttonStyle(.plain).accessibilityLabel("Merge \(ContactMatching.displayName(group.keeper))")
                        .accessibilityAddTraits(picked.contains(group.id) ? .isSelected : []).accessibilityIdentifier("pick-person")
                        NavigationLink { MergeView(group: group) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ContactMatching.displayName(ContactMatching.merged(group))).font(.headline)
                                Text("\(group.contacts.count) cards").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 3)
                }
            } header: { Text(title) } footer: { Text(note) }
        }
    }
}

/// Before and after, field by field.
struct MergeView: View {
    let group: ContactGroup
    var body: some View {
        List {
            Section { CardFields(contact: ContactMatching.merged(group)) } header: { Text("After merging") }
            ForEach(Array(group.contacts.enumerated()), id: \.element.identifier) { index, contact in
                Section { CardFields(contact: contact) } header: { Text(index == 0 ? "Card that stays" : "Card that goes") }
            }
        }
        .meadow().navigationTitle(ContactMatching.displayName(group.keeper)).navigationBarTitleDisplayMode(.inline)
    }
}

private struct CardFields: View {
    let contact: CNContact
    var body: some View {
        row("person", ContactMatching.displayName(contact))
        if !contact.organizationName.isEmpty { row("building.2", contact.organizationName) }
        ForEach(contact.phoneNumbers, id: \.identifier) { row("phone", $0.value.stringValue) }
        ForEach(contact.emailAddresses, id: \.identifier) { row("envelope", $0.value as String) }
        ForEach(contact.postalAddresses, id: \.identifier) { row("house", CNPostalAddressFormatter.string(from: $0.value, style: .mailingAddress)) }
        if let day = contact.birthday, let date = Calendar.current.date(from: day) { row("gift", date.formatted(.dateTime.month(.wide).day())) }
    }
    private func row(_ symbol: String, _ text: String) -> some View { Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(.tint) } }
}
