// Request handling adapted from Sift (https://github.com/ModernAmusements/sift), MIT License,
// Copyright (c) 2026 Sift contributors.
import AVFoundation
import Photos
import UIKit

final class PhotoKitSource: PhotoSource, @unchecked Sendable {
    private let lock = NSLock()
    private var assets: [String: PHAsset] = [:]

    var access: PhotoAccess { Self.map(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }
    func requestAccess() async -> PhotoAccess { Self.map(await PHPhotoLibrary.requestAuthorization(for: .readWrite)) }

    private static func map(_ status: PHAuthorizationStatus) -> PhotoAccess {
        switch status {
        case .authorized: .full
        case .limited: .limited
        case .notDetermined: .unknown
        default: .denied
        }
    }

    func items(progress: @escaping @Sendable (Double) -> Void) async -> [MediaItem] {
        await Task.detached(priority: .userInitiated) { [self] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let result = PHAsset.fetchAssets(with: options)
            var fetched: [String: PHAsset] = [:]
            var items: [MediaItem] = []
            items.reserveCapacity(result.count)
            for index in 0..<result.count {
                if Task.isCancelled { break }
                let asset = result.object(at: index)
                guard asset.mediaType == .image || asset.mediaType == .video else { continue }
                fetched[asset.localIdentifier] = asset
                autoreleasepool { items.append(Self.item(asset)) }
                if index % 50 == 0 { progress(Double(index) / Double(result.count)) }
            }
            lock.withLock { assets = fetched }
            return items
        }.value
    }

    private static func item(_ asset: PHAsset) -> MediaItem {
        MediaItem(id: asset.localIdentifier, created: asset.creationDate, modified: asset.modificationDate,
                  kind: asset.mediaType == .video ? .video : .photo,
                  isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot), isFavorite: asset.isFavorite,
                  width: asset.pixelWidth, height: asset.pixelHeight, duration: asset.duration, bytes: bytes(asset))
    }

    /// PhotoKit has no public size property. The resources carry one in practice; when it is missing the app says
    /// "Size unknown" instead of inventing a number. A Live Photo counts its photo and its video.
    private static func bytes(_ asset: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: asset).reduce(0) { total, resource in
            guard resource.responds(to: NSSelectorFromString("fileSize")), let size = resource.value(forKey: "fileSize") as? NSNumber else { return total }
            return total + size.int64Value
        }
    }

    private func asset(_ id: String) -> PHAsset? {
        if let known = lock.withLock({ assets[id] }) { return known }
        return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    func image(_ id: String, maxPixel: CGFloat) async -> LoadedImage? {
        guard let asset = asset(id) else { return nil }
        if let full = await request(asset, maxPixel, .highQualityFormat) { return LoadedImage(image: full, isFull: true) }
        guard let preview = await request(asset, maxPixel, .fastFormat) else { return nil }
        return LoadedImage(image: preview, isFull: CGFloat(max(preview.width, preview.height)) >= min(maxPixel, 384))
    }

    private func request(_ asset: PHAsset, _ maxPixel: CGFloat, _ mode: PHImageRequestOptionsDeliveryMode) async -> CGImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = mode
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
        let once = Once<CGImage?>()
        return await withCheckedContinuation { continuation in
            once.set(continuation)
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: maxPixel, height: maxPixel),
                                                  contentMode: .aspectFit, options: options) { image, _ in
                once.resume(image.flatMap(Self.upright))
            }
        }
    }

    private static func upright(_ image: UIImage) -> CGImage? {
        if image.imageOrientation == .up, let cg = image.cgImage { return cg }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }

    func delete(_ ids: [String]) async throws -> Bool {
        let found = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard found.count > 0 else { return true }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(found) }
            return true
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return false
        }
    }

    func stillExisting(_ ids: [String]) async -> Set<String> {
        await Task.detached {
            var found = Set<String>()
            PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in found.insert(asset.localIdentifier) }
            return found
        }.value
    }

    func video(_ id: String, progress: @escaping @Sendable (Double) -> Void) async throws -> AVAsset {
        guard let asset = asset(id) else { throw SwathError(message: "This video is no longer in your library.") }
        let options = PHVideoRequestOptions()
        options.version = .current
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.progressHandler = { value, _, _, _ in progress(value) }
        let once = Once<Result<AVAsset, Error>>()
        return try await withCheckedContinuation { continuation in
            once.set(continuation)
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { video, _, info in
                once.resume(video.map { .success($0) } ?? .failure((info?[PHImageErrorKey] as? Error)
                    ?? SwathError(message: "Swath could not open this video. Check your connection if it is stored in iCloud.")))
            }
        }.get()
    }

    func saveCopy(_ file: URL, of id: String) async throws {
        guard let original = asset(id) else { throw SwathError(message: "The original video is gone, so the copy was not saved.") }
        let albums = PHAssetCollection.fetchAssetCollectionsContaining(original, with: .album, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            guard let request = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file),
                  let placeholder = request.placeholderForCreatedAsset else { return }
            request.creationDate = original.creationDate
            request.location = original.location
            request.isFavorite = original.isFavorite
            albums.enumerateObjects { album, _, _ in
                guard album.canPerform(.addContent) else { return }
                PHAssetCollectionChangeRequest(for: album)?.addAssets([placeholder] as NSArray)
            }
        }
    }
}

/// Resumes a continuation at most once: PhotoKit may call its handler more than one time.
final class Once<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?
    func set(_ c: CheckedContinuation<T, Never>) { lock.withLock { continuation = c } }
    func resume(_ value: T) {
        let c = lock.withLock { () -> CheckedContinuation<T, Never>? in defer { continuation = nil }; return continuation }
        c?.resume(returning: value)
    }
}
