import Foundation
import ImageIO
import SwiftData
import Testing
import UIKit
@testable import MemoryRoute

private let paris = TimeZone(identifier: "Europe/Paris")!
private let seoul = TimeZone(identifier: "Asia/Seoul")!

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }
private func day(_ value: String) -> LocalDay { LocalDay(rawValue: value)! }

struct LocalDayTests {
    @Test func usesTheMomentsOwnTimeZone() {
        let evening = date("2026-04-12T18:00:00Z")
        #expect(LocalDay(evening, in: paris).rawValue == "2026-04-12")
        #expect(LocalDay(evening, in: seoul).rawValue == "2026-04-13")
    }

    @Test func rejectsInvalidDates() {
        #expect(LocalDay(rawValue: "2026-02-30") == nil)
        #expect(LocalDay(rawValue: "2026-2-3") == nil)
        #expect(LocalDay(rawValue: "") == nil)
        #expect(LocalDay(rawValue: "2028-02-29") != nil)
    }

    @Test func countsDaysAcrossDaylightSaving() {
        #expect(day("2026-03-30").days(since: day("2026-03-28")) == 2)
        #expect(day("2027-01-01").days(since: day("2026-12-31")) == 1)
    }

    @Test func changingTimeZoneKeepsTheWallClock() {
        let changed = date("2026-04-12T09:00:00Z").keepingWallClock(from: seoul, to: paris)
        #expect(changed == date("2026-04-12T16:00:00Z"))
        #expect(Format.time(changed, in: paris) == "18:00")
    }
}

struct PhotoInfoTests {
    private let tower = Coordinate(latitude: 48.8584, longitude: 2.2945)
    private let evening = date("2026-04-12T16:00:00Z")
    /// 카메라 시계의 18:00.
    private let clock = date("2026-04-12T18:00:00Z")

    private func localTime(_ stamp: PhotoInfo.Stamp?) -> String? {
        stamp.map { "\(LocalDay($0.date, in: $0.timeZone).rawValue) \(Format.time($0.date, in: $0.timeZone))" }
    }

    @Test func showsParisTimeOnAKoreanPhone() {
        let info = PhotoInfo(instant: evening, wallClock: clock, offset: 7200, coordinate: tower)
        let online = info.stamp(placeZone: paris, phoneZone: seoul)
        #expect(online == .init(date: evening, timeZone: paris, isCertain: true))
        #expect(localTime(online) == "2026-04-12 18:00")

        let offline = info.stamp(placeZone: nil, phoneZone: seoul)
        #expect(offline?.date == evening)
        #expect(offline?.isCertain == true)
        #expect(localTime(offline) == "2026-04-12 18:00")
        // 저장했다 다시 읽어도 같은 시간대다.
        #expect(TimeZone(identifier: offline!.timeZone.identifier)?.secondsFromGMT() == 7200)
        #expect(Format.city(offline!.timeZone) == "GMT+2")
    }

    @Test func keepsTheCameraClockWithoutOffset() {
        // 사진 앱은 시차를 모르면 서울 18:00으로 짐작한다.
        let guessed = PhotoInfo(instant: date("2026-04-12T09:00:00Z"), wallClock: clock, coordinate: tower)
        #expect(guessed.stamp(placeZone: paris, phoneZone: seoul) == .init(date: evening, timeZone: paris, isCertain: true))
        let unknown = guessed.stamp(placeZone: nil, phoneZone: seoul)
        #expect(unknown?.isCertain == false)
        #expect(localTime(unknown) == "2026-04-12 18:00")
    }

    @Test func followsDatesEditedInPhotos() {
        let edited = date("2026-04-20T01:23:45Z")
        let info = PhotoInfo(instant: edited, wallClock: clock)
        #expect(info.stamp(placeZone: paris, phoneZone: seoul)?.date == edited)
    }

    @Test func usesThePhoneZoneWhenTheOffsetMatches() {
        let info = PhotoInfo(instant: evening, wallClock: date("2026-04-13T01:00:00Z"), offset: 32400)
        #expect(info.stamp(placeZone: nil, phoneZone: seoul) == .init(date: evening, timeZone: seoul, isCertain: true))
        #expect(PhotoInfo().stamp(placeZone: paris, phoneZone: seoul) == nil)
    }

