import SwiftData
import SwiftUI

/// 여행 하나의 계획과 기록. 지도 탭은 이후 단계에서 추가한다.
struct TripView: View {
    private enum Sheet: Identifiable {
        case editTrip, newMoment
        var id: Self { self }
    }

    private enum Tab: String, CaseIterable {
        case plan = "계획", log = "기록"
    }

    let trip: Trip
    @Query private var moments: [Moment]
    @Query private var blocks: [PlanBlock]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab?
    @State private var sheet: Sheet?
    @State private var isConfirmingDelete = false
    @State private var failure: String?

    init(trip: Trip) {
        self.trip = trip
        let tripID = trip.id
        _moments = Query(filter: #Predicate<Moment> { $0.trip?.id == tripID })
        _blocks = Query(filter: #Predicate<PlanBlock> { $0.trip?.id == tripID })
    }

    var body: some View {
        // 여행을 지운 직후 화면이 닫히는 동안에는 지워진 값을 읽지 않는다.
        if trip.isDeleted || trip.modelContext == nil {
            Color.ivory.ignoresSafeArea()
        } else {
            content
        }
    }

    /// 기간이 없거나 출발 전이면 계획을, 여행 중이거나 다녀온 뒤에는 기록을 먼저 연다.
    private var firstTab: Tab {
        guard let period = trip.period else { return .plan }
        return LocalDay(.now, in: .current) < period.start ? .plan : .log
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(trip.title)
                .font(.system(.title, design: .serif, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            if !trip.subtitle.isEmpty { Text(trip.subtitle).font(.subheadline) }
            Text(Format.period(trip.period))
                .font(.subheadline)
                .foregroundStyle(Color.mutedInk)
            Picker("여행 화면", selection: Binding { tab ?? firstTab } set: { tab = $0 }) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            .padding(.top, 8)
        }
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var log: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                NextPlan(blocks: blocks, period: trip.period)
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
        .overlay(alignment: .bottomTrailing) {
            FloatingButton(title: "순간 남기기", systemImage: "square.and.pencil") { sheet = .newMoment }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            header
            switch tab ?? firstTab {
            case .plan: PlanView(trip: trip, blocks: blocks)
            case .log: log
            }
        }
        .background(Color.ivory)
        // 여는 동안 기간을 고쳐도 보던 탭을 지킨다.
        .onAppear { if tab == nil { tab = firstTab } }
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
            Text("계획 블록 \(blocks.count)개, 순간 \(moments.count)개와 사진·영상 \(moments.reduce(0) { $0 + $1.media.count })개의 기록도 함께 지워지고 되돌릴 수 없어요. 사진 앱의 원본은 지우지 않아요.")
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

/// 여행 중에 오늘 남은 다음 일정을 알려준다.
private struct NextPlan: View {
    let blocks: [PlanBlock]
    let period: TripPeriod?

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            if let next = PlanLayout.next(in: blocks, period: period, now: timeline.date) {
                HStack(spacing: 12) {
                    Text(next.row.time?.rawValue ?? "").font(.headline)
                    Text(next.row.block.displayTitle + (next.row.part == .end ? " 체크아웃" : ""))
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    Text("다음 일정").font(.footnote)
                }
                .foregroundStyle(Color(red: 0x26 / 255, green: 0x3D / 255, blue: 0x4B / 255))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color(red: 0xC7 / 255, green: 0xDC / 255, blue: 0xE8 / 255), in: .rect(cornerRadius: 16))
                .accessibilityElement(children: .combine)
            }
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
