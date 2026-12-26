// Handle matching adapted from Sift (https://github.com/ModernAmusements/sift), MIT License,
// Copyright (c) 2026 Sift contributors. The name check, the confidence levels and the field-preserving merge are new.
import Contacts
import Foundation

struct ContactGroup: Identifiable {
    enum Confidence { case sure, maybe }
    let id: String
    let contacts: [CNContact]   // the fullest card first; it is the one that stays
    let confidence: Confidence

    var keeper: CNContact { contacts[0] }
    var others: [CNContact] { Array(contacts.dropFirst()) }
}

enum ContactMatching {
    /// The last 10 digits, so "+1 (415) 555-0134" and "415-555-0134" agree. Short codes are ignored.
    static func phoneKey(_ raw: String) -> String? {
        let digits = raw.compactMap { $0.wholeNumberValue }.map(String.init).joined()
        return digits.count < 7 ? nil : String(digits.suffix(10))
    }

    static func emailKey(_ raw: String) -> String? {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return email.contains("@") ? email : nil
    }

    static func nameWords(_ c: CNContact) -> [String] {
        [c.givenName, c.middleName, c.familyName].joined(separator: " ")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "en"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    static func displayName(_ c: CNContact) -> String {
        let name = [c.givenName, c.middleName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
        if !name.isEmpty { return name }
        if !c.organizationName.isEmpty { return c.organizationName }
        return c.phoneNumbers.first?.value.stringValue ?? (c.emailAddresses.first?.value as String?) ?? "No name"
    }

    /// People at one house share a number. A shared number only counts when the names could be the same person:
    /// one is missing, or every word of the shorter name fits a word of the longer one ("Sam" / "Samuel Ortiz", "S. Ortiz").
    static func namesFit(_ a: [String], _ b: [String]) -> Bool {
        let (short, long) = a.count <= b.count ? (a, b) : (b, a)
        if short.isEmpty { return true }
        var left = long
        for word in short {
            guard let i = left.firstIndex(where: { $0.hasPrefix(word) || word.hasPrefix($0) }) else { return false }
            left.remove(at: i)
        }
        return true
    }

    static func groups(_ contacts: [CNContact]) -> [ContactGroup] {
        let names = contacts.map(nameWords)
        var sure = UnionFind(count: contacts.count)
        var byHandle: [String: [Int]] = [:]
        for (i, c) in contacts.enumerated() {
            let handles = c.phoneNumbers.compactMap { phoneKey($0.value.stringValue) }.map { "p" + $0 }
                + c.emailAddresses.compactMap { emailKey($0.value as String) }.map { "e" + $0 }
            for handle in Set(handles) { byHandle[handle, default: []].append(i) }
        }
        for members in byHandle.values {
            for x in members.indices { for y in members.indices where y > x {
                // Two companies on one switchboard stay apart too.
                let a = contacts[members[x]], b = contacts[members[y]]
                let companies = names[members[x]].isEmpty && names[members[y]].isEmpty
                    && !a.organizationName.isEmpty && !b.organizationName.isEmpty
                    && a.organizationName.lowercased() != b.organizationName.lowercased()
                if !companies, namesFit(names[members[x]], names[members[y]]) { sure.union(members[x], members[y]) }
            } }
        }
        let certain = sure.groups().filter { set in
            // A nameless card can bridge two different people. Every pair must fit, or it is only a maybe.
            set.allSatisfy { i in set.allSatisfy { namesFit(names[i], names[$0]) } }
        }
        var all = sure
        var byName: [String: Int] = [:]
        for (i, words) in names.enumerated() where words.count > 1 {
            let key = words.joined(separator: " ")
            if let first = byName[key] { all.union(first, i) } else { byName[key] = i }
        }
        let certainSets = Set(certain.map { Set($0) })
        return all.groups().map { set in
            let members = set.map { contacts[$0] }.sorted {
                let a = richness($0), b = richness($1)
                return a == b ? $0.identifier < $1.identifier : a > b
            }
            return ContactGroup(id: members.map(\.identifier).sorted().joined(separator: "|"), contacts: members,
                                confidence: certainSets.contains(Set(set)) ? .sure : .maybe)
        }.sorted {
            if ($0.confidence == .sure) != ($1.confidence == .sure) { return $0.confidence == .sure }
            return displayName($0.keeper).localizedCaseInsensitiveCompare(displayName($1.keeper)) == .orderedAscending
        }
    }

    static func richness(_ c: CNContact) -> Int {
        var score = 2 * nameWords(c).count + c.phoneNumbers.count + c.emailAddresses.count + c.postalAddresses.count
        score += c.urlAddresses.count + c.socialProfiles.count + c.contactRelations.count + c.dates.count
        if !c.organizationName.isEmpty { score += 1 }
        if c.birthday != nil { score += 1 }
        if c.imageDataAvailable { score += 2 }
        return score
    }

    /// The keeper with everything the other cards know. Existing values are never replaced, only added to.
    static func merged(_ group: ContactGroup) -> CNMutableContact {
        let out = group.keeper.mutableCopy() as! CNMutableContact
        func add<V, K: Hashable>(_ path: ReferenceWritableKeyPath<CNMutableContact, [CNLabeledValue<V>]>,
                                 from other: CNContact, _ source: KeyPath<CNContact, [CNLabeledValue<V>]>, key: (V) -> K) {
            var seen = Set(out[keyPath: path].map { key($0.value) })
            for value in other[keyPath: source] where seen.insert(key(value.value)).inserted {
                out[keyPath: path].append(CNLabeledValue(label: value.label, value: value.value))
            }
        }
        func fill(_ path: ReferenceWritableKeyPath<CNMutableContact, String>, _ value: String) {
            if out[keyPath: path].isEmpty { out[keyPath: path] = value }
        }
        for other in group.others {
            add(\.phoneNumbers, from: other, \.phoneNumbers) { phoneKey($0.stringValue) ?? $0.stringValue }
            add(\.emailAddresses, from: other, \.emailAddresses) { emailKey($0 as String) ?? $0 as String }
            add(\.postalAddresses, from: other, \.postalAddresses) { $0 }
            add(\.urlAddresses, from: other, \.urlAddresses) { ($0 as String).lowercased() }
            add(\.socialProfiles, from: other, \.socialProfiles) { "\($0.service)|\($0.username)|\($0.urlString)".lowercased() }
            add(\.instantMessageAddresses, from: other, \.instantMessageAddresses) { "\($0.service)|\($0.username)".lowercased() }
            add(\.contactRelations, from: other, \.contactRelations) { $0.name.lowercased() }
            add(\.dates, from: other, \.dates) { $0 }
            fill(\.nickname, other.nickname)
            fill(\.organizationName, other.organizationName)
            fill(\.departmentName, other.departmentName)
            fill(\.jobTitle, other.jobTitle)
            if out.birthday == nil { out.birthday = other.birthday }
            if out.imageData == nil, let image = other.imageData { out.imageData = image }
        }
        // The name comes from one card as a whole: the fullest one. "Rosa" + "Rosa Delgado" is Rosa Delgado.
        func length(_ c: CNContact) -> Int { nameWords(c).reduce(0) { $0 + $1.count } }
        if let named = group.others.max(by: { length($0) < length($1) }), length(named) > length(out) {
            out.namePrefix = named.namePrefix; out.givenName = named.givenName; out.middleName = named.middleName
            out.familyName = named.familyName; out.nameSuffix = named.nameSuffix
        }
        return out
    }

    static var keys: [CNKeyDescriptor] {
        [CNContactIdentifierKey, CNContactGivenNameKey, CNContactMiddleNameKey, CNContactFamilyNameKey, CNContactNicknameKey,
         CNContactNamePrefixKey, CNContactNameSuffixKey,
         CNContactOrganizationNameKey, CNContactDepartmentNameKey, CNContactJobTitleKey, CNContactPhoneNumbersKey,
         CNContactEmailAddressesKey, CNContactPostalAddressesKey, CNContactUrlAddressesKey, CNContactSocialProfilesKey,
         CNContactInstantMessageAddressesKey, CNContactRelationsKey, CNContactDatesKey, CNContactBirthdayKey,
         CNContactImageDataKey, CNContactThumbnailImageDataKey, CNContactImageDataAvailableKey].map { $0 as CNKeyDescriptor }
            + [CNContactVCardSerialization.descriptorForRequiredKeys()]
    }
}
