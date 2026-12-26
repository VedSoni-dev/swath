import XCTest

/// Uses Swath the way a person would, on a simulator holding the sample library: real PhotoKit, real Contacts, and iOS's
/// own prompts. scripts/simulator.sh sets the simulator up. The tests run in order and each picks up what the last one left.
final class FlowTests: XCTestCase {
    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-nogate", "YES"]
        app.launch()
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways
        add(a)
    }

    /// Answers a prompt that iOS, not Swath, puts on screen.
    private func answer(_ labels: String..., wait: TimeInterval = 15) {
        let end = Date().addingTimeInterval(wait)
        while Date() < end {
            for host in [springboard, app!] {
                for label in labels where host.alerts.buttons[label].exists || host.sheets.buttons[label].exists {
                    (host.alerts.buttons[label].exists ? host.alerts.buttons[label] : host.sheets.buttons[label]).tap()
                    return
                }
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        print(springboard.debugDescription)
        XCTFail("iOS never asked: \(labels)")
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func open(_ id: String, wait: TimeInterval = 10) {
        let e = element(id)
        XCTAssertTrue(e.waitForExistence(timeout: wait), "\(id) is missing")
        e.tap()
    }
    private func scan() {
        if element("scan").waitForExistence(timeout: 4) { element("scan").tap() }
        XCTAssertTrue(element("pile-duplicates").waitForExistence(timeout: 180), "the scan did not finish")
    }

    func test1_FirstRunThenRemoveCopies() {
        XCTAssertTrue(element("welcome-start").waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 2)
        shot("01-welcome")
        element("welcome-start").tap()
        shot("02-start")
        element("scan").tap()
        answer("Allow Full Access")
        XCTAssertTrue(element("pile-duplicates").waitForExistence(timeout: 180))
        Thread.sleep(forTimeInterval: 2)
        shot("03-home")

        open("pile-duplicates")
        XCTAssertTrue(element("cell").waitForExistence(timeout: 10))
        shot("04-copies")
        XCTAssertEqual(app.buttons.matching(identifier: "cell").count, 4)
        open("review")
        XCTAssertTrue(app.navigationBars["Remove 2 items?"].waitForExistence(timeout: 5), "one copy of each pair is suggested")
        shot("05-review")

        // Saying no to iOS changes nothing.
        open("move")
        answer("Don’t Allow", "Don't Allow", "Cancel")
        XCTAssertTrue(app.navigationBars["Remove 2 items?"].exists)
        XCTAssertFalse(element("moved").exists)

        open("move")
        Thread.sleep(forTimeInterval: 1)
        shot("06-ios-asks")
        answer("Delete")
        XCTAssertTrue(element("moved").waitForExistence(timeout: 15))
        shot("07-moved")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["All sorted"].waitForExistence(timeout: 5))
    }

    func test2_DeletionLastsAndOtherPilesWork() {
        scan()
        XCTAssertFalse(element("pile-duplicates").isEnabled, "the copies are really gone after a fresh scan")
        open("pile-similar")
        XCTAssertTrue(element("cell").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        shot("08-retakes")
        app.buttons["Compare"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        shot("09-compare")
        app.buttons["Done"].firstMatch.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        open("pile-blurry")
        XCTAssertTrue(element("cell").waitForExistence(timeout: 10))
        XCTAssertFalse(element("review").exists, "nothing is picked in advance")
        element("cell").tap()
        XCTAssertTrue(element("review").waitForExistence(timeout: 5))
        shot("10-blurry")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        if element("pile-screenshots").isEnabled {
            open("pile-screenshots")
            shot("11-screenshots")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        app.swipeUp()
        app.staticTexts["What no app can clear"].firstMatch.tap()
        shot("12-limits")
    }

    func test3_SortAMonth() {
        scan()
        app.tabBars.buttons["Months"].tap()
        shot("13-months")
        let month = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'month-'")).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        month.tap()
        XCTAssertTrue(element("card").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        shot("14-deck")
        let left = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' left'")).firstMatch
        func count() -> Int { Int(left.label.split(separator: " ")[0]) ?? -1 }
        let start = count()
        XCTAssertGreaterThan(start, 2)
        element("card").swipeLeft(velocity: .fast)
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(count(), start - 1, "a swipe left sorts one photo")
        element("undo").tap()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(count(), start, "undo brings it back")
        element("card").swipeRight(velocity: .fast)
        Thread.sleep(forTimeInterval: 0.6)
        element("aside").tap()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertEqual(count(), start - 2)

        // Choices survive a restart.
        app.terminate(); app.launch(); scan()
        app.tabBars.buttons["Months"].tap()
        month.tap()
        XCTAssertTrue(element("card").waitForExistence(timeout: 10))
        XCTAssertEqual(count(), start - 2)
        while element("keep").exists { element("keep").tap(); Thread.sleep(forTimeInterval: 0.35) }
        XCTAssertTrue(element("sorted").waitForExistence(timeout: 5))
        shot("15-month-sorted")
        open("review")
        XCTAssertTrue(app.navigationBars["Remove 1 item?"].waitForExistence(timeout: 5))
        open("move")
        answer("Delete")
        XCTAssertTrue(element("moved").waitForExistence(timeout: 15))
    }

    func test4_ShrinkAVideo() {
        scan()
        open("pile-videos")
        shot("16-videos")
        element("video").tap()
        open("shrink")
        XCTAssertTrue(element("made").waitForExistence(timeout: 180), "the smaller copy was not made")
        shot("17-shrunk")
        open("replace")
        answer("Delete", wait: 60)
        XCTAssertTrue(element("finished").waitForExistence(timeout: 30))
        shot("18-replaced")
        app.buttons["Done"].firstMatch.tap()
    }

    func test5_MergeContacts() {
        app.tabBars.buttons["Contacts"].tap()
        shot("19-contacts-start")
        open("contacts-scan")
        answer("Allow Full Access", "Share All Contacts", "OK", "Allow", "Continue")
        // iOS 18 and later ask in two steps.
        if app.buttons["contacts-scan"].exists || springboard.alerts.firstMatch.waitForExistence(timeout: 3) {
            if springboard.alerts.firstMatch.exists { answer("Share All Contacts", "Allow Full Access", "OK", "Allow") }
        }
        XCTAssertTrue(element("pick-person").waitForExistence(timeout: 15))
        shot("20-contacts")
        XCTAssertFalse(app.staticTexts["June Okafor"].exists, "two people on one landline are not duplicates")
        app.staticTexts["Rosa Delgado"].firstMatch.tap()
        shot("21-merge-preview")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["Merge Rosa Delgado"].firstMatch.tap()
        open("merge")
        shot("22-merge-ask")
        app.buttons["Merge and remove 1 extra card"].firstMatch.tap()
        XCTAssertTrue(element("merged").waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Rosa Delgado"].exists)
        shot("23-merged")
    }

    func test6_Settings() {
        app.tabBars.buttons["Settings"].tap()
        shot("24-settings")
    }
}
