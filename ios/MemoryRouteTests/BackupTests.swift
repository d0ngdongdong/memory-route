import Foundation
import SwiftData
import Testing
@testable import MemoryRoute

private let paris = TimeZone(identifier: "Europe/Paris")!
private let seoul = TimeZone(identifier: "Asia/Seoul")!

private func day(_ value: String) -> LocalDay { LocalDay(rawValue: value)! }
private func at(_ seconds: Double) -> Date { Date(timeIntervalSinceReferenceDate: 800_000_000.123456 + seconds) }

/// 휴대폰 한 대. DB와 미리보기 폴더를 따로 가진다.
@MainActor
private final class Phone {
    let folder: URL
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var files: MediaFiles { MediaFiles(folder: folder.appending(path: "Previews")) }

    init(in root: URL) throws {
        folder = root.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        container = try Store.open(at: folder.appending(path: "test.store"))
    }

    var trip: Trip { get throws { try #require(try context.fetch(FetchDescriptor<Trip>()).first) } }

    var previews: [String: Data] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: files.folder.path)) ?? []
        return Dictionary(uniqueKeysWithValues: names.map { ($0, (try? Data(contentsOf: files.url($0))) ?? Data()) })
    }

    func moment(_ note: String) throws -> Moment {
        try #require(try context.fetch(FetchDescriptor<Moment>()).first { $0.note == note })
    }

    /// 여행 하나에 출발, 장소, 숙소 블록과 순간 둘을 넣는다.
    func fill() throws {
        let trip = Trip(title: "파리", subtitle: "봄", period: TripPeriod(start: day("2026-04-12"), end: day("2026-04-16")), now: at(0))
        trip.extraDays = [day("2026-04-20")]
        context.insert(trip)
        var flight = BlockDraft(kind: .transport, role: .departure, title: "KE901")
        flight.mode = .flight
        flight.confirmationCode = "ABC123"
        flight.start = PlanStop(day: day("2026-04-12"), time: LocalTime(hour: 10, minute: 5), timeZone: seoul,
                                place: PlanPlace(name: "인천", address: "인천", coordinate: Coordinate(latitude: 37.46, longitude: 126.44)))
        flight.end = PlanStop(day: day("2026-04-12"), time: LocalTime(hour: 17, minute: 0), timeZone: paris, place: PlanPlace(name: "CDG"))
        try context.saveBlock(nil, in: trip, flight, now: at(1))
        var tower = BlockDraft(kind: .place, title: "에펠탑", note: "야경", link: "https://example.com")
        tower.start = PlanStop(day: day("2026-04-13"), timeZone: paris)
        let place = try context.saveBlock(nil, in: trip, tower, now: at(2))
        try context.saveMoment(nil, in: trip, MomentInput(
            note: "하나", placeName: "에펠탑", time: (at(-5000), paris, .photo),
            location: MomentLocation(coordinate: Coordinate(latitude: 48.8584, longitude: 2.2945)!, address: "파리", source: .photo),
            media: [.new(photo("a")), .new(ImportedMedia(
                kind: .video, preview: Data("b".utf8), localAssetID: "b", cloudAssetID: "cloud", durationSeconds: 12.5))],
            planBlock: place), now: at(3), files: files)
        try context.saveMoment(nil, in: trip, MomentInput(note: "둘", placeName: ""), now: at(4), files: files)
    }

    func photo(_ id: String) -> ImportedMedia { ImportedMedia(kind: .photo, preview: Data(id.utf8), localAssetID: id) }

    func edit(_ moment: Moment, note: String, media: [MomentInput.MediaItem], at date: Date) throws {
        try context.saveMoment(moment, in: try trip, MomentInput(note: note, placeName: "", media: media), now: date, files: files)
    }

    func backUp() throws -> URL {
        let url = folder.appending(path: "\(UUID().uuidString).aar")
        _ = try BackupFile.create(try context.backupData(), at: url, files: files, now: at(100))
        return url
    }

    @discardableResult
    func restore(_ url: URL, commit: (ModelContext) throws -> Void = { try $0.save() }) throws -> RestoreSummary {
        let previews = folder.appending(path: UUID().uuidString)
        let data = try BackupFile.read(url, extractingTo: previews).data
        let expected = try context.restoreSummary(data, previews: previews, files: files)
        #expect(!context.hasChanges)
        let result = try context.restore(data, previews: previews, files: files, commit: commit)
        #expect(result == expected)
        return result
    }
}

