import AVFoundation
import Contacts
import ImageIO
import XCTest

/// Runs the real analyzer, with Apple's Vision, on the sample library from scripts/make-fixtures.swift.
final class RealImageTests: XCTestCase {
    private static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/fixtures")

    private func library() async throws -> ([MediaItem], [String: Signature]) {
        let source = SampleSource(folder: Self.folder)
        let items = await source.items { _ in }
        try XCTSkipIf(items.isEmpty, "run: swift scripts/make-fixtures.swift build/fixtures")
        var signatures: [String: Signature] = [:]
        for item in items where item.kind == .photo && !item.isScreenshot {
            let image = await source.image(item.id, maxPixel: 512)
            signatures[item.id] = Analyzer.signature(try XCTUnwrap(image).image, isFull: true)
        }
        return (items, signatures)
    }

    func testSampleLibraryIsSortedAsAPersonWould() async throws {
        let (items, sigs) = try await library()
        for (id, s) in sigs.sorted(by: { $0.key < $1.key }) { print("SHARP", id, s.sharpness ?? -1, s.print.count) }
        let ids = sigs.keys.sorted()
        for (i, a) in ids.enumerated() { for b in ids[(i + 1)...] {
            let d = Grouping.distance(sigs[a]!.print, sigs[b]!.print) ?? -1
            if d < 0.75 { print("DIST", a, b, d, "hash", Grouping.hamming(sigs[a]!.hash, sigs[b]!.hash), "mosaic", Grouping.mosaicDistance(sigs[a]!.mosaic, sigs[b]!.mosaic)) }
        } }
        let report = Grouping.report(items, sigs)
        XCTAssertEqual(Set(report.duplicates.map { Set($0.items.map(\.id)) }), [["tower.jpg", "tower-saved-again.jpg"], ["city.jpg", "city-from-chat.jpg"]])
        XCTAssertEqual(Set(report.similar.map { Set($0.items.map(\.id)) }),
                       [["cake-1.jpg", "cake-2.jpg", "cake-3.jpg", "cake-4.jpg"], ["cat-1.jpg", "cat-2.jpg", "cat-3.jpg"], ["daisies-1.jpg", "daisies-2.jpg"]])
        XCTAssertEqual(Set(report.similar.map(\.bestID)), ["cake-2.jpg", "cat-2.jpg", "daisies-1.jpg"])
        XCTAssertEqual(Set(report.blurryIDs), ["blurry-desk.jpg", "blurry-lake.jpg"])
        XCTAssertEqual(report.screenshots.count, 4)
        XCTAssertEqual(report.largeVideos.map(\.id), ["video-traffic.mov", "video-shore.mov"])
    }

    func testVideoGetsSmallerAndKeepsItsLength() async throws {
        let source = Self.folder.appendingPathComponent("video-shore.mov")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: source.path))
        for quality in VideoQuality.allCases {
            let out = try await VideoShrinker.shrink(AVURLAsset(url: source), quality: quality) { _ in }
            defer { try? FileManager.default.removeItem(at: out) }
            let result = Shrink(before: VideoShrinker.size(source), after: VideoShrinker.size(out))
            print("SHRINK", quality.rawValue, result.before, result.after)
            let duration = try await AVURLAsset(url: out).load(.duration).seconds
            XCTAssertEqual(duration, 9, accuracy: 0.2)
            if quality != .same { XCTAssertTrue(result.isWorthIt) }
        }
    }

    func testBackupCanBeReadBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cards = SampleContacts.make()
        let url = try ContactBackup.write(cards, to: folder)
        let second = try ContactBackup.write(cards, to: folder)
        XCTAssertNotEqual(url, second, "a backup never overwrites another")
        let back = try CNContactVCardSerialization.contacts(with: Data(contentsOf: url))
        XCTAssertEqual(back.count, cards.count)
        XCTAssertEqual(back.first { $0.familyName == "Delgado" }?.emailAddresses.first?.value, "rosa@example.com")
        XCTAssertTrue(back.contains { $0.postalAddresses.first?.value.street == "12 Alder Lane" })
    }

    func testCacheForgetsEditedPhotos() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var item = MediaItem(id: "a", modified: Date(timeIntervalSince1970: 1))
        let cache = SignatureCache(url: url)
        await cache.store(Signature(hash: 7, sharpness: 1, print: [1], mosaic: [], face: nil), for: item)
        await cache.save(keeping: ["a"])
        let again = SignatureCache(url: url)
        let kept = await again.signature(for: item)
        XCTAssertEqual(kept?.hash, 7)
        item.modified = Date(timeIntervalSince1970: 2)
        let edited = await again.signature(for: item)
        XCTAssertNil(edited)
    }
}
