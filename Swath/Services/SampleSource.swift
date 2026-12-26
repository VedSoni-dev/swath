#if DEBUG
import AVFoundation
import Contacts
import ImageIO
import UIKit

/// A folder of sample files that behaves like a photo library. The Mac development build always uses it, so developing
/// Swath never touches the developer's own photos. "Deleting" only hides a file for the rest of the run.
final class SampleSource: PhotoSource, @unchecked Sendable {
    private let folder: URL
    private var hidden = Set<String>()
    init(folder: URL) { self.folder = folder }

    var access: PhotoAccess { .full }
    func requestAccess() async -> PhotoAccess { .full }

    func items(progress: @escaping @Sendable (Double) -> Void) async -> [MediaItem] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        var out: [MediaItem] = []
        for file in files where !hidden.contains(file.lastPathComponent) {
            let bytes = Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            if file.pathExtension == "mov" {
                let asset = AVURLAsset(url: file)
                let duration = (try? await asset.load(.duration).seconds) ?? 0
                let day = Double(out.count)
                out.append(MediaItem(id: file.lastPathComponent, created: Date(timeIntervalSinceNow: -86_400 * (20 + day)), kind: .video,
                                     width: 1920, height: 1080, duration: duration, bytes: bytes))
            } else if let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                      let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any]
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
                out.append(MediaItem(id: file.lastPathComponent,
                                     created: (exif?[kCGImagePropertyExifDateTimeOriginal] as? String).flatMap(formatter.date),
                                     isScreenshot: file.lastPathComponent.hasPrefix("screenshot"),
                                     width: p[kCGImagePropertyPixelWidth] as? Int ?? 0, height: p[kCGImagePropertyPixelHeight] as? Int ?? 0, bytes: bytes))
            }
        }
        return out.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }
    }

    func image(_ id: String, maxPixel: CGFloat) async -> LoadedImage? {
        let url = folder.appendingPathComponent(id)
        if url.pathExtension == "mov" {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
            return (try? await generator.image(at: .zero).image).map { LoadedImage(image: $0, isFull: true) }
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options).map { LoadedImage(image: $0, isFull: true) }
    }

    func delete(_ ids: [String]) async throws -> Bool { hidden.formUnion(ids); return true }
    func stillExisting(_ ids: [String]) async -> Set<String> { Set(ids).subtracting(hidden) }
    func video(_ id: String, progress: @escaping @Sendable (Double) -> Void) async throws -> AVAsset { AVURLAsset(url: folder.appendingPathComponent(id)) }
    func saveCopy(_ file: URL, of id: String) async throws {}
}

enum SampleContacts {
    static func make() -> [CNMutableContact] {
        func card(_ given: String, _ family: String, phones: [String] = [], emails: [String] = [], org: String = "") -> CNMutableContact {
            let c = CNMutableContact()
            c.givenName = given; c.familyName = family; c.organizationName = org
            c.phoneNumbers = phones.map { CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: $0)) }
            c.emailAddresses = emails.map { CNLabeledValue(label: CNLabelHome, value: $0 as NSString) }
            return c
        }
        let rosa = card("Rosa", "Delgado", phones: ["(415) 555-0134"], emails: ["rosa@example.com"], org: "Northside Clinic")
        let home = CNMutablePostalAddress()
        home.street = "12 Alder Lane"; home.city = "Oakland"; home.state = "CA"
        let rosa2 = card("Rosa", "", phones: ["+1 415 555 0134"])
        rosa2.postalAddresses = [CNLabeledValue(label: CNLabelHome, value: home)]
        rosa2.birthday = DateComponents(month: 4, day: 9)
        return [rosa, rosa2,
                card("Theo", "Marsh", phones: ["212-555-0187"]), card("Theo", "Marsh", emails: ["theo.marsh@example.com"]),
                card("Priya", "Nair", phones: ["646-555-0110"], emails: ["priya@example.com"]),
                card("P.", "Nair", emails: ["Priya@Example.com"]),
                // One landline, two people. These must stay apart.
                card("June", "Okafor", phones: ["503-555-0162"]), card("Walter", "Okafor", phones: ["503-555-0162"]),
                card("Mika", "Sorensen", phones: ["303-555-0175"])]
    }
}
#endif