    @Test func readsImageMetadata() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        let data = NSMutableData()
        let output = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(output, try #require(image.cgImage), [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:01:05 23:30:10", kCGImagePropertyExifOffsetTimeOriginal: "-03:30"],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 33.5, kCGImagePropertyGPSLatitudeRef: "S",
                kCGImagePropertyGPSLongitude: 70.25, kCGImagePropertyGPSLongitudeRef: "W"],
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(output))
        let info = PhotoInfo(imageSource: try #require(CGImageSourceCreateWithData(data, nil)))
        #expect(info.wallClock == date("2026-01-05T23:30:10Z"))
        #expect(info.offset == -12600)
        #expect(info.takenAt == date("2026-01-06T03:00:10Z"))
        let place = try #require(info.coordinate)
        #expect(abs(place.latitude + 33.5) < 0.0001 && abs(place.longitude + 70.25) < 0.0001)
    }

    @Test func readsVideoMetadataText() {
        var info = PhotoInfo()
        info.read(videoDate: "2026-04-12T18:00:00+0200")
        #expect(info.takenAt == evening)
        #expect(Coordinate(iso6709: "+48.8584+002.2945+035.000/") == tower)
        #expect(Coordinate(iso6709: "-33.5-070.25/") == Coordinate(latitude: -33.5, longitude: -70.25))
        #expect(Coordinate(latitude: 0, longitude: 0) == nil)
        #expect(Coordinate(latitude: 91, longitude: 0) == nil)
    }
}

@MainActor
struct TimelineTests {
    private func moment(_ iso: String, note: String, zone: TimeZone = paris, created: String = "2026-05-01T00:00:00Z") -> Moment {
        Moment(capturedAt: date(iso), timeZone: zone, timeSource: .manual, note: note, now: date(created))
    }

    @Test func groupsByDayInCapturedOrder() {
        let period = TripPeriod(start: day("2026-04-12"), end: day("2026-04-13"))
        let sections = Timeline.sections([
            moment("2026-04-13T08:00:00Z", note: "c"),
            moment("2026-04-12T10:00:00Z", note: "b2", created: "2026-05-02T00:00:00Z"),
            moment("2026-04-12T10:00:00Z", note: "b1"),
            moment("2026-04-10T10:00:00Z", note: "a1"),
            moment("2026-04-11T10:00:00Z", note: "a2"),
            moment("2026-04-20T10:00:00Z", note: "d"),
        ], period: period)
        #expect(sections.map(\.id) == [
            .beforeTrip, .day(1, day("2026-04-12")), .day(2, day("2026-04-13")), .day(9, day("2026-04-20")),
        ])
        #expect(sections.flatMap(\.moments).map(\.note) == ["a1", "a2", "b1", "b2", "c", "d"])
    }

    @Test func showsOnlyDatesWithoutPeriod() {
        let sections = Timeline.sections([moment("2026-04-12T10:00:00Z", note: "a")], period: nil)
        #expect(sections.map(\.id) == [.date(day("2026-04-12"))])
    }
}

@MainActor
struct StoreTests {
    /// 앱을 껐다 켠 것처럼 매번 저장 파일을 새로 연다.
    @Test func keepsEditsAndDeletesAfterReopening() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")

        do {
            let container = try Store.open(at: url)
            let context = container.mainContext
            let trip = Trip(title: "파리")
            let other = Trip(title: "오사카")
            context.insert(trip)
            context.insert(other)
            for (note, owner) in [("하나", trip), ("둘", trip), ("셋", other)] {
                let moment = Moment(capturedAt: .now, timeZone: paris, timeSource: .current, note: note)
                context.insert(moment)
                moment.trip = owner
            }
            try context.saveOrRollback()
        }
        do {
            let container = try Store.open(at: url)
            let context = container.mainContext
            let trip = try #require(try context.fetch(FetchDescriptor<Trip>()).first { $0.title == "파리" })
            #expect(trip.period == nil)
            #expect(trip.moments.count == 2)
            trip.title = "파리 봄 여행"
            trip.period = TripPeriod(start: day("2026-04-12"), end: day("2026-04-16"))
            context.delete(try #require(trip.moments.first { $0.note == "둘" }))
            try context.saveOrRollback()
        }
        do {
            let container = try Store.open(at: url)
            let context = container.mainContext
            let trip = try #require(try context.fetch(FetchDescriptor<Trip>()).first { $0.title == "파리 봄 여행" })
            #expect(trip.period?.nights == 4)
            #expect(trip.moments.map(\.note) == ["하나"])
            #expect(trip.moments.first?.timeZone == paris)
            context.delete(trip)
            try context.saveOrRollback()
        }
        let container = try Store.open(at: url)
        #expect(try container.mainContext.fetch(FetchDescriptor<Trip>()).map(\.title) == ["오사카"])
        #expect(try container.mainContext.fetch(FetchDescriptor<Moment>()).map(\.note) == ["셋"])
    }
}

