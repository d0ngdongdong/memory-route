import SwiftData
import SwiftUI

/// 순간 하나를 크게 본다.
struct MomentView: View {
    let moment: Moment

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var opened: Media?
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var failure: String?

    var body: some View {
        // 지운 직후 화면이 닫히는 동안에는 지워진 값을 읽지 않는다.
        if moment.isDeleted || moment.modelContext == nil {
            Color.ivory.ignoresSafeArea()
        } else {
            content
        }
    }

    private var content: some View {
        let media = moment.sortedMedia
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    if !moment.placeName.isEmpty {
                        Text(moment.placeName)
                            .font(.system(.title, design: .serif, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text("\(Format.day(moment.localDay, year: true)) \(Format.time(moment.capturedAt, in: moment.timeZone)) · \(Format.city(moment.timeZone))")
                        .font(.subheadline)
                        .foregroundStyle(Color.mutedInk)
                    if let location = moment.location {
                        Label(location.address.isEmpty ? "위치 저장됨" : location.address, systemImage: "mappin")
                            .font(.subheadline)
                            .foregroundStyle(Color.mutedInk)
                    }
                }
                if !moment.note.isEmpty {
                    Text(moment.note)
                        .font(.system(.title3, design: .serif))
                        .lineSpacing(6)
                        .textSelection(.enabled)
                }
                ForEach(Array(media.enumerated()), id: \.element.id) { index, item in
                    Button { opened = item } label: {
                        PreviewImage(fileName: item.previewFileName)
                            .frame(height: 280)
                            .overlay { if item.kind == .video { PlayBadge() } }
                            .clipShape(.rect(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.kind == .video ? "영상" : "사진") \(index + 1)/\(media.count)")
                    .accessibilityHint("크게 보기")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .foregroundStyle(Color.ink)
        .background(Color.ivory)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu("순간 메뉴", systemImage: "ellipsis") {
                Button("순간 수정", systemImage: "pencil") { isEditing = true }
                Button("순간 삭제", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            if let trip = moment.trip { MomentEditor(trip: trip, moment: moment) }
        }
        .fullScreenCover(item: $opened) { MediaViewer(media: media, selection: $0.id) }
        .alert("이 순간을 지울까요?", isPresented: $isConfirmingDelete) {
            Button("삭제", role: .destructive, action: delete)
            Button("취소", role: .cancel) {}
        } message: {
            Text(media.isEmpty ? "되돌릴 수 없어요."
                 : "사진·영상 \(media.count)개의 기록도 지워지고 되돌릴 수 없어요. 사진 앱의 원본은 지우지 않아요.")
        }
        .failureAlert($failure)
    }

    private func delete() {
        do {
            try context.deleteMoment(moment)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}
