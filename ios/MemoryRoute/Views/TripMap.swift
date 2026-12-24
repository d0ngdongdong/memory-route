import MapKit
import SwiftUI

enum MapSelection: Hashable {
    case moment(UUID)
    case plan(String)
}

/// 여행의 순간과 계획 블록을 지도에 놓는다. 선은 이동한 길이 아니라 기록한 순서다.
struct TripMap: View {
    let trip: Trip
    let route: TripRoute
    @Binding var selection: MapSelection?

    @State private var filter = MapFilter.all
    @State private var camera: MapCameraPosition
    @State private var span: MKCoordinateSpan?
    @State private var edited: PlanBlock?

    init(trip: Trip, route: TripRoute, selection: Binding<MapSelection?>) {
        self.trip = trip
        self.route = route
        _selection = selection
        // 기록에서 '지도에서 보기'로 왔으면 그 순간을 가운데에 둔다.
        var focus = route.focus(.all)
        if case .moment(let id) = selection.wrappedValue, let stop = route.stops.first(where: { $0.id == id }) {
            focus = [stop.coordinate]
        }
        _camera = State(initialValue: Self.camera(focus))
    }

    private static func camera(_ coordinates: [Coordinate]) -> MapCameraPosition {
        MKMapRect(fitting: coordinates).map { .rect($0) } ?? .automatic
    }

    private var stops: [RouteStop] { filter == .plan ? [] : route.stops }
    private var plans: [PlanPin] { filter == .log ? [] : route.plans }

    private var selectedStop: RouteStop? {
        guard case .moment(let id) = selection else { return nil }
        return stops.first { $0.id == id }
    }

    private var selectedPlan: PlanPin? {
        guard case .plan(let id) = selection else { return nil }
        return plans.first { $0.id == id }
    }

