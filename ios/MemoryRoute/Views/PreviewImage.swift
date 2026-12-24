import SwiftUI

/// 저장된 미리보기를 화면 크기에 맞게 읽어 채운다.
struct PreviewImage: View {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 80_000_000
        return cache
    }()

    let fileName: String
    var maxPixel = 1200
    var contentMode = ContentMode.fill

    @State private var image: UIImage?
    @State private var isMissing = false

    var body: some View {
        Color.ink.opacity(contentMode == .fill ? 0.08 : 0)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
                } else if isMissing {
                    Image(systemName: "photo").font(.title).foregroundStyle(Color.mutedInk)
                }
            }
            .clipped()
            .contentShape(.rect)
            .task(id: fileName) { await load() }
    }

    private func load() async {
        let key = "\(fileName)-\(maxPixel)" as NSString
        if let cached = Self.cache.object(forKey: key) {
            image = cached
            return
        }
        let url = MediaFiles.shared.url(fileName)
        let size = maxPixel
        let loaded = await Task.detached(priority: .userInitiated) { Preview.image(at: url, maxPixel: size) }.value
        if let loaded {
            Self.cache.setObject(loaded, forKey: key, cost: Int(loaded.size.width * loaded.size.height * 4))
        }
        image = loaded
        isMissing = loaded == nil
    }
}

struct PlayBadge: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.title2)
            .foregroundStyle(.white)
            .padding(16)
            .background(.black.opacity(0.5), in: .circle)
            .accessibilityHidden(true)
    }
}