@MainActor
struct MediaTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var files: MediaFiles { MediaFiles(folder: folder.appending(path: "Previews")) }

    private var fileCount: Int {
        (try? FileManager.default.contentsOfDirectory(atPath: files.folder.path).count) ?? 0
    }

    private func open() throws -> ModelContainer {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try Store.open(at: folder.appending(path: "test.store"))
    }

    private func photo(_ id: String) -> ImportedMedia {
        ImportedMedia(kind: .photo, preview: Data(id.utf8), localAssetID: id)
    }

    @Test func savesReordersAndRemovesMedia() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let container = try open()
            let context = container.mainContext
            let trip = Trip(title: "파리")
            context.insert(trip)
            try context.saveMoment(nil, in: trip, MomentInput(
                note: "", placeName: "", media: [.new(photo("a")), .new(photo("b"))]), files: files)
        }
        let container = try open()
        let context = container.mainContext
        let trip = try #require(try context.fetch(FetchDescriptor<Trip>()).first)
        let moment = try #require(trip.moments.first)
        #expect(moment.sortedMedia.map(\.localAssetID) == ["a", "b"])
        #expect(fileCount == 2)

        let b = moment.sortedMedia[1]
        try context.saveMoment(moment, in: trip, MomentInput(
            note: "메모", placeName: "", media: [.new(photo("c")), .existing(b)]), files: files)
        #expect(moment.sortedMedia.map(\.localAssetID) == ["c", "b"])
        #expect(fileCount == 2)
        #expect(try moment.sortedMedia.map { try Data(contentsOf: files.url($0.previewFileName)) } == [Data("c".utf8), Data("b".utf8)])

        try context.relink(b, to: photo("b2"), files: files)
        #expect(b.localAssetID == "b2")
        #expect(fileCount == 2)

        try context.deleteTrip(trip, files: files)
        #expect(try context.fetch(FetchDescriptor<Media>()).isEmpty)
        #expect(fileCount == 0)
    }

    @Test func savesAndClearsPhotoTimeAndLocation() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let place = MomentLocation(
            coordinate: try #require(Coordinate(latitude: 48.8584, longitude: 2.2945)), address: "파리", source: .photo)
        let taken = date("2026-04-12T18:30:00Z")
        do {
            let container = try open()
            let trip = Trip(title: "파리")
            container.mainContext.insert(trip)
            var item = photo("a")
            item.info.instant = taken
            try container.mainContext.saveMoment(nil, in: trip, MomentInput(
                note: "", placeName: "", time: (taken, paris, .photo), location: place, media: [.new(item)]), files: files)
        }
        let container = try open()
        let moment = try #require(try container.mainContext.fetch(FetchDescriptor<Moment>()).first)
        #expect(moment.location == place)
        #expect(moment.timeSource == .photo)
        #expect(moment.media.first?.takenAt == taken)
        #expect(moment.localDay.rawValue == "2026-04-12")

        try container.mainContext.saveMoment(moment, in: try #require(moment.trip), MomentInput(
            note: "메모", placeName: ""), files: files)
        #expect(moment.location == nil)
        #expect(moment.latitude == nil && moment.longitude == nil)
        #expect(moment.capturedAt == taken)
    }

    @Test func failedSaveKeepsOldRecordAndCleansNewFiles() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let context = container.mainContext
        let trip = Trip(title: "파리")
        context.insert(trip)
        try context.saveMoment(nil, in: trip, MomentInput(note: "원래", placeName: "", media: [.new(photo("a"))]), files: files)
        let moment = try #require(trip.moments.first)

        #expect(throws: CocoaError.self) {
            try context.saveMoment(
                moment, in: trip, MomentInput(note: "바뀜", placeName: "", media: [.new(photo("b"))]),
                files: files, commit: { _ in throw CocoaError(.fileWriteOutOfSpace) })
        }
        #expect(moment.note == "원래")
        #expect(try context.fetch(FetchDescriptor<Media>()).map(\.localAssetID) == ["a"])
        #expect(fileCount == 1)
    }

    @Test func removesOnlyOrphanedPreviews() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open()
        let context = container.mainContext
        let trip = Trip(title: "파리")
        context.insert(trip)
        try context.saveMoment(nil, in: trip, MomentInput(note: "", placeName: "", media: [.new(photo("a"))]), files: files)
        _ = try files.write([Data("orphan".utf8)])
        #expect(fileCount == 2)
        context.removeOrphanedPreviews(files: files)
        let kept = try #require(try context.fetch(FetchDescriptor<Media>()).first)
        #expect(fileCount == 1)
        #expect(FileManager.default.fileExists(atPath: files.url(kept.previewFileName).path))
    }

    @Test func previewIsAtMost2048Pixels() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let large = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: format).image {
            UIColor.brown.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
        }
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Preview.jpeg(large).write(to: url)
        let small = try #require(Preview.image(at: url, maxPixel: Preview.maxPixel))
        #expect(small.size == CGSize(width: 2048, height: 1536))
    }
}
