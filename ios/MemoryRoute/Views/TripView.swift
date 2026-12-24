import SwiftData
import SwiftUI

/// 여행 하나의 기록 화면. 계획과 지도 탭은 이후 단계에서 추가한다.
struct TripView: View {
    private enum Sheet: Identifiable {
        case editTrip, newMoment
        var id: Self { self }
    }

    let trip: Trip
    @Query private var moments: [Moment]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: Sheet?
    @State private var isConfirmingDelete = false
    @State private var failure: String?

    init(trip: Trip) {
        self.trip = trip
        let tripID = trip.id
        _moments = Query(filter: #Predicate<Moment> { $0.trip?.id == tripID })
    }

    var body: some View {
        // 여행을 지운 직후 화면이 닫히는 동안에는 지워진 값을 읽지 않는다.
        if trip.isDeleted || trip.modelContext == nil {
            Color.ivory.ignoresSafeArea()
        } else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(trip.title)
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    if !trip.subtitle.isEmpty { Text(trip.subtitle) }
                    Text(Format.period(trip.period))
                        .font(.subheadline)
                        .foregroundStyle(Color.mutedInk)
                }
                ForEach(Timeline.sections(moments, period: trip.period)) { section in
                    SectionHeading(heading: section.id).padding(.top, 14)
                    ForEach(section.moments) { moment in
                        NavigationLink(value: moment) {
                            MomentCard(moment: moment, showsDate: section.id == .beforeTrip)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if moments.isEmpty {
                    ContentUnavailableView(
                        "아직 남긴 순간이 없어요", systemImage: "book.closed",
                        description: Text("지금 떠오르는 한 줄부터 적어 보세요."))
                        .padding(.top, 60)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .foregroundStyle(Color.ink)
        .background(Color.ivory)
        .overlay(alignment: .bottomTrailing) {
            FloatingButton(title: "순간 남기기", systemImage: "square.and.pencil") { sheet = .newMoment }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu("여행 메뉴", systemImage: "ellipsis") {
                Button("여행 수정", systemImage: "pencil") { sheet = .editTrip }
                Button("여행 삭제", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .editTrip: TripEditor(trip: trip)
            case .newMoment: MomentEditor(trip: trip, moment: nil)
            }
        }
        .alert("‘\(trip.title)’ 여행을 지울까요?", isPresented: $isConfirmingDelete) {
            Button("삭제", role: .destructive, action: deleteTrip)
            Button("취소", role: .cancel) {}
        } message: {
            Text("순간 \(moments.count)개와 사진·영상 \(moments.reduce(0) { $0 + $1.media.count })개의 기록도 함께 지워지고 되돌릴 수 없어요. 사진 앱의 원본은 지우지 않아요.")
        }
        .failureAlert($failure)
    }

    private func deleteTrip() {
        do {
            try context.deleteTrip(trip)
            dismiss()
        } catch {
            failure = error.localizedDescription
        }
    }
}

private struct SectionHeading: View {
    let heading: TimelineSection.Heading

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch heading {
            case .beforeTrip:
                title("여행 전")
            case .day(let number, let day):
                title("Day \(number)")
                Text(Format.day(day)).font(.subheadline).foregroundStyle(Color.mutedInk)
            case .date(let day):
                title(Format.day(day, year: true))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(.title3, design: .serif, weight: .bold))
    }
}

private struct MomentCard: View {
    let moment: Moment
    let showsDate: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let first = moment.sortedMedia.first {
                PreviewImage(fileName: first.previewFileName)
                    .frame(height: 220)
                    .overlay { if first.kind == .video { PlayBadge() } }
                    .overlay(alignment: .bottomTrailing) {
                        if moment.media.count > 1 {
                            Text("\(moment.media.count)개")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.55), in: .capsule)
                                .padding(10)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 12))
                    .padding(.bottom, 6)
                    .accessibilityElement()
                    .accessibilityLabel("사진·영상 \(moment.media.count)개")
            }
            HStack(alignment: .firstTextBaseline) {
                if !moment.placeName.isEmpty { Text(moment.placeName).font(.headline) }
                Spacer(minLength: 0)
                Text((showsDate ? Format.day(moment.localDay) + " " : "")
                     + Format.time(moment.capturedAt, in: moment.timeZone))
                    .font(.subheadline)
                    .foregroundStyle(Color.mutedInk)
            }
            if !moment.note.isEmpty {
                Text(moment.note)
                    .font(.system(.body, design: .serif))
                    .lineSpacing(4)
                    .multilineTextAlignment(.leading)
            }
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }
}
