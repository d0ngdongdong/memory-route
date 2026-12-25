import AVFoundation
import CoreTransferable
import Photos
import PhotosUI
import SwiftUI

/// 사진 앱에서 원본을 찾고 읽는다. 원본 파일을 앱에 복사하지 않는다.
enum PhotoLibrary {
    enum Failure: LocalizedError {
        case network, unreadable

        var errorDescription: String? {
            switch self {
            case .network: "iCloud에서 내려받지 못했어요. 인터넷 연결을 확인해 주세요."
            case .unreadable: "이 항목을 불러오지 못했어요."
            }
        }
    }

    static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    static var canRead: Bool { status == .authorized || status == .limited }

    /// 아직 묻지 않았을 때만 권한을 묻는다.
    static func requestAccess() async {
        if status == .notDetermined { _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
    }

    /// 고른 항목의 미리보기와 연결 정보를 만든다. 권한이 없어도 미리보기는 만들 수 있다.
    nonisolated static func importItem(_ item: PhotosPickerItem) async throws -> ImportedMedia {
        do {
            if let id = item.itemIdentifier, canRead, let asset = asset(localID: id, cloudID: nil) {
                let longEdge = max(asset.pixelWidth, asset.pixelHeight)
                let image = try await image(asset, maxPixel: min(longEdge, Preview.maxPixel))
                let isVideo = asset.mediaType == .video
                let info = await info(asset)
                return ImportedMedia(
                    kind: isVideo ? .video : .photo, preview: try Preview.jpeg(image),
                    localAssetID: id, cloudAssetID: cloudID(for: id),
                    info: info, durationSeconds: isVideo ? asset.duration : nil)
            }
            let isPhoto = item.supportedContentTypes.contains { $0.conforms(to: .image) }
            if isPhoto {
                guard let photo = try await item.loadTransferable(type: PickedPhoto.self) else { throw Failure.unreadable }
                return ImportedMedia(kind: .photo, preview: photo.preview, localAssetID: item.itemIdentifier, info: photo.info)
            }
            guard let video = try await item.loadTransferable(type: PickedVideo.self) else { throw Failure.unreadable }
            return ImportedMedia(
                kind: .video, preview: video.preview, localAssetID: item.itemIdentifier,
                info: video.info, durationSeconds: video.seconds)
        } catch {
            throw friendly(error)
        }
    }

    /// 촬영 시간과 위치. 파일 속 시차를 읽지 못해도 사진 앱이 아는 값은 돌려준다.
    nonisolated static func info(_ asset: PHAsset) async -> PhotoInfo {
        // 위치가 있으면 시차 없이도 시간대를 찾을 수 있으니, 시차만 보려고 원본을 내려받지 않는다.
        let mayDownload = asset.location == nil
        var info = asset.mediaType == .video ? await videoInfo(asset) : await photoInfo(asset, mayDownload: mayDownload)
        info.instant = asset.creationDate ?? info.takenAt
        if let location = asset.location { info.coordinate = Coordinate(location.coordinate) }
        return info
    }

    private nonisolated static func photoInfo(_ asset: PHAsset, mayDownload: Bool) async -> PhotoInfo {
        let options = PHImageRequestOptions()
        options.version = .original
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = mayDownload
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                let source = data.flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
                continuation.resume(returning: source.map(PhotoInfo.init(imageSource:)) ?? PhotoInfo())
            }
        }
    }

    /// 영상은 커서 iPhone에 있을 때만 읽는다.
    private nonisolated static func videoInfo(_ asset: PHAsset) async -> PhotoInfo {
        guard let video = try? await video(asset, mayDownload: false) else { return PhotoInfo() }
        return await PhotoInfo(video: video)
    }

    /// 이 iPhone의 ID로 먼저 찾고, 없으면 iCloud 사진 ID로 찾는다.
    nonisolated static func asset(localID: String?, cloudID: String?) -> PHAsset? {
        if let localID,
           let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localID], options: nil).firstObject {
            return asset
        }
        guard let cloudID else { return nil }
        let key = PHCloudIdentifier(stringValue: cloudID)
        guard case .success(let id)? = PHPhotoLibrary.shared().localIdentifierMappings(for: [key])[key] else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    /// 사진 앱에서 원본을 찾지 못한 수.
    nonisolated static func missingCount(_ media: [BackupData.MediaRecord]) -> Int {
        media.count { asset(localID: $0.localAssetID, cloudID: $0.cloudAssetID) == nil }
    }

    /// 사진이나 영상의 대표 이미지.
    nonisolated static func image(_ asset: PHAsset, maxPixel: Int) async throws -> UIImage {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        return try await withCheckedThrowingContinuation { continuation in
            // highQualityFormat은 결과를 한 번만 돌려준다.
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: maxPixel, height: maxPixel),
                contentMode: .aspectFit, options: options
            ) { image, info in
                if let image {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: friendly(info?[PHImageErrorKey] as? Error))
                }
            }
        }
    }

    /// 사진 앱에 있는 영상을 그대로 재생할 수 있게 연다.
    nonisolated static func video(_ asset: PHAsset, mayDownload: Bool = true) async throws -> AVAsset {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = mayDownload
        options.deliveryMode = .automatic
        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { video, _, info in
                // 사진 앱이 만들어 넘겨준 뒤로는 받은 쪽에서만 쓴다.
                if let video {
                    nonisolated(unsafe) let received = video
                    continuation.resume(returning: received)
                } else {
                    continuation.resume(throwing: friendly(info?[PHImageErrorKey] as? Error))
                }
            }
        }
    }

    private nonisolated static func cloudID(for localID: String) -> String? {
        try? PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: [localID])[localID]?
            .get().stringValue
    }

    private nonisolated static func friendly(_ error: Error?) -> Failure {
        if let failure = error as? Failure { return failure }
        var current = error as NSError?
        while let error = current {
            if error.domain == NSURLErrorDomain { return .network }
            if error.domain == PHPhotosErrorDomain,
               [PHPhotosError.networkAccessRequired.rawValue, PHPhotosError.networkError.rawValue].contains(error.code) {
                return .network
            }
            current = error.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return .unreadable
    }
}

/// 사진 접근 권한이 없을 때 선택기가 잠시 빌려주는 파일에서 미리보기만 만든다.
private struct PickedPhoto: Transferable {
    let preview: Data
    let info: PhotoInfo

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            guard let image = Preview.image(at: received.file, maxPixel: Preview.maxPixel) else {
                throw PhotoLibrary.Failure.unreadable
            }
            let source = CGImageSourceCreateWithURL(received.file as CFURL, nil)
            return PickedPhoto(
                preview: try Preview.jpeg(image), info: source.map(PhotoInfo.init(imageSource:)) ?? PhotoInfo())
        }
    }
}

private struct PickedVideo: Transferable {
    let preview: Data
    let info: PhotoInfo
    let seconds: Double

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let asset = AVURLAsset(url: received.file)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: Preview.maxPixel, height: Preview.maxPixel)
            let frame = try await generator.image(at: .zero).image
            return PickedVideo(
                preview: try Preview.jpeg(UIImage(cgImage: frame)), info: await PhotoInfo(video: asset),
                seconds: try await asset.load(.duration).seconds)
        }
    }
}
