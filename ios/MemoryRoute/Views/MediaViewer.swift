import AVKit
import PhotosUI
import SwiftData
import SwiftUI

/// 사진 앱의 원본을 불러와 크게 보여준다. 불러오지 못하면 미리보기를 남긴다.
struct MediaViewer: View {
    let media: [Media]
    @State var selection: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TabView(selection: $selection) {
            ForEach(media) { item in
                OriginalPage(media: item, isVisible: item.id == selection).tag(item.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: media.count > 1 ? .always : .never))
        .background(.black)
        .ignoresSafeArea()
        .overlay(alignment: .topTrailing) {
            Button("닫기", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.5), in: .circle)
                .padding(.trailing, 16)
        }
    }
}

private struct OriginalPage: View {
    private enum Phase {
        case loading, photo(UIImage), video(AVPlayer), noAccess, missing, failed(String)
    }

    let media: Media
    let isVisible: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @State private var phase = Phase.loading
    @State private var isPicking = false
    @State private var picked: PhotosPickerItem?
    @State private var failure: String?

    var body: some View {
        ZStack {
            switch phase {
            case .photo(let image): ZoomableImage(image: image).accessibilityElement().accessibilityLabel("원본 사진")
            case .video(let player): VideoPlayer(player: player).padding(.vertical, 60)
            default: PreviewImage(fileName: media.previewFileName, maxPixel: Preview.maxPixel, contentMode: .fit)
            }
        }
        .overlay(alignment: .bottom) { message.padding(.bottom, 60) }
        .task(id: media.localAssetID) { await load() }
        .onChange(of: isVisible) { if !isVisible, case .video(let player) = phase { player.pause() } }
        .onDisappear { if case .video(let player) = phase { player.pause() } }
        .photosPicker(
            isPresented: $isPicking, selection: $picked,
            matching: media.kind == .video ? .videos : .images, photoLibrary: .shared())
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task { await relink(item) }
        }
        .failureAlert($failure)
    }

    @ViewBuilder private var message: some View {
        switch phase {
        case .photo, .video:
            EmptyView()
        case .loading:
            ProgressView().tint(.white).padding(14).background(.black.opacity(0.5), in: .circle)
        case .noAccess:
            notice("사진 접근을 허용하면 원본을 볼 수 있어요.", button: "설정 열기") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        case .missing:
            notice(media.kind == .video
                   ? "사진 앱에서 원본 영상을 찾지 못해 재생할 수 없어요."
                   : "사진 앱에서 원본을 찾지 못해 미리보기를 보여줘요.", button: "원본 다시 연결") { isPicking = true }
        case .failed(let reason):
            notice(reason, button: "다시 시도") { Task { await load() } }
        }
    }

    private func notice(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Text(text).font(.subheadline).multilineTextAlignment(.center)
            Button(button, action: action)
                .font(.headline)
                .frame(minHeight: 44)
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(.black.opacity(0.7), in: .rect(cornerRadius: 18))
        .padding(.horizontal, 24)
    }

    private func load() async {
        phase = .loading
        await PhotoLibrary.requestAccess()
        guard PhotoLibrary.canRead else {
            phase = .noAccess
            return
        }
        guard let asset = PhotoLibrary.asset(localID: media.localAssetID, cloudID: media.cloudAssetID) else {
            phase = .missing
            return
        }
        do {
            switch media.kind {
            case .photo: phase = .photo(try await PhotoLibrary.image(asset, maxPixel: 4096))
            case .video: phase = .video(AVPlayer(playerItem: AVPlayerItem(asset: try await PhotoLibrary.video(asset))))
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func relink(_ item: PhotosPickerItem) async {
        phase = .loading
        do {
            try context.relink(media, to: try await PhotoLibrary.importItem(item))
        } catch {
            failure = error.localizedDescription
        }
        await load()
    }
}

/// 두 손가락으로 확대하고, 두 번 눌러 확대와 원래 크기를 오간다.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomView { ZoomView() }
    func updateUIView(_ view: ZoomView, context: Context) { view.imageView.image = image }

    final class ZoomView: UIScrollView, UIScrollViewDelegate {
        let imageView = UIImageView()

        init() {
            super.init(frame: .zero)
            delegate = self
            maximumZoomScale = 5
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            imageView.contentMode = .scaleAspectFit
            addSubview(imageView)
            let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
            doubleTap.numberOfTapsRequired = 2
            addGestureRecognizer(doubleTap)
        }

        required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

        override func layoutSubviews() {
            super.layoutSubviews()
            if zoomScale == 1 {
                imageView.frame = bounds
                contentSize = bounds.size
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
            if zoomScale > 1 { return setZoomScale(1, animated: true) }
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }
}
