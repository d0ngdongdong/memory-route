import SwiftData
import SwiftUI

/// 여행 하나의 계획, 기록, 지도.
struct TripView: View {
    private enum Sheet: Identifiable {
        case editTrip, newMoment
        var id: Self { self }
    }

    private enum Tab: String, CaseIterable {
        case plan = "계획", log = "기록", map = "지도"
    }

    let trip: Trip
    @Query private var moments: [Moment]
    @Query private var blocks: [PlanBlock]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab?
    @State private var mapSelection: MapSelection?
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

    /// 여행 중에는 기간 대신 오늘이 며칠째인지 보여준다.
    private var status: String {
        let today = LocalDay(.now, in: .current)
        guard let period = trip.period, (period.start...period.end).contains(today) else { return Format.period(trip.period) }
        return "여행 중 · Day \(today.days(since: period.start) + 1)"
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(trip.title)
                .font(.system(.title, design: .serif, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            if !trip.subtitle.isEmpty { Text(trip.subtitle).font(.subheadline) }
            Text(status)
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
                        .contextMenu {
                            if moment.location != nil {
                                Button("지도에서 보기", systemImage: "map") {
                                    mapSelection = .moment(moment.id)
                                    tab = .map
                                }
                            }
                        }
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
            case .map:
                TripMap(
                    trip: trip, route: TripRoute(moments: moments, blocks: blocks, period: trip.period),
                    selection: $mapSelection)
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

/// 사진을 크게, 메모를 짧은 일기처럼 보여준다.
private struct MomentCard: View {
    let moment: Moment
    let showsDate: Bool

    var body: some View {
        let media = moment.sortedMedia
        VStack(alignment: .leading, spacing: 10) {
            if let first = media.first {
                VStack(spacing: 6) {
                    photo(first).frame(height: 220)
                    if media.count > 1 { thumbnails(Array(media.dropFirst())) }
                }
                .accessibilityElement()
                .accessibilityLabel("사진·영상 \(media.count)개")
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if !moment.placeName.isEmpty {
                        Text(moment.placeName).font(.headline)
                    } else if let location = moment.location, !location.address.isEmpty {
                        Label(location.address, systemImage: "mappin")
                            .font(.footnote)
                            .foregroundStyle(Color.mutedInk)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    Spacer(minLength: 0)
                    Text((showsDate ? Format.day(moment.localDay) + " " : "")
                         + Format.time(moment.capturedAt, in: moment.timeZone))
                        .font(.footnote)
                        .foregroundStyle(Color.mutedInk)
                        .layoutPriority(1)
                }
                if !moment.note.isEmpty {
                    Text(moment.note)
                        .font(.system(.body, design: .serif))
                        .lineSpacing(4)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 6)
            .padding(.top, media.isEmpty ? 4 : 0)
            .padding(.bottom, 4)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.paper, in: .rect(cornerRadius: 18))
        .shadow(color: Color.ink.opacity(0.08), radius: 8, y: 3)
        .accessibilityElement(children: .combine)
    }

    private func photo(_ media: Media, maxPixel: Int = 1200) -> some View {
        PreviewImage(fileName: media.previewFileName, maxPixel: maxPixel)
            .overlay { if media.kind == .video { PlayBadge().scaleEffect(maxPixel < 1200 ? 0.6 : 1) } }
            .clipShape(.rect(cornerRadius: 12))
    }

    /// 나머지 사진은 세 장까지 작게 놓고, 더 있으면 마지막 장에 남은 수를 적는다.
    private func thumbnails(_ rest: [Media]) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(rest.prefix(3).enumerated()), id: \.element.id) { index, item in
                photo(item, maxPixel: 400)
                    .frame(height: 76)
                    .overlay {
                        if index == 2, rest.count > 3 {
                            Text("+\(rest.count - 3)")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.black.opacity(0.5), in: .rect(cornerRadius: 12))
                        }
                    }
            }
        }
    }
}
