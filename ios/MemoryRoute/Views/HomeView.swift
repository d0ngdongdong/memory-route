import SwiftData
import SwiftUI

struct HomeView: View {
    @Query(sort: \Trip.createdAt, order: .reverse) private var trips: [Trip]
    @State private var path = NavigationPath()
    @State private var isCreating = false

    /// 날짜를 정하지 않은 여행을 먼저, 나머지는 시작일이 늦은 순서로 놓는다.
    private var sortedTrips: [Trip] {
        trips.filter { $0.period == nil }
            + trips.filter { $0.period != nil }.sorted { $0.period!.start > $1.period!.start }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(sortedTrips) { trip in
                        NavigationLink(value: trip) { TripCard(trip: trip) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 100)
            }
            .foregroundStyle(Color.ink)
            .overlay {
                if trips.isEmpty {
                    ContentUnavailableView(
                        "아직 만든 여행이 없어요", systemImage: "map",
                        description: Text("제목만 적으면 시작할 수 있어요."))
                }
            }
            .overlay(alignment: .bottomTrailing) {
                FloatingButton(title: "여행 만들기", systemImage: "plus") { isCreating = true }
            }
            .background(Color.ivory)
            .navigationTitle("내 여행")
            .navigationDestination(for: Trip.self) { TripView(trip: $0) }
            .navigationDestination(for: Moment.self) { MomentView(moment: $0) }
            .sheet(isPresented: $isCreating) {
                TripEditor(trip: nil) { path = NavigationPath([$0]) }
            }
        }
    }
}

private struct TripCard: View {
    let trip: Trip

    /// 가장 먼저 일어난 순간의 첫 사진.
    private var cover: Media? {
        trip.moments.filter { !$0.media.isEmpty }
            .min { $0.capturedAt < $1.capturedAt }?.sortedMedia.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let cover {
                PreviewImage(fileName: cover.previewFileName)
                    .frame(height: 170)
                    .clipShape(.rect(cornerRadius: 12))
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
            }
            Text(trip.title).font(.system(.title2, design: .serif, weight: .bold))
            if !trip.subtitle.isEmpty { Text(trip.subtitle).font(.subheadline) }
            HStack {
                Text(Format.period(trip.period))
                Spacer()
                Text("순간 \(trip.moments.count)개")
            }
            .font(.footnote)
            .foregroundStyle(Color.mutedInk)
            .padding(.top, 4)
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }
}
