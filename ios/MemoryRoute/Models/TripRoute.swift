import MapKit

/// 지도에 보일 항목.
enum MapFilter: String, CaseIterable {
    case all = "모두", plan = "계획", log = "기록"
}

/// 기록 탭과 같은 순서로 번호를 붙인, 위치가 있는 순간.
struct RouteStop: Identifiable {
    let number: Int
    let moment: Moment
    let coordinate: Coordinate
    var id: UUID { moment.id }
}

/// 거의 같은 곳에 겹치는 순간들을 묶은 핀.
struct RoutePin: Identifiable {
    var stops: [RouteStop]
    var id: UUID { stops[0].id }
    var coordinate: Coordinate { stops[0].coordinate }

    /// 예: 1, 1·3, 1 외 4
    var label: String {
        stops.count <= 3 ? stops.map { "\($0.number)" }.joined(separator: "·") : "\(stops[0].number) 외 \(stops.count - 1)"
    }

    /// 누를 때마다 겹친 순간을 차례로 고르고, 마지막 다음에는 선택을 푼다.
    func next(after id: UUID?) -> UUID? {
        guard let index = stops.firstIndex(where: { $0.id == id }) else { return stops[0].id }
        return stops.indices.contains(index + 1) ? stops[index + 1].id : nil
    }
}

/// 위치가 있는 계획 블록. 교통편은 출발지와 도착지가 따로 나온다.
struct PlanPin: Identifiable {
    let row: PlanRow
    let place: PlanPlace
    let coordinate: Coordinate
    var id: String { row.id }

    var title: String { place.name.isEmpty ? row.block.displayTitle : place.name }
}

/// 여행 하나를 지도에 놓은 모습. 저장하지 않는다.
struct TripRoute {
    let stops: [RouteStop]
    let pins: [RoutePin]
    let plans: [PlanPin]
    /// 위치가 없어 지도에서 빠진 순간의 수.
    let missingCount: Int

    init(moments: [Moment], blocks: [PlanBlock], period: TripPeriod?) {
        var stops: [RouteStop] = []
        for moment in Timeline.sections(moments, period: period).flatMap(\.moments) {
            if let coordinate = moment.location?.coordinate {
                stops.append(RouteStop(number: stops.count + 1, moment: moment, coordinate: coordinate))
            }
        }
        self.stops = stops
        missingCount = moments.count - stops.count

        var pins: [RoutePin] = []
        for stop in stops {
            if let index = pins.firstIndex(where: { $0.coordinate.isBeside(stop.coordinate) }) {
                pins[index].stops.append(stop)
            } else {
                pins.append(RoutePin(stops: [stop]))
            }
        }
        self.pins = pins

        plans = blocks.sorted { $0.createdAt < $1.createdAt }.flatMap { block in
            [(PlanRow.Part.start, block.start.place), (.end, block.end.place)].compactMap { part, place in
                guard let coordinate = place.coordinate, part == .start || block.kind == .transport else { return nil }
                return PlanPin(row: PlanRow(block: block, part: part), place: place, coordinate: coordinate)
            }
        }
    }

    /// 처음 보여줄 곳. 집에서 목적지까지 한꺼번에 담으면 여행지가 너무 작아져,
    /// 순간이나 머무는 곳이 있으면 교통편은 빼고 맞춘다.
    func focus(_ filter: MapFilter) -> [Coordinate] {
        let log = filter == .plan ? [] : stops.map(\.coordinate)
        let places = filter == .log ? [] : plans.filter { $0.row.block.kind != .transport }.map(\.coordinate)
        if !log.isEmpty || !places.isEmpty { return Self.crowded(log + places) }
        return filter == .log ? [] : Self.crowded(plans.map(\.coordinate))
    }

    /// 지도는 어느 정도 이상 축소되지 않아 대륙을 넘으면 핀이 잘린다.
    /// 그때는 500km 안에 가장 많이 모인 곳만 고른다. 수가 같으면 앞선 순서를 따른다.
    private static func crowded(_ all: [Coordinate]) -> [Coordinate] {
        guard let rect = MKMapRect(fitting: all), rect.width > MKMapSize.world.width * 0.3 else { return all }
        var best: [Coordinate] = []
        for center in all {
            let point = MKMapPoint(center.location)
            let near = all.filter { MKMapPoint($0.location).distance(to: point) < 500_000 }
            if near.count > best.count { best = near }
        }
        return best
    }
}

extension Coordinate {
    /// 약 15m 안이면 지도에서 핀이 겹친다.
    func isBeside(_ other: Coordinate) -> Bool {
        MKMapPoint(location).distance(to: MKMapPoint(other.location)) < 15
    }
}

extension MKMapRect {
    /// 모든 좌표가 여백을 두고 들어가는 영역. 한 곳뿐이면 동네가 보일 만큼 넓힌다.
    init?(fitting coordinates: [Coordinate]) {
        let points = coordinates.map { MKMapPoint($0.location) }
        guard let first = points.first else { return nil }
        // 날짜 변경선을 사이에 두면 가까운 쪽으로 옮겨 담는다.
        let world = MKMapSize.world.width
        let xs = points.map { point in
            point.x - first.x > world / 2 ? point.x - world : first.x - point.x > world / 2 ? point.x + world : point.x
        }
        let ys = points.map(\.y)
        let minimum = 1200 * MKMapPointsPerMeterAtLatitude(first.coordinate.latitude)
        let width = max((xs.max()! - xs.min()!) * 1.4, minimum)
        let height = max((ys.max()! - ys.min()!) * 1.4, minimum)
        self.init(
            x: (xs.max()! + xs.min()!) / 2 - width / 2, y: (ys.max()! + ys.min()!) / 2 - height / 2,
            width: width, height: height)
    }
}
