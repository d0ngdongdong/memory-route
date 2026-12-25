import SwiftData
import SwiftUI

struct HomeView: View {
    @Query(sort: \Trip.createdAt, order: .reverse) private var trips: [Trip]
    @State private var path = NavigationPath()
    @State private var isCreating = false
    @State private var isShowingBackup = false
    @State private var now = Date.now
    @Environment(\.scenePhase) private var scenePhase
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
            firstRecord: trips.map(\.createdAt).min(), lastChange: changes.max(), now: now)
    }

    /// 만료가 하루 안쪽으로 다가온 설치.
    private var endingInstall: InstallExpiry? {
        InstallExpiry.current.flatMap { $0.isDue(now: now) ? $0 : nil }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if let endingInstall {
                        reminder(
                            "맥북에서 다시 설치해 주세요", "\(Format.dateTime(endingInstall.date))까지만 열려요. 먼저 백업해 두세요.",
                            systemImage: "clock.badge.exclamationmark")
                    }
                    if needsBackup {
                        reminder(
                            "백업할 때가 됐어요", lastBackup == nil ? "아직 백업한 적이 없어요." : "마지막 백업 뒤에 바뀐 기록이 있어요.",
                            systemImage: "externaldrive.badge.exclamationmark")
                    }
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
                Button("설정과 백업", systemImage: "gearshape") { isShowingBackup = true }
            }
            .sheet(isPresented: $isShowingBackup) { BackupView() }
            .navigationDestination(for: Trip.self) { TripView(trip: $0) }
            .navigationDestination(for: Moment.self) { MomentView(moment: $0) }
            .sheet(isPresented: $isCreating) {
                TripEditor(trip: nil) { path = NavigationPath([$0]) }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            now = .now
            // 예약하지 못해도 하루 전부터는 홈에서 알린다.
            try? await InstallReminder.schedule()
        }
    }

    private func reminder(_ title: String, _ message: String, systemImage: String) -> some View {
        Button { isShowingBackup = true } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(message).font(.footnote).multilineTextAlignment(.leading)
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
