import Foundation
import MapKit
import Testing
@testable import MemoryRoute

@MainActor
struct RouteTests {
    private let louvre = Coordinate(latitude: 48.8606, longitude: 2.3376)!
    private let eiffel = Coordinate(latitude: 48.8584, longitude: 2.2945)!
    private let incheon = Coordinate(latitude: 37.4602, longitude: 126.4407)!

    private func moment(_ iso: String, _ note: String, at place: Coordinate? = nil, zone: String = "Europe/Paris") -> Moment {
        let moment = Moment(
            capturedAt: try! Date(iso, strategy: .iso8601), timeZone: TimeZone(identifier: zone)!, timeSource: .manual, note: note)
        moment.location = place.map { MomentLocation(coordinate: $0, address: "", source: .manual) }
        return moment
    }

    private func block(_ kind: BlockKind, _ title: String, start: Coordinate? = nil, end: Coordinate? = nil, role: BlockRole = .normal) -> PlanBlock {
        var draft = BlockDraft(kind: kind, role: role, title: title)
        draft.start.place.coordinate = start
        draft.end.place.coordinate = end
        let block = PlanBlock(role: role, kind: kind)
        block.apply(draft)
        return block
    }

    @Test func numbersFollowTheTimelineAndSkipMissingPlaces() {
        let moments = [
            moment("2026-04-13T08:00:00Z", "c", at: louvre),
            moment("2026-04-12T10:00:00Z", "a", at: eiffel),
            moment("2026-04-12T12:00:00Z", "b"),
            // 시간대가 섞여 날짜 묶음과 절대 시각의 순서가 다른 순간.
            moment("2026-04-13T09:00:00Z", "d", at: incheon, zone: "Pacific/Honolulu"),
        ]
        let period = TripPeriod(start: LocalDay(rawValue: "2026-04-12")!, end: LocalDay(rawValue: "2026-04-14")!)
        let route = TripRoute(moments: moments, blocks: [], period: period)
        let timeline = Timeline.sections(moments, period: period).flatMap(\.moments).filter { $0.location != nil }
        #expect(route.stops.map(\.moment.note) == timeline.map(\.note))
        #expect(route.stops.map(\.moment.note) == ["a", "d", "c"])
        #expect(route.stops.map(\.number) == [1, 2, 3])
        #expect(route.missingCount == 1)
    }

    @Test func overlappingMomentsShareAPin() {
        let near = Coordinate(latitude: 48.86065, longitude: 2.3376)!
        let route = TripRoute(moments: [
            moment("2026-04-12T08:00:00Z", "a", at: louvre), moment("2026-04-12T09:00:00Z", "b", at: eiffel),
            moment("2026-04-12T10:00:00Z", "c", at: near),
        ], blocks: [], period: nil)
        #expect(route.pins.map(\.label) == ["1·3", "2"])
        let pin = route.pins[0]
        #expect(pin.next(after: nil) == pin.stops[0].id)
        #expect(pin.next(after: pin.stops[0].id) == pin.stops[1].id)
        #expect(pin.next(after: pin.stops[1].id) == nil)
        #expect(pin.next(after: route.pins[1].id) == pin.stops[0].id)
    }

    @Test func plansShowPlacesAndBothEndsOfTransport() {
        let route = TripRoute(moments: [], blocks: [
            block(.place, "루브르", start: louvre), block(.lodging, "숙소"), block(.note, "메모"),
            block(.transport, "", start: incheon, end: eiffel, role: .departure),
        ], period: nil)
        #expect(Set(route.plans.map(\.title)) == ["루브르", "출발"])
        #expect(route.plans.count == 3)
        // 여행지가 있으면 인천까지 담지 않는다.
        #expect(route.focus(.all) == [louvre])
        #expect(route.focus(.log).isEmpty)
        let onlyFlight = TripRoute(moments: [], blocks: [block(.transport, "", start: incheon, end: eiffel, role: .departure)], period: nil)
        #expect(onlyFlight.focus(.plan) == [incheon])
        // 집과 여행지가 멀면 순간이 많이 모인 곳을, 가까우면 모두를 보여준다.
        let far = TripRoute(moments: [
            moment("2026-04-12T01:00:00Z", "a", at: incheon), moment("2026-04-12T18:00:00Z", "b", at: louvre),
            moment("2026-04-13T10:00:00Z", "c", at: eiffel),
        ], blocks: [], period: nil)
        #expect(far.focus(.all) == [louvre, eiffel])
        let lyon = Coordinate(latitude: 45.76, longitude: 4.83)!
        let near = TripRoute(moments: [
            moment("2026-04-12T01:00:00Z", "a", at: lyon), moment("2026-04-12T18:00:00Z", "b", at: louvre),
        ], blocks: [], period: nil)
        #expect(near.focus(.all) == [lyon, louvre])
    }

    @Test func mapRectFitsEveryPlace() throws {
        #expect(MKMapRect(fitting: []) == nil)
        let one = try #require(MKMapRect(fitting: [louvre]))
        #expect(one.contains(MKMapPoint(louvre.location)))
        #expect(abs(one.width / MKMapPointsPerMeterAtLatitude(louvre.latitude) - 1200) < 1)
        let far = try #require(MKMapRect(fitting: [louvre, eiffel, incheon]))
        for place in [louvre, eiffel, incheon] { #expect(far.contains(MKMapPoint(place.location))) }
        // 피지와 사모아는 날짜 변경선을 사이에 두고 가깝다.
        let pacific = try #require(MKMapRect(fitting: [
            Coordinate(latitude: -17.7, longitude: 178.0)!, Coordinate(latitude: -13.8, longitude: -171.8)!,
        ]))
        #expect(pacific.width < MKMapSize.world.width / 12)
    }
}
