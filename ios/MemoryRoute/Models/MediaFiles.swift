import UIKit
import ImageIO

/// 앱에 저장하는 미리보기 파일. 원본과 달리 다시 만들 수 없을 수 있어 Application Support에 둔다.
struct MediaFiles: Sendable {
    static let shared = MediaFiles(folder: URL.applicationSupportDirectory.appending(path: "Previews"))

    let folder: URL

    func url(_ fileName: String) -> URL { folder.appending(path: fileName) }

    /// 모두 저장하거나 하나도 남기지 않는다.
    func write(_ previews: [Data]) throws -> [String] {
        try Self.checkSpace(for: previews.reduce(0) { $0 + $1.count })
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var names: [String] = []
        do {
            for preview in previews {
                let name = UUID().uuidString + ".jpg"
                try preview.write(to: url(name), options: .atomic)
                names.append(name)
            }
        } catch {
            remove(names)
            throw error
        }
        return names
    }

    /// 백업에서 꺼낸 미리보기를 이름 그대로 넣는다. 모두 넣거나 하나도 남기지 않는다.
    func copy(_ names: Set<String>, from source: URL) throws -> [String] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var copied: [String] = []
        do {
            for name in names {
                try FileManager.default.copyItem(at: source.appending(path: name), to: url(name))
                copied.append(name)
            }
        } catch {
            remove(copied)
            throw error
        }
        return copied
    }

    /// 지우지 못한 파일은 다음 실행 때 정리한다.
    func remove(_ fileNames: [String]) {
        for name in fileNames { try? FileManager.default.removeItem(at: url(name)) }
    }

    func removeAll(except used: Set<String>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        remove(names.filter { !used.contains($0) })
    }

    static func checkSpace(for bytes: Int) throws {
        let values = try? URL.applicationSupportDirectory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        guard let values else { return }
        let free = max(values.volumeAvailableCapacityForImportantUsage ?? 0,
                       Int64(values.volumeAvailableCapacity ?? 0))
        // DB가 커질 여유까지 남긴다.
        let needed = Int64(bytes) + 20_000_000
        if free < needed { throw NotEnoughSpace(needed: needed) }
    }

    struct NotEnoughSpace: LocalizedError {
        let needed: Int64
        var errorDescription: String? {
            "저장 공간이 부족해요. \(needed.formatted(.byteCount(style: .file))) 이상 비운 뒤 다시 시도해 주세요."
        }
    }
}

enum Preview {
    static let maxPixel = 2048

    static func jpeg(_ image: UIImage) throws -> Data {
        guard let data = image.jpegData(compressionQuality: 0.75) else { throw CocoaError(.fileReadCorruptFile) }
        return data
    }

    /// 원본을 통째로 펼치지 않고 필요한 크기로만 읽는다.
    static func image(at url: URL, maxPixel: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
