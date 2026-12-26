import XCTest

final class GroupingTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func photo(_ id: String, at seconds: TimeInterval = 0, width: Int = 4000, height: Int = 3000, bytes: Int64 = 1000,
                       favorite: Bool = false, screenshot: Bool = false) -> MediaItem {
        MediaItem(id: id, created: start.addingTimeInterval(seconds), isScreenshot: screenshot, isFavorite: favorite, width: width, height: height, bytes: bytes)
    }
    private func sig(_ x: Float, hash: UInt64 = 0xF0F0, sharpness: Float? = 20, tone: UInt8 = 100, face: Float? = nil) -> Signature {
        Signature(hash: hash, sharpness: sharpness, print: [x, 0, 0], mosaic: [tone, tone, tone], face: face)
    }

    func testCopiesAreFoundAcrossSizesButNotAcrossShapes() {
        let items = [photo("big"), photo("small", at: 9e5, width: 1280, height: 960), photo("cropped", width: 3000, height: 3000)]
        let groups = Grouping.duplicates(items, ["big": sig(0), "small": sig(0.05), "cropped": sig(0)])
        XCTAssertEqual(groups.map { Set($0.items.map(\.id)) }, [["big", "small"]])
        XCTAssertEqual(groups[0].bestID, "big", "the copy with the most pixels stays")
    }

    func testSameHashWithDifferentContentIsNotACopy() {
        let items = [photo("a"), photo("b")]
        XCTAssertTrue(Grouping.duplicates(items, ["a": sig(0, tone: 5), "b": sig(0.9, tone: 5)]).isEmpty)
        XCTAssertTrue(Grouping.duplicates(items, ["a": sig(0, tone: 5), "b": sig(0, tone: 60)]).isEmpty)
    }

    func testBurstIsGroupedAndLaterRetakeIsNot() {
        let items = [photo("1"), photo("2", at: 3), photo("3", at: 8), photo("nextDay", at: 90_000)]
        let same = Dictionary(uniqueKeysWithValues: items.map { ($0.id, sig(0)) })
        XCTAssertEqual(Grouping.similar(items, same).map { $0.items.map(\.id) }, [["1", "2", "3"]])
    }

    func testSlowDriftDoesNotChainIntoOneGroup() {
        // Each photo is close to the one before it, but the ends have nothing in common.
        let items = (0..<8).map { photo("p\($0)", at: Double($0) * 5) }
        let drift = Dictionary(uniqueKeysWithValues: items.indices.map { ("p\($0)", sig(Float($0) * 0.4)) })
        for group in Grouping.similar(items, drift) {
            XCTAssertLessThan(group.items.count, 5)
        }
    }

    func testTwoInterleavedScenesStaySeparate() {
        let items = (0..<6).map { photo("p\($0)", at: Double($0) * 4) }
        let two = Dictionary(uniqueKeysWithValues: items.indices.map { ("p\($0)", sig($0.isMultiple(of: 2) ? 0 : 5)) })
        XCTAssertEqual(Set(Grouping.similar(items, two).map { Set($0.items.map(\.id)) }), [["p0", "p2", "p4"], ["p1", "p3", "p5"]])
    }

    func testAPhotoIsNeverInBothLists() {
        let items = [photo("a"), photo("a2", at: 1), photo("b", at: 2), photo("c", at: 3)]
        let report = Grouping.report(items, ["a": sig(0), "a2": sig(0), "b": sig(0.3, hash: 0xAAAA), "c": sig(0.3, hash: 0x5555)])
        let copies = Set(report.duplicates.flatMap { $0.items.map(\.id) }), similar = Set(report.similar.flatMap { $0.items.map(\.id) })
        XCTAssertEqual(copies, ["a", "a2"])
        XCTAssertEqual(similar, ["b", "c"])
    }

    func testBestShotPrefersFavoriteThenFaceAndSharpness() {
        let items = [photo("soft"), photo("sharp", at: 1), photo("smile", at: 2)]
        var sigs = ["soft": sig(0, sharpness: 5), "sharp": sig(0, sharpness: 20), "smile": sig(0, sharpness: 18, face: 0.8)]
        XCTAssertEqual(BestShot.ofSimilar(items, sigs).id, "smile")
        sigs["smile"]?.face = nil
        XCTAssertEqual(BestShot.ofSimilar(items, sigs).id, "sharp")
        XCTAssertEqual(BestShot.ofSimilar([photo("soft", favorite: true)] + items.dropFirst(), sigs).id, "soft")
    }

    func testFavoritesAreNeverSuggested() {
        let group = PhotoGroup(id: "g", kind: .similar, items: [photo("best"), photo("loved", favorite: true), photo("extra", bytes: 7)], bestID: "best")
        XCTAssertEqual(group.suggestedIDs, ["extra"])
        XCTAssertEqual(group.suggestedBytes, 7)
    }

    func testBlurryIgnoresScreenshotsAndLowResolutionPreviews() {
        let items = [photo("soft"), photo("softer"), photo("crisp"), photo("cloud"), photo("shot", screenshot: true)]
        let ids = Grouping.blurry(items, ["soft": sig(0, sharpness: 5), "softer": sig(0, sharpness: 2), "crisp": sig(0, sharpness: 30),
                                          "cloud": sig(0, sharpness: nil), "shot": sig(0, sharpness: 1)])
        XCTAssertEqual(ids, ["softer", "soft"])
    }

    func testRemovingShrinksGroupsAndPicksANewBest() {
        let a = photo("a"), b = photo("b", width: 2000, height: 1500), c = photo("c", width: 1000, height: 750)
        let report = LibraryReport(items: [a, b, c], duplicates: [PhotoGroup(id: "g", kind: .duplicate, items: [a, b, c], bestID: "a")], similar: [], blurryIDs: ["c"])
        let left = report.removing(["a"])
        XCTAssertEqual(left.duplicates[0].bestID, "b")
        XCTAssertEqual(left.suggestedBytes, 1000)
        let done = left.removing(["c"])
        XCTAssertTrue(done.duplicates.isEmpty)
        XCTAssertTrue(done.blurry.isEmpty)
        XCTAssertEqual(done.items.map(\.id), ["b"])
    }

    func testSuggestedBytesCountsEachPhotoOnce() {
        let a = photo("a"), b = photo("b", bytes: 50)
        let g = PhotoGroup(id: "g", kind: .duplicate, items: [a, b], bestID: "a"), h = PhotoGroup(id: "h", kind: .similar, items: [a, b], bestID: "a")
        XCTAssertEqual(LibraryReport(items: [a, b], duplicates: [g], similar: [h]).suggestedBytes, 50)
    }

    func testEmptyLibrary() {
        XCTAssertEqual(Grouping.report([], [:]), LibraryReport())
        XCTAssertTrue(Months.piles([]).isEmpty)
    }
}

