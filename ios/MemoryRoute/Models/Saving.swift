import Foundation
import SwiftData

struct MomentInput {
    enum MediaItem {
        case existing(Media)
        case new(ImportedMedia)
    }

    var note: String
    var placeName: String
    /// nil이면 시간을 바꾸지 않는다.
    var time: (capturedAt: Date, timeZone: TimeZone, source: TimeSource)?
    var location: MomentLocation?
    var media: [MediaItem] = []
    /// 새 순간에만 쓴다.
    var planBlock: PlanBlock?
}

/// 파일과 DB를 함께 바꾸는 작업. 새 파일은 DB보다 먼저 쓰고, 지울 파일은 DB를 저장한 뒤 지운다.
/// 중간에 실패하면 DB는 되돌리고 새 파일은 정리한다.
extension ModelContext {
    /// `commit`은 저장 실패를 시험할 때만 바꾼다.
    func saveMoment(
        _ existing: Moment?, in trip: Trip, _ input: MomentInput, now: Date = .now,
        files: MediaFiles = .shared, commit: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        let imported = input.media.compactMap { if case .new(let item) = $0 { item } else { nil } }
        var newNames = try files.write(imported.map(\.preview))[...]
        let written = Array(newNames)

        let moment: Moment
        if let existing {
            moment = existing
            moment.note = input.note
            moment.placeName = input.placeName
            moment.updatedAt = now
        } else {
            moment = Moment(
                capturedAt: input.time?.capturedAt ?? now, timeZone: input.time?.timeZone ?? .current,
                timeSource: input.time?.source ?? .current,
                placeName: input.placeName, note: input.note, now: now)
            insert(moment)
            moment.trip = trip
            moment.planBlock = input.planBlock
        }
        moment.location = input.location
        if let time = input.time {
            moment.capturedAt = time.capturedAt
            moment.timeZoneID = time.timeZone.identifier
            moment.timeSource = time.source
        }

        var kept: Set<UUID> = []
        let before = moment.media
        for (order, item) in input.media.enumerated() {
            switch item {
            case .existing(let media):
                media.sortOrder = order
                kept.insert(media.id)
            case .new(let item):
                let media = Media(item, previewFileName: newNames.removeFirst(), sortOrder: order)
                insert(media)
                media.moment = moment
            }
        }
        let removed = before.filter { !kept.contains($0.id) }
        let removedNames = removed.map(\.previewFileName)
        removed.forEach(delete)

        try finish(adding: written, removing: removedNames, files: files, commit: commit)
    }

    func relink(_ media: Media, to imported: ImportedMedia, files: MediaFiles = .shared) throws {
        let old = media.previewFileName
        let names = try files.write([imported.preview])
        media.relink(to: imported, previewFileName: names[0])
        media.moment?.updatedAt = .now
        try finish(adding: names, removing: [old], files: files)
    }

    func deleteMoment(_ moment: Moment, files: MediaFiles = .shared) throws {
        let names = moment.media.map(\.previewFileName)
        delete(moment)
        try finish(adding: [], removing: names, files: files)
    }

    func deleteTrip(_ trip: Trip, files: MediaFiles = .shared) throws {
        let names = trip.moments.flatMap(\.media).map(\.previewFileName)
        delete(trip)
        try finish(adding: [], removing: names, files: files)
    }

    /// 저장 도중 앱이 꺼져 남은 파일을 지운다. 목록을 읽지 못하면 아무것도 지우지 않는다.
    func removeOrphanedPreviews(files: MediaFiles = .shared) {
        guard let media = try? fetch(FetchDescriptor<Media>()) else { return }
        files.removeAll(except: Set(media.map(\.previewFileName)))
    }

    private func finish(
        adding added: [String], removing removed: [String], files: MediaFiles,
        commit: (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        do {
            try commit(self)
        } catch {
            rollback()
            files.remove(added)
            throw error
        }
        files.remove(removed)
    }
}
