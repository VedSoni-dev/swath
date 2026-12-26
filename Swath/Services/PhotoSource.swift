import AVFoundation
import UIKit

enum PhotoAccess { case unknown, full, limited, denied }

struct LoadedImage: @unchecked Sendable { let image: CGImage; let isFull: Bool }

struct SwathError: LocalizedError { let message: String; var errorDescription: String? { message } }

/// Where photos come from. The iPhone app uses PhotoKit; the Mac development build uses a folder of samples.
protocol PhotoSource: AnyObject, Sendable {
    var access: PhotoAccess { get }
    func requestAccess() async -> PhotoAccess
    func items(progress: @escaping @Sendable (Double) -> Void) async -> [MediaItem]
    /// Never downloads from iCloud.
    func image(_ id: String, maxPixel: CGFloat) async -> LoadedImage?
    /// Asks iOS to move items to Recently Deleted. iOS shows its own confirmation. False: the person said no.
    func delete(_ ids: [String]) async throws -> Bool
    func stillExisting(_ ids: [String]) async -> Set<String>
    /// Downloads the original from iCloud when it is not on the phone.
    func video(_ id: String, progress: @escaping @Sendable (Double) -> Void) async throws -> AVAsset
    /// Saves a smaller copy next to the original, with the same date, place, favorite mark and albums.
    func saveCopy(_ file: URL, of id: String) async throws
}
