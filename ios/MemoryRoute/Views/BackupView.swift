import SwiftData
import SwiftUI

/// 백업 파일을 만들어 저장하고, 백업 파일에서 복원한다.
struct BackupView: View {
    private struct Restore {
        let contents: BackupFile.Contents
        let summary: RestoreSummary
        let folder: URL
    }

    private struct Notice {
        let title: String
        let message: String
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var trips: [Trip]
    @AppStorage(BackupReminder.key) private var lastBackup: Double?

    /// 진행 중인 일. 비어 있으면 버튼을 누를 수 있다.
    @State private var progress: String?
    @State private var created: (url: URL, contents: BackupFile.Contents)?
    @State private var isSaving = false
    @State private var isPicking = false
    @State private var restore: Restore?
    @State private var isConfirming = false
    @State private var notice: Notice?

    private static let workFolder = FileManager.default.temporaryDirectory.appending(path: "Backup")

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("마지막 백업", value: lastBackupText)
                    Button("백업 파일 만들기", systemImage: "square.and.arrow.up") { Task { await create() } }
                        .disabled(trips.isEmpty)
                } footer: {
                    Text("모든 여행, 계획, 순간과 사진 미리보기를 파일 하나에 담아요. 맥북에서도 열 수 있게 iCloud Drive에 저장하는 것을 권해요.")
                }
                Section {
                    Button("백업에서 복원", systemImage: "arrow.counterclockwise") { isPicking = true }
                } footer: {
                    Text("없는 기록은 추가하고, 같은 기록은 더 최근에 고친 쪽을 남겨요. 지금 있는 기록은 지우지 않아요.")
                }
                Section("알아 두세요") {
                    Label("원본 사진과 영상은 들어가지 않아요. iCloud 사진이나 맥북에 따로 백업해 주세요.", systemImage: "photo")
                    Label("백업 파일은 암호로 잠기지 않아요. 위치, 사진, 예약 번호가 들어 있으니 공유 폴더에 두지 마세요.", systemImage: "lock.open")
                }
                .font(.footnote)
            }
            .disabled(progress != nil)
            .scrollContentBackground(.hidden)
            .background(Color.ivory)
            .overlay {
                if let progress {
                    ProgressView(progress)
                        .padding(24)
                        .background(Color.paper, in: .rect(cornerRadius: 18))
                        .shadow(color: Color.ink.opacity(0.15), radius: 12, y: 4)
                }
            }
            .navigationTitle("백업")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }.disabled(progress != nil)
                }
            }
            .fileMover(isPresented: $isSaving, file: created?.url) { finishSaving($0) } onCancellation: { cleanUp() }
        }
        // 파일 선택 창은 한 화면에 하나만 붙일 수 있어 저장과 나눈다.
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [BackupFile.type]) { result in
            Task { await open(result) }
        }
        .alert("이 백업을 복원할까요?", isPresented: $isConfirming, presenting: restore) { restore in
            Button("취소", role: .cancel) { cleanUp() }
            Button("복원") { Task { await apply(restore) } }
        } message: {
            Text(Self.describe($0))
        }
        .alert(notice?.title ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(notice?.message ?? "")
        }
        .interactiveDismissDisabled(progress != nil)
        .onDisappear(perform: cleanUp)
    }

    private var lastBackupText: String {
        lastBackup.map { Self.text(Date(timeIntervalSinceReferenceDate: $0)) } ?? "아직 없어요"
    }

    // MARK: 백업

    private func create() async {
        progress = "백업 파일을 만들고 있어요"
        defer { progress = nil }
        do {
            let folder = try emptyWorkFolder()
            // 이 시각 뒤에 고친 기록은 다음 백업에 들어간다.
            let now = Date.now
            let data = try context.backupData()
            let url = folder.appending(path: BackupFile.name(now))
            let contents = try await Task.detached { try BackupFile.create(data, at: url, now: now) }.value
            created = (url, contents)
            isSaving = true
        } catch {
            cleanUp()
            notice = Notice(title: "백업하지 못했어요", message: error.localizedDescription)
        }
    }

    /// 고른 곳에 저장이 끝났을 때만 마지막 백업 시각을 바꾼다.
    private func finishSaving(_ result: Result<URL, any Error>) {
        switch result {
        case .success:
            guard let manifest = created?.contents.manifest else { return }
            lastBackup = manifest.createdAt.timeIntervalSinceReferenceDate
            var message = Self.describe(manifest.counts) + "를 저장했어요."
            if !manifest.missingPreviews.isEmpty {
                message += "\n미리보기 \(manifest.missingPreviews.count)개는 휴대폰에서 찾지 못해 넣지 못했어요."
            }
            notice = Notice(title: "백업했어요", message: message)
        case .failure(let error):
            notice = Notice(title: "백업을 저장하지 못했어요", message: error.localizedDescription)
        }
        cleanUp()
    }

    // MARK: 복원

    private func open(_ result: Result<URL, any Error>) async {
        progress = "백업 파일을 확인하고 있어요"
        defer { progress = nil }
        do {
            let url = try result.get()
            let folder = try emptyWorkFolder()
            let contents = try await Task.detached { try Self.read(url, into: folder) }.value
            let summary = try context.restoreSummary(contents.data, previews: folder)
            if summary.isEmpty {
                cleanUp()
                notice = Notice(title: "복원할 것이 없어요", message: "백업의 기록이 이미 모두 있어요.")
            } else {
                restore = Restore(contents: contents, summary: summary, folder: folder)
                isConfirming = true
            }
        } catch {
            cleanUp()
            notice = Notice(title: "백업을 열지 못했어요", message: error.localizedDescription)
        }
    }

    /// 앱 밖의 파일이라 읽는 동안만 접근 권한을 얻는다. iCloud에만 있으면 내려받는다.
    private nonisolated static func read(_ url: URL, into folder: URL) throws -> BackupFile.Contents {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        var failure: NSError?
        var result: Result<BackupFile.Contents, any Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &failure) { url in
            result = Result {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                try MediaFiles.checkSpace(for: size * 2)
                return try BackupFile.read(url, extractingTo: folder)
            }
        }
        if let failure { throw failure }
        guard let result else { throw BackupFailure.notABackup }
        return try result.get()
    }

    private func apply(_ restore: Restore) async {
        progress = "복원하고 있어요"
        defer { progress = nil }
        let wasEmpty = trips.isEmpty
        let manifest = restore.contents.manifest
        do {
            try context.restore(restore.contents.data, previews: restore.folder)
        } catch {
            cleanUp()
            notice = Notice(title: "복원하지 못했어요", message: "지금 있는 기록은 그대로예요.\n\(error.localizedDescription)")
            return
        }
        cleanUp()
        if wasEmpty { lastBackup = manifest.createdAt.timeIntervalSinceReferenceDate }

        var message = Self.describe(restore.summary)
        if !manifest.missingPreviews.isEmpty { message += "\n미리보기 \(manifest.missingPreviews.count)개는 백업에 없었어요." }
        let media = restore.contents.data.media
        if !media.isEmpty {
            progress = "사진 앱에서 원본을 찾고 있어요"
            await PhotoLibrary.requestAccess()
            if PhotoLibrary.canRead {
                let missing = await Task.detached { PhotoLibrary.missingCount(media) }.value
                message += missing == 0
                    ? "\n원본 사진·영상 \(media.count)개도 모두 찾았어요."
                    : "\n원본 \(missing)개는 사진 앱에서 찾지 못해 미리보기로 보여줘요."
            } else {
                message += "\n사진 접근이 꺼져 있어 원본은 확인하지 못했어요. 미리보기는 그대로 보여요."
            }
        }
        notice = Notice(title: "복원했어요", message: message)
    }

    // MARK: 도우미

    private func emptyWorkFolder() throws -> URL {
        cleanUp()
        try FileManager.default.createDirectory(at: Self.workFolder, withIntermediateDirectories: true)
        return Self.workFolder
    }

    private func cleanUp() {
        created = nil
        restore = nil
        try? FileManager.default.removeItem(at: Self.workFolder)
    }

    private static func text(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: Format.locale).year().month(.wide).day().hour().minute())
    }

    private static func describe(_ counts: BackupCounts) -> String {
        "여행 \(counts.trips)개, 계획 \(counts.blocks)개, 순간 \(counts.moments)개, 사진·영상 \(counts.media)개"
    }

    private static func describe(_ restore: Restore) -> String {
        "\(text(restore.contents.manifest.createdAt))에 만든 백업이에요.\n\n\(describe(restore.summary))"
    }

    private static func describe(_ summary: RestoreSummary) -> String {
        func line(_ title: String, _ path: KeyPath<RestoreSummary.Count, Int>) -> String? {
            let parts = [("여행", summary.trips), ("계획", summary.blocks), ("순간", summary.moments)]
                .filter { $0.1[keyPath: path] > 0 }.map { "\($0.0) \($0.1[keyPath: path])개" }
            return parts.isEmpty ? nil : "\(title): " + parts.joined(separator: ", ")
        }
        return [
            line("추가", \.added), line("갱신", \.updated),
            summary.repairedPreviews > 0 ? "다시 넣는 미리보기: \(summary.repairedPreviews)개" : nil,
        ].compactMap(\.self).joined(separator: "\n")
    }
}
