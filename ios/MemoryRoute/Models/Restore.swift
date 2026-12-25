import Foundation
import SwiftData

/// 복원으로 추가되거나 갱신되는 기록 수.
struct RestoreSummary: Equatable, Sendable {
    struct Count: Equatable, Sendable {
        var added = 0
        var updated = 0
    }

    var trips = Count()
    var blocks = Count()
    var moments = Count()
    /// 기록은 그대로인데 휴대폰에서 사라져 다시 넣는 미리보기.
    var repairedPreviews = 0

    var isEmpty: Bool { self == RestoreSummary() }
}

extension ModelContext {
    func backupData() throws -> BackupData {
        BackupData(trips: try fetch(FetchDescriptor<Trip>(sortBy: [SortDescriptor(\.createdAt)])).map(\.record))
    }

    /// 아무것도 바꾸지 않고 복원하면 달라질 수만 센다.
    func restoreSummary(_ data: BackupData, previews folder: URL, files: MediaFiles = .shared) throws -> RestoreSummary {
        try merge(data, previews: folder, files: files, apply: false).summary
    }

    /// 없는 기록은 추가하고, 있는 기록은 더 최근에 고친 쪽을 남긴다. 백업에 없는 기록은 건드리지 않는다.
    /// 중간에 실패하면 기존 기록을 그대로 둔다.
    @discardableResult
    func restore(
        _ data: BackupData, previews folder: URL, files: MediaFiles = .shared,
        commit: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> RestoreSummary {
        var copied: [String] = []
        do {
            let result = try merge(data, previews: folder, files: files, apply: true)
            copied = try files.copy(result.previews, from: folder)
            try commit(self)
            files.remove(result.unused)
            return result.summary
        } catch {
            rollback()
            files.remove(copied)
            throw error
        }
    }

    private struct MergeResult {
        var summary = RestoreSummary()
        /// 새로 넣을 미리보기와 더는 쓰지 않는 미리보기.
        var previews: Set<String> = []
        var unused: [String] = []
    }

    /// 미리 보여준 수와 실제 결과가 어긋나지 않게 두 경우 모두 여기서 센다.
    private func merge(_ data: BackupData, previews folder: URL, files: MediaFiles, apply: Bool) throws -> MergeResult {
        let trips = Dictionary(uniqueKeysWithValues: try fetch(FetchDescriptor<Trip>()).map { ($0.id, $0) })
        let blocks = Dictionary(uniqueKeysWithValues: try fetch(FetchDescriptor<PlanBlock>()).map { ($0.id, $0) })
        let moments = Dictionary(uniqueKeysWithValues: try fetch(FetchDescriptor<Moment>()).map { ($0.id, $0) })
        var result = MergeResult()

        func isAvailable(_ name: String) -> Bool {
            !FileManager.default.fileExists(atPath: files.url(name).path)
                && FileManager.default.fileExists(atPath: folder.appending(path: name).path)
        }

        for record in data.trips {
            var trip = trips[record.id]
            if let trip {
                if record.updatedAt > trip.updatedAt {
                    result.summary.trips.updated += 1
                    if apply { trip.apply(record) }
                }
            } else {
                result.summary.trips.added += 1
                if apply {
                    let new = Trip(record)
                    insert(new)
                    trip = new
                }
            }

            var restored: [UUID: PlanBlock] = [:]
            for record in record.blocks {
                // 출발과 복귀는 여행마다 하나씩이라, 새로 만든 것이 있으면 둘 중 최근 것을 남긴다.
                let sameRole = record.role == BlockRole.normal.rawValue
                    ? nil : trip?.blocks.first { $0.role.rawValue == record.role }
                if let block = blocks[record.id] ?? sameRole {
                    restored[record.id] = block
                    guard record.updatedAt > block.updatedAt else { continue }
                    result.summary.blocks.updated += 1
                    if apply { block.apply(record) }
                } else {
                    result.summary.blocks.added += 1
                    guard apply else { continue }
                    let block = PlanBlock(record)
                    insert(block)
                    block.trip = trip
                    restored[record.id] = block
                }
            }

            for record in record.moments {
                let existing = moments[record.id]
                if let existing, record.updatedAt <= existing.updatedAt {
                    let missing = existing.media.map(\.previewFileName).filter(isAvailable)
                    result.summary.repairedPreviews += missing.count
                    result.previews.formUnion(missing)
                    // 블록을 지울 때 끊긴 연결은 블록이 돌아오면 다시 잇는다.
                    if apply, existing.planBlock == nil, record.updatedAt == existing.updatedAt,
                       let block = record.planBlockID.flatMap({ restored[$0] }) {
                        existing.planBlock = block
                    }
                    continue
                }
                if existing == nil { result.summary.moments.added += 1 } else { result.summary.moments.updated += 1 }
                result.previews.formUnion(record.media.map(\.previewFileName).filter(isAvailable))
                guard apply else { continue }

                let moment = existing ?? Moment(record)
                if existing == nil {
                    insert(moment)
                    moment.trip = trip
                } else {
                    moment.apply(record)
                }
                moment.planBlock = record.planBlockID.flatMap { restored[$0] }

                let old = Dictionary(uniqueKeysWithValues: moment.media.map { ($0.id, $0) })
                let oldNames = Set(old.values.map(\.previewFileName))
                for item in record.media {
                    if let media = old[item.id] {
                        media.apply(item)
                    } else {
                        let media = Media(item)
                        insert(media)
                        media.moment = moment
                    }
                }
                let kept = Set(record.media.map(\.id))
                for (id, media) in old where !kept.contains(id) { delete(media) }
                result.unused += oldNames.subtracting(record.media.map(\.previewFileName))
            }
        }
        return result
    }
}