final class MonthsTests: XCTestCase {
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }

    func testMonthsAreNewestFirstAndUndatedPhotosAreSkipped() {
        func day(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }
        let items = [MediaItem(id: "nov", created: day("2026-11-30")), MediaItem(id: "dec1", created: day("2026-12-01")),
                     MediaItem(id: "dec9", created: day("2026-12-09")), MediaItem(id: "none")]
        let piles = Months.piles(items, calendar: utc)
        XCTAssertEqual(piles.map(\.id), ["2026-12", "2026-11"])
        XCTAssertEqual(piles[0].items.map(\.id), ["dec9", "dec1"])
    }

    func testDecisionsUndoOnlyWithinTheMonthAndSurviveSaving() throws {
        let month = [MediaItem(id: "a"), MediaItem(id: "b")]
        var d = Decisions()
        d.decide("a", .remove); d.decide("b", .keep); d.decide("other", .remove)
        XCTAssertTrue(d.next(in: month).isEmpty)
        XCTAssertEqual(d.setAside(in: month).map(\.id), ["a"])
        XCTAssertEqual(d.undo(in: ["a", "b"]), "b")
        XCTAssertEqual(d.next(in: month).map(\.id), ["b"])
        XCTAssertEqual(d["other"], .remove)
        XCTAssertEqual(try JSONDecoder().decode(Decisions.self, from: JSONEncoder().encode(d)), d)
        d.forget(["a"])
        XCTAssertNil(d["a"])
        XCTAssertNil(d.undo(in: ["a", "b"]))
    }

    func testShrinkIsOnlyWorthItAboveATenth() {
        XCTAssertTrue(Shrink(before: 100, after: 60).isWorthIt)
        XCTAssertFalse(Shrink(before: 100, after: 95).isWorthIt)
        XCTAssertFalse(Shrink(before: 0, after: 10).isWorthIt)
        XCTAssertEqual(Shrink(before: 10, after: 20).saved, 0)
    }
}
