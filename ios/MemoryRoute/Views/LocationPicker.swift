import MapKit
import SwiftUI

/// 검색하거나 지도를 눌러 순간의 위치를 고른다.
struct LocationPicker: View {
    struct Pick {
        var coordinate: Coordinate
        var place: Place
    }

    private struct Result: Identifiable {
        let id = UUID()
        let pick: Pick
    }

    let initial: Coordinate?
    /// nil이면 위치를 지운다.
    let onPick: (Pick?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pick: Pick?
    @State private var camera: MapCameraPosition
    @State private var isLookingUp = false
    @State private var isLocating = false
    @State private var search = ""
    @State private var isSearching = false
    @State private var results: [Result] = []
    @State private var searchNotice: String?
    @State private var failure: String?

    init(initial: Coordinate?, address: String, onPick: @escaping (Pick?) -> Void) {
        self.initial = initial
        self.onPick = onPick
        _pick = State(initialValue: initial.map { Pick(coordinate: $0, place: Place(address: address)) })
        _camera = State(initialValue: initial.map(Self.camera) ?? .automatic)
    }

    private static func camera(_ coordinate: Coordinate) -> MapCameraPosition {
        .region(MKCoordinateRegion(center: coordinate.location, latitudinalMeters: 1500, longitudinalMeters: 1500))
    }

    var body: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let pick {
                    Marker(pick.place.name.isEmpty ? "선택한 위치" : pick.place.name, coordinate: pick.coordinate.location)
                        .tint(Color.brown80)
                }
            }
            .onTapGesture { point in
                if let coordinate = proxy.convert(point, from: .local).flatMap(Coordinate.init) {
                    pick = Pick(coordinate: coordinate, place: Place())
                }
            }
        }
        .overlay { if !results.isEmpty || searchNotice != nil { resultList } }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .searchable(
            text: $search, isPresented: $isSearching,
            placement: .navigationBarDrawer(displayMode: .always), prompt: "장소나 주소 검색")
        .onSubmit(of: .search) { Task { await runSearch() } }
        .onChange(of: search) { _, text in
            searchNotice = nil
            if text.isEmpty { results = [] }
        }
        .navigationTitle("위치")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("선택") {
                onPick(pick)
                dismiss()
            }
            .disabled(pick == nil || pick?.coordinate == initial || isLookingUp)
        }
        // 핀을 옮기면 새 좌표의 주소와 시간대를 다시 찾는다.
        .task(id: pick?.coordinate) {
            guard let target = pick, target.coordinate != initial, target.place.timeZone == nil else { return }
            isLookingUp = true
            let found = await Places.lookup(target.coordinate)
            guard !Task.isCancelled else { return }
            isLookingUp = false
            if let found, pick?.coordinate == target.coordinate {
                pick?.place = Place(name: target.place.name, address: found.address, timeZone: found.timeZone)
            }
        }
        .failureAlert($failure)
    }

    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let pick {
                VStack(alignment: .leading, spacing: 2) {
                    if !pick.place.name.isEmpty { Text(pick.place.name).font(.headline) }
                    Text(isLookingUp ? "주소를 찾고 있어요."
                         : pick.place.address.isEmpty ? "주소를 찾지 못했지만 위치는 저장할 수 있어요." : pick.place.address)
                        .font(.subheadline)
                        .foregroundStyle(Color.mutedInk)
                }
            } else {
                Text("지도를 눌러 위치를 골라 주세요.").font(.subheadline).foregroundStyle(Color.mutedInk)
            }
            HStack {
                Button(isLocating ? "찾는 중…" : "현재 위치", systemImage: "location") { Task { await locate() } }
                    .disabled(isLocating)
                Spacer()
                if initial != nil {
                    Button("위치 지우기", role: .destructive) {
                        onPick(nil)
                        dismiss()
                    }
                }
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .foregroundStyle(Color.ink)
        .background(Color.ivory)
    }

    private var resultList: some View {
        List(results) { result in
            Button { choose(result.pick) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.pick.place.name)
                    Text(result.pick.place.address).font(.caption).foregroundStyle(Color.mutedInk)
                }
            }
            .foregroundStyle(Color.ink)
        }
        .scrollContentBackground(.hidden)
        .background(Color.ivory)
        .overlay { if let searchNotice { Text(searchNotice).foregroundStyle(Color.mutedInk) } }
    }

    private func choose(_ new: Pick) {
        search = ""
        isSearching = false
        results = []
        pick = new
        camera = Self.camera(new.coordinate)
    }

    private func runSearch() async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = search
        do {
            let response = try await MKLocalSearch(request: request).start()
            results = response.mapItems.compactMap { item in
                Coordinate(item.placemark.coordinate).map {
                    // 고르면 좌표로 한국어 주소와 시간대를 다시 찾는다.
                    Result(pick: Pick(coordinate: $0, place: Place(
                        name: item.name ?? "", address: Places.address(item.placemark))))
                }
            }
            searchNotice = results.isEmpty ? "검색 결과가 없어요." : nil
        } catch {
            results = []
            searchNotice = (error as? MKError)?.code == .placemarkNotFound
                ? "검색 결과가 없어요." : "검색하지 못했어요. 인터넷 연결을 확인해 주세요."
        }
    }

    private func locate() async {
        isLocating = true
        defer { isLocating = false }
        do {
            choose(Pick(coordinate: try await Places.current(), place: Place()))
        } catch is CancellationError {
        } catch {
            failure = error.localizedDescription
        }
    }
}
