import Foundation
import SwiftData
import Testing
@testable import MemoryRoute

private let paris = TimeZone(identifier: "Europe/Paris")!
private let seoul = TimeZone(identifier: "Asia/Seoul")!

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }
private func day(_ value: String) -> LocalDay { LocalDay(rawValue: value)! }

@MainActor
struct PlanTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    /// 매번 저장 파일을 새로 열어 실제로 저장됐는지 본다.
    private func open() throws -> ModelContainer {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try Store.open(at: folder.appending(path: "test.store"))
    }

    private func trip(in context: ModelContext, period: TripPeriod? = nil) throws -> Trip {
        let trip = Trip(title: "파리", period: period)
        context.insert(trip)
        try context.save()
        return trip
    }

    private let april = TripPeriod(start: day("2026-04-12"), end: day("2026-04-14"))

    @discardableResult
    private func add(
        _ title: String, _ dayValue: String? = nil, _ time: String? = nil, kind: BlockKind = .place, to trip: Trip
    ) throws -> PlanBlock {
        var draft = BlockDraft(kind: kind, title: title)
        draft.start.day = dayValue.map(day)
        draft.start.time = time.flatMap(LocalTime.init(rawValue:))
        return try trip.modelContext!.saveBlock(nil, in: trip, draft)
    }

    private func layout(_ trip: Trip) -> PlanLayout {
        PlanLayout(blocks: trip.blocks, period: trip.period, extraDays: trip.extraDays)
    }

    /// 화면 순서를 짧은 글자로 적는다.
    private func text(_ trip: Trip) -> [String] {
        layout(trip).items.map { item in
            switch item {
            case .departure: "출발"
            case .return: "복귀"
            case .header(let slot): slot.day.map { String($0.rawValue.suffix(2)) } ?? "미정"
            case .row(let row): row.block.title + (row.part == .end ? "·out" : "")
            case .add: "+"
            }
        }
    }

    private func drag(_ name: String, to offset: Int, in trip: Trip) throws {
        let layout = layout(trip)
        let source = try #require(text(trip).firstIndex(of: name))
        let target = try #require(layout.destination(from: source, to: offset))
        try trip.modelContext!.moveBlock(target.row, to: target.slot, at: target.index, in: layout)
    }

    @Test func worksWithoutDates() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let container = try open()
            let trip = try trip(in: container.mainContext)
            #expect(text(trip) == ["출발", "+", "복귀"])
            try add("a", to: trip)
            try add("b", to: trip)
            // 출발 위로 끌어도 출발은 처음에 남는다.
            try drag("b", to: 0, in: trip)
        }
        let container = try open()
        let trip = try #require(try container.mainContext.fetch(FetchDescriptor<Trip>()).first)
        #expect(text(trip) == ["출발", "b", "a", "+", "복귀"])
        // 복귀 아래로 끌어도 복귀는 끝에 남는다.
        try drag("b", to: 5, in: trip)
        #expect(text(trip) == ["출발", "a", "b", "+", "복귀"])
        trip.extraDays = [day("2026-04-20")]
        #expect(text(trip) == ["출발", "20", "+", "복귀", "미정", "a", "b"])
    }

    @Test func insertsByTimeThenKeepsManualOrder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let trip = try trip(in: container.mainContext, period: april)
        #expect(text(trip) == ["12", "출발", "+", "13", "+", "14", "+", "복귀"])
        try add("점심", "2026-04-13", "12:00", to: trip)
        try add("산책", "2026-04-13", to: trip)
        try add("아침", "2026-04-13", "09:00", to: trip)
        let dinner = try add("저녁", "2026-04-13", "18:00", to: trip)
        #expect(text(trip)[3...8] == ["13", "아침", "점심", "저녁", "산책", "+"])

        try drag("저녁", to: 4, in: trip)
        var draft = dinner.draft
        draft.note = "예약함"
        try container.mainContext.saveBlock(dinner, in: trip, draft)
        #expect(text(trip)[3...8] == ["13", "저녁", "아침", "점심", "산책", "+"])
        draft.start.time = LocalTime(rawValue: "10:00")
        try container.mainContext.saveBlock(dinner, in: trip, draft)
        #expect(text(trip)[3...8] == ["13", "아침", "저녁", "점심", "산책", "+"])
    }

    @Test func movesBetweenDaysAndUndated() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let trip = try trip(in: container.mainContext, period: april)
        try add("a", "2026-04-13", to: trip)
        try add("b", "2026-04-13", to: trip)
        let c = try add("c", to: trip)
        #expect(text(trip) == ["12", "출발", "+", "13", "a", "b", "+", "14", "+", "복귀", "미정", "c"])
        // 13일의 a와 b 사이로.
        try drag("c", to: 5, in: trip)
        #expect(c.start.day == day("2026-04-13"))
        #expect(text(trip) == ["12", "출발", "+", "13", "a", "c", "b", "+", "14", "+", "복귀"])
        // 맨 위로 끌면 첫날 출발 아래에 들어간다.
        try drag("b", to: 0, in: trip)
        #expect(text(trip) == ["12", "출발", "b", "+", "13", "a", "c", "+", "14", "+", "복귀"])

        // VoiceOver 동작은 날짜의 끝에서 옆 날짜로 넘어간다.
        let row = try #require(layout(trip).rows[.day(day("2026-04-13"))]?.first)
        let up = try #require(layout(trip).neighbor(of: row, up: true))
        #expect(up.slot == .day(day("2026-04-12")) && up.index == 1)
        let down = try #require(layout(trip).neighbor(of: row, up: false))
        #expect(down.slot == .day(day("2026-04-13")) && down.index == 1)
        try container.mainContext.moveBlock(row, to: down.slot, at: down.index, in: layout(trip))
        #expect(text(trip) == ["12", "출발", "b", "+", "13", "c", "a", "+", "14", "+", "복귀"])

        // 기간을 줄여도 기간 밖의 블록은 남는다.
        trip.period = TripPeriod(start: day("2026-04-12"), end: day("2026-04-12"))
        #expect(text(trip) == ["12", "출발", "b", "+", "복귀", "13", "c", "a", "+"])
    }

    @Test func lodgingShowsTwiceAndKeepsItsDatesInOrder() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let context = container.mainContext
        let trip = try trip(in: context, period: april)
        try add("카페", "2026-04-14", "09:00", to: trip)
        var draft = BlockDraft(kind: .lodging, title: "숙소")
        draft.start.day = day("2026-04-12")
        draft.end.day = day("2026-04-14")
        draft.end.time = LocalTime(rawValue: "11:00")
        let hotel = try context.saveBlock(nil, in: trip, draft)
        #expect(text(trip) == ["12", "출발", "숙소", "+", "13", "+", "14", "카페", "숙소·out", "+", "복귀"])

        #expect(throws: PlanFailure.self) { try drag("숙소", to: 11, in: trip) ; try drag("숙소·out", to: 1, in: trip) }
        #expect(hotel.start.day! <= hotel.end.day!)
        hotel.apply(draft)
        try context.save()

        // 체크인을 미정으로 옮기면 체크아웃 줄도 사라진다.
        let row = try #require(layout(trip).rows[.day(day("2026-04-12"))]?.first)
        try context.moveBlock(row, to: .undated, at: 0, in: layout(trip))
        #expect(hotel.end.day == nil)
        #expect(text(trip) == ["12", "출발", "+", "13", "+", "14", "카페", "+", "복귀", "미정", "숙소"])
    }

    @Test func transportKeepsItsOvernightArrival() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let trip = try trip(in: container.mainContext, period: april)
        var draft = BlockDraft(kind: .transport, title: "야간열차")
        draft.start = PlanStop(day: day("2026-04-12"), time: LocalTime(rawValue: "22:00"), timeZone: paris)
        draft.end = PlanStop(day: day("2026-04-13"), time: LocalTime(rawValue: "07:00"), timeZone: paris)
        let train = try container.mainContext.saveBlock(nil, in: trip, draft)
        let row = try #require(layout(trip).rows[.day(day("2026-04-12"))]?.first)
        try container.mainContext.moveBlock(row, to: .day(day("2026-04-13")), at: 0, in: layout(trip))
        #expect(train.end.day == day("2026-04-14"))
    }

    @Test func departureAndReturnAreSingleAndKeepTheirTimeZones() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let container = try open()
            let trip = try trip(in: container.mainContext, period: april)
            var draft = BlockDraft(kind: .transport, role: .departure, mode: .flight)
            draft.start = PlanStop(time: LocalTime(rawValue: "10:20"), timeZone: seoul, place: PlanPlace(name: "인천"))
            draft.end = PlanStop(time: LocalTime(rawValue: "17:30"), timeZone: paris, place: PlanPlace(name: "파리"))
            try container.mainContext.saveBlock(nil, in: trip, draft)
            draft.title = "KE901"
            try container.mainContext.saveBlock(nil, in: trip, draft)
            // 인천 10:20 → 파리 17:30은 같은 날이어도 거꾸로 가지 않는다.
            #expect(!draft.arrivesTooEarly(defaultDay: april.start))
            draft.end.time = LocalTime(rawValue: "02:00")
            #expect(draft.arrivesTooEarly(defaultDay: april.start))
        }
        let container = try open()
        let trip = try #require(try container.mainContext.fetch(FetchDescriptor<Trip>()).first)
        #expect(trip.blocks.count == 1)
        let block = try #require(trip.blocks.first)
        #expect(block.title == "KE901" && block.mode == .flight)
        #expect(block.start.timeZone == seoul && block.end.timeZone == paris)
        #expect(block.end.time?.rawValue == "17:30")
        #expect(text(trip) == ["12", "출발", "+", "13", "+", "14", "+", "복귀"])
        // 날짜를 따로 정하면 그날의 맨 위로 간다.
        var draft = block.draft
        draft.start.day = day("2026-04-11")
        try container.mainContext.saveBlock(block, in: trip, draft)
        #expect(text(trip) == ["11", "출발", "+", "12", "+", "13", "+", "14", "+", "복귀"])
    }

    @Test func deletingABlockKeepsItsMoments() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let container = try open()
            let context = container.mainContext
            let trip = try trip(in: context)
            let place = try add("루브르", to: trip)
            try context.saveMoment(nil, in: trip, MomentInput(note: "좋았다", placeName: "루브르", planBlock: place))
            #expect(place.moments.count == 1)
            try context.saveMoment(place.moments[0], in: trip, MomentInput(note: "아주 좋았다", placeName: "루브르"))
            #expect(place.moments.count == 1)
            try context.deleteBlock(place)
        }
        let container = try open()
        let context = container.mainContext
        let moment = try #require(try context.fetch(FetchDescriptor<Moment>()).first)
        #expect(moment.note == "아주 좋았다" && moment.planBlock == nil)
        #expect(try context.fetch(FetchDescriptor<PlanBlock>()).isEmpty)

        let trip = try #require(moment.trip)
        try add("몽마르트르", to: trip)
        try context.deleteTrip(trip)
        #expect(try context.fetch(FetchDescriptor<PlanBlock>()).isEmpty)
    }

    @Test func onlyNamesAreRequiredAndUnusedFieldsAreCleared() {
        #expect(!BlockDraft(kind: .place, title: "  ").canSave)
        #expect(BlockDraft(kind: .place, title: "루브르").canSave)
        #expect(!BlockDraft(kind: .note, title: "제목").canSave)
        #expect(BlockDraft(kind: .note, note: "환전하기").canSave)
        #expect(BlockDraft(kind: .transport, role: .departure).canSave)
        #expect(!BlockDraft(kind: .transport, role: .departure).hasContent)

        var draft = BlockDraft(kind: .note, title: "x", note: " 환전 ", mode: .bus, link: "a")
        draft.end.day = day("2026-04-12")
        let clean = draft.normalized()
        #expect(clean.note == "환전" && clean.title.isEmpty && clean.mode == nil && clean.link.isEmpty && clean.end.day == nil)
        #expect(LocalTime(rawValue: "24:00") == nil && LocalTime(rawValue: "9:00") == nil)
        #expect(LocalTime(rawValue: "09:05")?.rawValue == "09:05")
    }

    @Test func findsTheNextPlanOnlyDuringTheTrip() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let trip = try trip(in: container.mainContext, period: april)
        for (title, time) in [("점심", "12:00"), ("저녁", "19:00")] {
            let block = try add(title, "2026-04-13", time, to: trip)
            var draft = block.draft
            draft.start.timeZone = paris
            try container.mainContext.saveBlock(block, in: trip, draft)
        }
        func next(_ iso: String) -> String? {
            PlanLayout.next(in: trip.blocks, period: trip.period, now: date(iso))?.row.block.title
        }
        #expect(next("2026-04-13T09:30:00Z") == "점심")
        #expect(next("2026-04-13T10:30:00Z") == "저녁")
        #expect(next("2026-04-12T09:30:00Z") == nil)
        #expect(next("2026-05-01T09:30:00Z") == nil)
    }
}