    var body: some View {
        Map(position: $camera) {
            ForEach(plans) { pin in
                Annotation(pin.title, coordinate: pin.coordinate.location) {
                    Button { selection = selection == .plan(pin.id) ? nil : .plan(pin.id) } label: {
                        PlanMark(symbol: pin.row.block.symbol, isSelected: selection == .plan(pin.id))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("계획, \(pin.title)")
                    .accessibilityAddTraits(selection == .plan(pin.id) ? .isSelected : [])
                }
            }
            if stops.count > 1 {
                MapPolyline(coordinates: stops.map(\.coordinate.location), contourStyle: .geodesic)
                    .stroke(Color.brown80, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 8]))
            }
            if filter != .plan {
                ForEach(route.pins) { pin in
                    let isSelected = pin.stops.contains { selection == .moment($0.id) }
                    Annotation(pin.stops[0].moment.placeName, coordinate: pin.coordinate.location) {
                        Button { selection = pin.next(after: selectedStop?.id).map(MapSelection.moment) } label: {
                            MomentMark(label: pin.label, isSelected: isSelected)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("순간 \(pin.label), \(pin.stops[0].moment.displayPlace)")
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
        .onMapCameraChange { span = $0.region.span }
        .safeAreaInset(edge: .top, alignment: .leading) { filters }
        .safeAreaInset(edge: .bottom) { footer }
        .onChange(of: filter) {
            if selectedStop == nil, selectedPlan == nil { selection = nil }
            withAnimation { camera = Self.camera(route.focus(filter)) }
        }
        .sheet(item: $edited) { BlockEditor(trip: trip, block: $0) }
    }

    private var filters: some View {
        HStack(spacing: 8) {
            ForEach(MapFilter.allCases, id: \.self) { item in
                Button { filter = item } label: {
                    Text(item.rawValue)
                        .font(.subheadline.bold())
                        .foregroundStyle(filter == item ? .white : Color.ink)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(filter == item ? Color.brown80 : Color.paper, in: .capsule)
                        .shadow(color: Color.ink.opacity(0.18), radius: 5, y: 3)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(filter == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("지도에 표시할 항목")
    }

    private var notes: [String] {
        var notes: [String] = []
        if filter != .plan {
            if stops.isEmpty, plans.isEmpty {
                notes.append(filter == .log ? "위치가 있는 순간이 아직 없어요." : "순간이나 계획 블록에 위치를 넣으면 여기에 보여요.")
            }
            if stops.count > 1 { notes.append("점선은 기록한 순서예요. 실제 이동한 길과 다를 수 있어요.") }
            if route.missingCount > 0 { notes.append("위치가 없는 순간 \(route.missingCount)개는 기록 탭에서 볼 수 있어요.") }
        } else if plans.isEmpty {
            notes.append("위치가 있는 계획 블록이 아직 없어요.")
        }
        return notes
    }

    @ViewBuilder
    private var footer: some View {
        let notes = notes
        if selectedStop != nil || selectedPlan != nil || !notes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if let stop = selectedStop {
                    NavigationLink(value: stop.moment) { StopSummary(stop: stop, period: trip.period) }
                        .buttonStyle(.plain)
                    if stops.count > 1 { steps(from: stop) }
                } else if let pin = selectedPlan {
                    Button { edited = pin.row.block } label: { PlanSummary(pin: pin, period: trip.period) }
                        .buttonStyle(.plain)
                }
                if selectedStop != nil || selectedPlan != nil, !notes.isEmpty {
                    Rectangle().fill(Color.divider.opacity(0.5)).frame(height: 1).accessibilityHidden(true)
                }
                ForEach(notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(Color.mutedInk) }
            }
            .foregroundStyle(Color.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.paper, in: .rect(cornerRadius: 22))
            .shadow(color: Color.ink.opacity(0.24), radius: 14, y: 6)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private func steps(from stop: RouteStop) -> some View {
        HStack {
            Button("이전 순간", systemImage: "chevron.left") { show(stop.number - 1) }
                .disabled(stop.number == 1)
            Spacer()
            Text("\(stop.number) / \(stops.count)").font(.footnote).foregroundStyle(Color.mutedInk)
            Spacer()
            Button("다음 순간", systemImage: "chevron.right") { show(stop.number + 1) }
                .disabled(stop.number == stops.count)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .tint(Color.brown80)
    }

    /// 번호의 순간을 고르고 지금 확대한 정도로 그곳을 보여준다.
    private func show(_ number: Int) {
        let stop = stops[number - 1]
        selection = .moment(stop.id)
        guard let span else { return }
        withAnimation { camera = .region(MKCoordinateRegion(center: stop.coordinate.location, span: span)) }
    }
}

private struct MomentMark: View {
    let label: String
    let isSelected: Bool

    var body: some View {
        Text(label)
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .frame(minWidth: 34, minHeight: 34)
            .background(isSelected ? Color.ink : Color.brown80, in: .capsule)
            .overlay { Capsule().strokeBorder(.white, lineWidth: 3) }
            .shadow(color: Color.ink.opacity(0.3), radius: 3, y: 1)
            .scaleEffect(isSelected ? 1.2 : 1)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

/// 순간과 헷갈리지 않게 점선 테두리와 종류 그림으로 그린다.
private struct PlanMark: View {
    let symbol: String
    let isSelected: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(.caption.bold())
            .foregroundStyle(isSelected ? .white : Color.brown80)
            .frame(width: 30, height: 30)
            .background(isSelected ? Color.brown80 : Color.paper, in: .circle)
            .overlay { Circle().strokeBorder(Color.brown80, style: StrokeStyle(lineWidth: 2, dash: [4, 3])) }
            .scaleEffect(isSelected ? 1.2 : 1)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
    }
}

private struct StopSummary: View {
    let stop: RouteStop
    let period: TripPeriod?

    private var moment: Moment { stop.moment }

    var body: some View {
        HStack(spacing: 14) {
            if let media = moment.sortedMedia.first {
                PreviewImage(fileName: media.previewFileName, maxPixel: 400)
                    .frame(width: 92, height: 92)
                    .overlay { if media.kind == .video { PlayBadge().scaleEffect(0.6) } }
                    .clipShape(.rect(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(stop.number)번째 순간 · \(Format.moment(moment, period: period))")
                    .font(.footnote)
                    .foregroundStyle(Color.mutedInk)
                Text(moment.displayPlace)
                    .font(moment.placeName.isEmpty ? .subheadline : .headline)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !moment.note.isEmpty {
                    Text(moment.note).font(.system(.subheadline, design: .serif)).lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.mutedInk).accessibilityHidden(true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct PlanSummary: View {
    let pin: PlanPin
    let period: TripPeriod?

    private var details: String {
        let block = pin.row.block
        var parts = ["계획", block.kind.title]
        if block.kind == .transport { parts[1] = pin.row.part == .start ? "출발지" : "도착지" }
        let fallback = block.role == .departure ? period?.start : block.role == .return ? period?.end : nil
        let start = block.start.day ?? fallback
        if let day = pin.row.part == .start ? start : pin.row.day ?? start { parts.append(Format.shortDay(day)) }
        if let time = pin.row.time { parts.append(time.rawValue) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: pin.row.block.symbol)
                .foregroundStyle(Color.brown80)
                .frame(width: 44, height: 44)
                .background(Color.blush, in: .rect(cornerRadius: 14))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(details).font(.footnote).foregroundStyle(Color.mutedInk)
                Text(pin.title).font(.headline).lineLimit(2)
                if !pin.place.address.isEmpty {
                    Text(pin.place.address).font(.footnote).foregroundStyle(Color.mutedInk).lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.mutedInk).accessibilityHidden(true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
