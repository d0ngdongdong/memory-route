import SwiftData
import SwiftUI

struct HomeView: View {
    @Query(sort: \Trip.createdAt, order: .reverse) private var trips: [Trip]
    @State private var path = NavigationPath()
    @State private var isCreating = false
    @State private var isShowingBackup = false
    @AppStorage(BackupReminder.key) private var lastBackup: Double?

    /// 날짜를 정하지 않은 여행을 먼저, 나머지는 시작일이 늦은 순서로 놓는다.
    private var sortedTrips: [Trip] {
        trips.filter { $0.period == nil }
            + trips.filter { $0.period != nil }.sorted { $0.period!.start > $1.period!.start }
    }

    private var needsBackup: Bool {
        let changes = trips.flatMap { [$0.updatedAt] + $0.blocks.map(\.updatedAt) + $0.moments.map(\.updatedAt) }
        return BackupReminder.isDue(
            last: lastBackup.map(Date.init(timeIntervalSinceReferenceDate:)),
            firstRecord: trips.map(\.createdAt).min(), lastChange: changes.max())
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if needsBackup { backupReminder }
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
                    ContentUnavailableView {
                        Label("아직 만든 여행이 없어요", systemImage: "map")
                    } description: {
                        Text("제목만 적으면 시작할 수 있어요.")
                    } actions: {
                        Button("백업에서 복원") { isShowingBackup = true }
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                FloatingButton(title: "여행 만들기", systemImage: "plus") { isCreating = true }
            }
            .background(Color.ivory)
            .navigationTitle("내 여행")
            .toolbar {
                Button("백업", systemImage: "externaldrive") { isShowingBackup = true }
            }
            .sheet(isPresented: $isShowingBackup) { BackupView() }
            .navigationDestination(for: Trip.self) { TripView(trip: $0) }
            .navigationDestination(for: Moment.self) { MomentView(moment: $0) }
            .sheet(isPresented: $isCreating) {
                TripEditor(trip: nil) { path = NavigationPath([$0]) }
            }
        }
    }

    private var backupReminder: some View {
        Button { isShowingBackup = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "externaldrive.badge.exclamationmark").font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("백업할 때가 됐어요").font(.headline)
                    Text(lastBackup == nil ? "아직 백업한 적이 없어요." : "마지막 백업 뒤에 바뀐 기록이 있어요.")
                        .font(.footnote)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote)
            }
            .padding(16)
            .background(Color.blush, in: .rect(cornerRadius: 18))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
