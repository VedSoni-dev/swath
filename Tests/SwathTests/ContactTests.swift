import Contacts
import XCTest

final class ContactTests: XCTestCase {
    private func card(_ given: String = "", _ family: String = "", phone: [String] = [], email: [String] = [], org: String = "") -> CNMutableContact {
        let c = CNMutableContact()
        c.givenName = given; c.familyName = family; c.organizationName = org
        c.phoneNumbers = phone.map { CNLabeledValue(label: CNLabelHome, value: CNPhoneNumber(stringValue: $0)) }
        c.emailAddresses = email.map { CNLabeledValue(label: CNLabelHome, value: $0 as NSString) }
        return c
    }

    func testPhoneAndEmailFormatsAgree() {
        XCTAssertEqual(ContactMatching.phoneKey("+1 (415) 555-0134"), ContactMatching.phoneKey("415.555.0134"))
        XCTAssertNil(ContactMatching.phoneKey("911"))
        XCTAssertEqual(ContactMatching.emailKey(" Rosa@Example.com "), "rosa@example.com")
        XCTAssertNil(ContactMatching.emailKey("not an address"))
    }

    func testPeopleSharingALandlineStayApart() {
        XCTAssertTrue(ContactMatching.groups([card("June", "Okafor", phone: ["503-555-0162"]), card("Walter", "Okafor", phone: ["503-555-0162"])]).isEmpty)
    }

    func testANamelessCardDoesNotJoinTwoPeopleForSure() {
        let groups = ContactMatching.groups([card("June", "Okafor", phone: ["503-555-0162"]), card(phone: ["503-555-0162"]), card("Walter", "Okafor", phone: ["503-555-0162"])])
        XCTAssertFalse(groups.contains { $0.confidence == .sure })
    }

    func testCompaniesOnOneSwitchboardStayApart() {
        XCTAssertTrue(ContactMatching.groups([card(phone: ["5035550100"], org: "Alder Dental"), card(phone: ["5035550100"], org: "Birch Law")]).isEmpty)
    }

    func testShortNamesAndInitialsMatch() {
        XCTAssertEqual(ContactMatching.groups([card("Samuel", "Ortiz", phone: ["4155550134"]), card("Sam", "", phone: ["+14155550134"])]).first?.confidence, .sure)
        XCTAssertEqual(ContactMatching.groups([card("Priya", "Nair", email: ["p@x.com"]), card("P.", "Nair", email: ["P@X.com"])]).first?.confidence, .sure)
    }

    func testSameNameWithNothingSharedIsOnlyAMaybe() {
        let groups = ContactMatching.groups([card("Theo", "Marsh", phone: ["2125550187"]), card("Theo", "Marsh", email: ["t@x.com"]), card("Theo", "", phone: ["3035550111"])])
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].contacts.count, 2)
        XCTAssertEqual(groups[0].confidence, .maybe)
    }

    func testMergeKeepsEveryDetailAndDoesNotRepeatNumbers() throws {
        let full = card("Rosa", "Delgado", phone: ["(415) 555-0134"], email: ["rosa@example.com"])
        let sparse = card("Rosa", "", phone: ["+1 415 555 0134", "415-555-0199"], org: "Northside Clinic")
        let home = CNMutablePostalAddress(); home.street = "12 Alder Lane"
        sparse.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: home)]
        sparse.birthday = DateComponents(month: 4, day: 9)
        let group = try XCTUnwrap(ContactMatching.groups([sparse, full]).first)
        XCTAssertEqual(group.keeper.identifier, sparse.identifier, "the card with the most details stays")
        let merged = ContactMatching.merged(group)
        XCTAssertEqual(merged.familyName, "Delgado")
        XCTAssertEqual(merged.phoneNumbers.map(\.value.stringValue), ["+1 415 555 0134", "415-555-0199"])
        XCTAssertEqual(merged.emailAddresses.first?.value, "rosa@example.com")
        XCTAssertEqual(merged.postalAddresses.first?.value.street, "12 Alder Lane")
        XCTAssertEqual(merged.birthday?.day, 9)
        XCTAssertEqual(merged.organizationName, "Northside Clinic")
    }
}
