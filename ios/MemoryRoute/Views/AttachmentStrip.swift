import PhotosUI
import SwiftUI

/// 편집 중인 사진이나 영상 하나.
struct Attachment: Identifiable {
    enum State {
        case existing(Media)
        case loading
        case ready(ImportedMedia, UIImage)
        case failed(String)
    }

    let id: UUID
    var item: PhotosPickerItem?
    var state: State

    var isLoading: Bool { if case .loading = state { true } else { false } }
    var isFailed: Bool { if case .failed = state { true } else { false } }

    var input: MomentInput.MediaItem? {
        switch state {
        case .existing(let media): .existing(media)
        case .ready(let imported, _): .new(imported)
        case .loading, .failed: nil
        }
    }

    var assetID: String? {
        if case .existing(let media) = state { media.localAssetID } else { item?.itemIdentifier }
    }
}

struct AttachmentStrip: View {
    static let limit = 10

    @Binding var attachments: [Attachment]
    @State private var isPicking = false
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(attachments) { tile($0) }
                if attachments.count < Self.limit {
                    Button {
                        Task {
                            await PhotoLibrary.requestAccess()
                            isPicking = true
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "photo.badge.plus").font(.title2)
                            Text("사진·영상").font(.caption)
                        }
                        .frame(width: 96, height: 96)
                        .background(Color.brown80.opacity(0.1), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.brown80)
                    .accessibilityLabel("사진·영상 추가")
                }
            }
            .padding(.vertical, 6)
        }
        .photosPicker(
            isPresented: $isPicking, selection: $picked,
            maxSelectionCount: max(1, Self.limit - attachments.count), selectionBehavior: .ordered,
            matching: .any(of: [.images, .videos]), photoLibrary: .shared())
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            add(items)
        }
    }

    private func tile(_ attachment: Attachment) -> some View {
        ZStack {
            Color.ink.opacity(0.08)
            switch attachment.state {
            case .existing(let media):
                PreviewImage(fileName: media.previewFileName, maxPixel: 400)
                if media.kind == .video { videoMark }
            case .loading:
                ProgressView()
            case .ready(let imported, let image):
                Image(uiImage: image).resizable().scaledToFill()
                if imported.kind == .video { videoMark }
            case .failed:
                Button { retry(attachment.id) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                        Text("다시 시도").font(.caption)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.red)
            }
        }
        .frame(width: 96, height: 96)
        .clipShape(.rect(cornerRadius: 14))
        .overlay(alignment: .topTrailing) {
            Button("빼기", systemImage: "xmark.circle.fill") {
                attachments.removeAll { $0.id == attachment.id }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, .black.opacity(0.6))
            .buttonStyle(.plain)
            .frame(width: 44, height: 44, alignment: .topTrailing)
            .padding(4)
            .contentShape(.rect)
        }
    }

    private var videoMark: some View {
        Image(systemName: "video.fill")
            .font(.caption)
            .foregroundStyle(.white)
            .shadow(radius: 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(8)
            .accessibilityLabel("영상")
    }

    private func add(_ items: [PhotosPickerItem]) {
        let known = Set(attachments.compactMap(\.assetID))
        let new = items
            .filter { $0.itemIdentifier.map { !known.contains($0) } ?? true }
            .map { Attachment(id: UUID(), item: $0, state: .loading) }
        attachments += new
        // 메모리를 아끼려고 하나씩 읽는다.
        Task { for attachment in new { await load(attachment.id) } }
    }

    private func retry(_ id: UUID) {
        guard let index = attachments.firstIndex(where: { $0.id == id }) else { return }
        attachments[index].state = .loading
        Task { await load(id) }
    }

    private func load(_ id: UUID) async {
        guard let item = attachments.first(where: { $0.id == id })?.item else { return }
        let state: Attachment.State
        do {
            let imported = try await PhotoLibrary.importItem(item)
            let small = await UIImage(data: imported.preview)?
                .byPreparingThumbnail(ofSize: CGSize(width: 400, height: 400))
            state = .ready(imported, small ?? UIImage())
        } catch {
            state = .failed(error.localizedDescription)
        }
        // 읽는 동안 뺀 항목은 되살리지 않는다.
        if let index = attachments.firstIndex(where: { $0.id == id }) { attachments[index].state = state }
    }
}