@MainActor
struct BackupTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private func cleanUp() { try? FileManager.default.removeItem(at: root) }

    @Test func restoresEverythingOnAnEmptyPhone() throws {
        defer { cleanUp() }
        let old = try Phone(in: root)
        try old.fill()
        let new = try Phone(in: root)
        let summary = try new.restore(try old.backUp())
        #expect(summary.trips.added == 1 && summary.blocks.added == 2 && summary.moments.added == 2)
        #expect(try new.context.backupData() == old.context.backupData())
        #expect(new.previews == old.previews && new.previews.count == 2)
        #expect(try new.moment("하나").planBlock?.title == "에펠탑")

        // 저장 파일을 다시 열어도 그대로이고, 한 번 더 복원하면 바뀌는 것이 없다.
        let reopened = try Store.open(at: new.folder.appending(path: "test.store"))
        #expect(try reopened.mainContext.backupData() == old.context.backupData())
        #expect(try new.restore(try old.backUp()).isEmpty)
        #expect(try new.context.fetch(FetchDescriptor<Media>()).count == 2)
    }

    @Test func keepsTheNewerEditAndNeverDeletes() throws {
        defer { cleanUp() }
        let phone = try Phone(in: root)
        try phone.fill()
        let first = try phone.moment("하나"), second = try phone.moment("둘")
        let backup = try phone.backUp()
        let trip = try phone.trip

        // 백업 뒤에 고친 순간, 새로 남긴 순간, 지운 순간.
        try phone.edit(first, note: "고침", media: [.new(phone.photo("c"))], at: at(200))
        try phone.context.saveMoment(nil, in: trip, MomentInput(note: "새것", placeName: ""), now: at(201), files: phone.files)
        try phone.context.deleteMoment(second, files: phone.files)
        let later = try phone.backUp()

        let summary = try phone.restore(backup)
        #expect(summary.moments == .init(added: 1, updated: 0) && summary.blocks == .init())
        #expect(Set(try phone.trip.moments.map(\.note)) == ["고침", "새것", "둘"])
        #expect(Array(phone.previews.values) == [Data("c".utf8)])

        // 예전 상태인 휴대폰은 새 백업으로 갱신되고, 쓰지 않는 미리보기는 지워진다.
        let other = try Phone(in: root)
        try other.restore(backup)
        let update = try other.restore(later)
        #expect(update.moments == .init(added: 1, updated: 1))
        #expect(try other.moment("고침").sortedMedia.map(\.localAssetID) == ["c"])
        #expect(try other.context.fetch(FetchDescriptor<Media>()).count == 1)
        #expect(other.previews == phone.previews)
    }

    @Test func bringsBackDeletedBlocksLinksAndPreviews() throws {
        defer { cleanUp() }
        let phone = try Phone(in: root)
        try phone.fill()
        let before = try phone.context.backupData()
        let backup = try phone.backUp()
        let moment = try phone.moment("하나")
        try phone.context.deleteBlock(try #require(moment.planBlock))
        phone.files.remove([moment.sortedMedia[0].previewFileName])

        let summary = try phone.restore(backup)
        #expect(summary.blocks.added == 1 && summary.repairedPreviews == 1 && summary.moments == .init())
        #expect(try phone.context.backupData() == before)
        #expect(phone.previews.count == 2)
    }

    @Test func keepsOneDepartureBlock() throws {
        defer { cleanUp() }
        let phone = try Phone(in: root)
        try phone.fill()
        let backup = try phone.backUp()
        let trip = try phone.trip
        try phone.context.deleteBlock(try #require(trip.blocks.first { $0.role == .departure }))
        try phone.context.saveBlock(nil, in: trip, BlockDraft(kind: .transport, role: .departure, title: "새 비행기"), now: at(200))
        #expect(try phone.restore(backup).isEmpty)
        #expect(trip.blocks.filter { $0.role == .departure }.map(\.title) == ["새 비행기"])
    }

    @Test func bringsTheNewOrderOfPushedBlocks() throws {
        defer { cleanUp() }
        let phone = try Phone(in: root)
        let trip = Trip(title: "파리", now: at(0))
        phone.context.insert(trip)
        for (index, title) in ["a", "b", "c"].enumerated() {
            var draft = BlockDraft(kind: .place, title: title)
            draft.start.day = day("2026-04-13")
            try phone.context.saveBlock(nil, in: trip, draft, now: at(Double(index)))
        }
        func order(_ trip: Trip) -> [String] {
            PlanLayout(blocks: trip.blocks, period: nil, extraDays: []).rows[.day(day("2026-04-13"))]!.map(\.block.title)
        }
        let other = try Phone(in: root)
        try other.restore(try phone.backUp())
        let layout = PlanLayout(blocks: trip.blocks, period: nil, extraDays: [])
        let slot = PlanSlot.day(day("2026-04-13"))
        try phone.context.moveBlock(layout.rows[slot]![2], to: slot, at: 0, in: layout, now: at(50))
        #expect(order(trip) == ["c", "a", "b"])
        try other.restore(try phone.backUp())
        #expect(order(try other.trip) == ["c", "a", "b"])
    }

    @Test func failedRestoreChangesNothing() throws {
        defer { cleanUp() }
        let old = try Phone(in: root)
        try old.fill()
        let backup = try old.backUp()
        let phone = try Phone(in: root)
        phone.context.insert(Trip(title: "오사카", now: at(0)))
        try phone.context.save()
        let before = try phone.context.backupData()
        #expect(throws: CocoaError.self) { try phone.restore(backup) { _ in throw CocoaError(.fileWriteOutOfSpace) } }
        #expect(try phone.context.backupData() == before)
        #expect(phone.previews.isEmpty)
        #expect(try phone.restore(backup).trips.added == 1)
    }

    @Test func rejectsBrokenFiles() throws {
        defer { cleanUp() }
        let phone = try Phone(in: root)
        try phone.fill()
        let good = try phone.backUp()
        let bytes = try Data(contentsOf: good)
        let url = root.appending(path: "broken.aar")

        for size in [0, 10, bytes.count / 2, bytes.count - 20] {
            try bytes.prefix(size).write(to: url)
            #expect(throws: BackupFailure.self) { try BackupFile.read(url) }
        }
        try Data("백업이 아닌 파일".utf8).write(to: url)
        #expect(throws: BackupFailure.notABackup) { try BackupFile.read(url) }

        let contents = try BackupFile.read(good)
        let data = try JSONEncoder().encode(contents.data)
        let names = phone.previews
        func write(_ change: (inout BackupManifest) -> Void = { _ in }, extra: [(String, Data)] = [], tamper: Bool = false) throws {
            var manifest = contents.manifest
            manifest.files = [.init(path: "data.json", data)] + names.map { .init(path: "previews/\($0.key)", $0.value) }
            change(&manifest)
            try BackupFile.write(to: url) { add in
                try add("manifest.json", try JSONEncoder().encode(manifest))
                try add("data.json", data)
                for (name, preview) in names { try add("previews/\(name)", tamper ? Data("x".utf8) : preview) }
                for (path, data) in extra { try add(path, data) }
            }
        }
        try write()
        #expect(try BackupFile.read(url).data == contents.data)
        try write(tamper: true)
        #expect(throws: BackupFailure.damaged) { try BackupFile.read(url) }
        try write { $0.counts.moments += 1 }
        #expect(throws: BackupFailure.damaged) { try BackupFile.read(url) }
        try write { $0.formatVersion = 2 }
        #expect(throws: BackupFailure.newerVersion) { try BackupFile.read(url) }

        let target = root.appending(path: "out/previews")
        for path in ["previews/../../escaped.jpg", "/tmp/escaped.jpg", "escaped.jpg"] {
            let extra = Data("x".utf8)
            try write({ $0.files.append(.init(path: path, extra)) }, extra: [(path, extra)])
            #expect(throws: BackupFailure.damaged) { try BackupFile.read(url, extractingTo: target) }
        }
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "escaped.jpg").path))
    }

    @Test func backsUpEvenWhenAPreviewIsGone() throws {
        defer { cleanUp() }
        let phone = try Phone(in: root)
        try phone.fill()
        let name = try phone.moment("하나").sortedMedia[0].previewFileName
        phone.files.remove([name])
        let backup = try phone.backUp()
        #expect(try BackupFile.read(backup).manifest.missingPreviews == [name])
        let other = try Phone(in: root)
        try other.restore(backup)
        #expect(try other.moment("하나").media.count == 2)
        #expect(other.previews.count == 1)
    }

    @Test func remindsAfterSevenDaysOnlyWhenChanged() {
        let week = 7 * 86_400.0
        #expect(!BackupReminder.isDue(last: nil, firstRecord: nil, lastChange: nil, now: at(0)))
        #expect(!BackupReminder.isDue(last: nil, firstRecord: at(0), lastChange: at(0), now: at(week - 1)))
        #expect(BackupReminder.isDue(last: nil, firstRecord: at(0), lastChange: at(0), now: at(week)))
        #expect(!BackupReminder.isDue(last: at(10), firstRecord: at(0), lastChange: at(5), now: at(week * 3)))
        #expect(BackupReminder.isDue(last: at(10), firstRecord: at(0), lastChange: at(11), now: at(week + 10)))
        #expect(BackupFile.name(Date(timeIntervalSince1970: 1_798_115_400), in: seoul) == "MemoryRoute-2026-12-24-2130.aar")
    }
}
