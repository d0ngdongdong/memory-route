import Foundation
import SwiftData

/// 날짜 없는 현지 시각. `HH:mm`으로 저장한다.
struct LocalTime: Hashable, Comparable, Sendable {
    let minutes: Int

    init(hour: Int, minute: Int) { minutes = hour * 60 + minute }

    init(_ date: Date, in timeZone: TimeZone) {
        let parts = LocalDay.calendar(timeZone).dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour!, minute: parts.minute!)
    }

    init?(rawValue: String) {
        guard let match = rawValue.wholeMatch(of: /(\d\d):(\d\d)/),
              let hour = Int(match.1), let minute = Int(match.2), hour < 24, minute < 60 else { return nil }
        self.init(hour: hour, minute: minute)
    }

    var rawValue: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    func date(on day: LocalDay, in timeZone: TimeZone) -> Date {
        let calendar = LocalDay.calendar(timeZone)
        var parts = calendar.dateComponents([.year, .month, .day], from: day.noon(in: timeZone))
        parts.hour = minutes / 60
        parts.minute = minutes % 60
        return calendar.date(from: parts)!
    }

    static func < (lhs: LocalTime, rhs: LocalTime) -> Bool { lhs.minutes < rhs.minutes }
}

enum BlockKind: String, CaseIterable, Sendable {
    case place, lodging, transport, note
}

enum BlockRole: String, Sendable {
    case departure, `return`, normal
}

enum TransportMode: String, CaseIterable, Sendable {
    case flight, train, bus, car, ferry, other
}

struct PlanPlace: Equatable, Sendable {
    var name = ""
    var address = ""
    var coordinate: Coordinate?

    var isEmpty: Bool { name.isEmpty && coordinate == nil }
}

/// 방문·체크인·출발 또는 체크아웃·도착 한쪽.
struct PlanStop: Equatable, Sendable {
    var day: LocalDay?
    var time: LocalTime?
    var timeZone: TimeZone = .current
    var place = PlanPlace()
}

/// 편집 화면과 저장 사이에서 주고받는 블록의 내용.
struct BlockDraft: Equatable, Sendable {
    var kind: BlockKind
    var role = BlockRole.normal
    var title = ""
    var note = ""
    var start = PlanStop()
    var end = PlanStop()
    var mode: TransportMode?
    var confirmationCode = ""
    var link = ""

    /// 이름만 필수이고, 메모 블록은 내용만 필수다. 출발·복귀는 비워 둘 수 있다.
    var canSave: Bool {
        if role != .normal { return true }
        return !(kind == .note ? note : title).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 날짜 말고 적은 것이 있는지.
    var hasContent: Bool {
        !title.isEmpty || !note.isEmpty || mode != nil || !confirmationCode.isEmpty || !link.isEmpty
            || start.time != nil || end.time != nil || end.day != nil || !start.place.isEmpty || !end.place.isEmpty
    }

    /// 도착이 출발보다 빠르면 true. 시각을 모르면 판단하지 않는다.
    func arrivesTooEarly(defaultDay: LocalDay?) -> Bool {
        guard kind == .transport, let day = start.day ?? defaultDay, let from = start.time, let to = end.time else { return false }
        return to.date(on: end.day ?? day, in: end.timeZone) < from.date(on: day, in: start.timeZone)
    }

    /// 종류에 필요 없는 값을 비우고 글자 앞뒤 공백을 없앤다.
    func normalized() -> BlockDraft {
        var result = self
        func trim(_ path: WritableKeyPath<BlockDraft, String>) {
            result[keyPath: path] = result[keyPath: path].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        [\.title, \.note, \.confirmationCode, \.link, \.start.place.name, \.end.place.name].forEach(trim)
        if kind != .transport {
            result.mode = nil
            result.end.place = PlanPlace()
            result.start.place.name = ""
        }
        switch kind {
        case .transport: break
        case .lodging:
            if start.day == nil { result.end.day = nil }
            if let from = start.day, let to = end.day, to < from { result.end.day = from }
            if result.end.day == nil { result.end.time = nil }
        case .place, .note:
            result.end = PlanStop(timeZone: start.timeZone)
        }
        if kind == .note {
            result.title = ""
            result.confirmationCode = ""
            result.link = ""
            result.start.place = PlanPlace()
        }
        return result
    }
}

/// 계획에 보이는 한 줄. 숙소는 체크인과 체크아웃 두 줄로 나온다.
struct PlanRow: Identifiable {
    enum Part: String { case start, end }

    let block: PlanBlock
    let part: Part

    var id: String { "\(block.id)-\(part.rawValue)" }
    var day: LocalDay? { part == .start ? block.start.day : block.end.day }
    var time: LocalTime? { part == .start ? block.start.time : block.end.time }

    var order: Int {
        get { part == .start ? block.startOrder : block.endOrder }
        nonmutating set { if part == .start { block.startOrder = newValue } else { block.endOrder = newValue } }
    }
}

/// 블록이 놓이는 곳.
enum PlanSlot: Hashable {
    case day(LocalDay), undated

    var day: LocalDay? { if case .day(let day) = self { day } else { nil } }
}

/// 화면에 위에서 아래로 놓이는 항목.
enum PlanItem: Identifiable {
    case departure, `return`
    case header(PlanSlot)
    case row(PlanRow)
    case add(PlanSlot)

    var id: String {
        switch self {
        case .departure: "departure"
        case .return: "return"
        case .header(let slot): "header-\(slot.day?.rawValue ?? "")"
        case .row(let row): row.id
        case .add(let slot): "add-\(slot.day?.rawValue ?? "")"
        }
    }
}

/// 블록, 여행 기간, 직접 추가한 날짜를 합쳐 만든 계획의 순서. 저장하지 않는다.
struct PlanLayout {
    let days: [LocalDay]
    let rows: [PlanSlot: [PlanRow]]
    /// nil이면 목록의 맨 처음과 맨 끝에 둔다.
    let departureDay: LocalDay?
    let returnDay: LocalDay?

    init(blocks: [PlanBlock], period: TripPeriod?, extraDays: [LocalDay]) {
        departureDay = blocks.first { $0.role == .departure }?.start.day ?? period?.start
        returnDay = blocks.first { $0.role == .return }?.start.day ?? period?.end

        let all = blocks.filter { $0.role == .normal }.flatMap { block in
            block.kind == .lodging && block.end.day != nil
                ? [PlanRow(block: block, part: .start), PlanRow(block: block, part: .end)]
                : [PlanRow(block: block, part: .start)]
        }
        rows = Dictionary(grouping: all) { $0.day.map(PlanSlot.day) ?? .undated }
            .mapValues { $0.sorted { ($0.order, $0.block.createdAt) < ($1.order, $1.block.createdAt) } }

        var days = Set(extraDays + (period?.days ?? []) + all.compactMap(\.day))
        if let departureDay { days.insert(departureDay) }
        if let returnDay { days.insert(returnDay) }
        self.days = days.sorted()
    }

    var items: [PlanItem] {
        var items: [PlanItem] = departureDay == nil ? [.departure] : []
        let undated = (rows[.undated] ?? []).map(PlanItem.row)
        // 날짜가 하나도 없으면 출발과 복귀 사이에 그대로 늘어놓는다.
        if days.isEmpty { return items + undated + [.add(.undated), .return] }
        for day in days {
            items.append(.header(.day(day)))
            if day == departureDay { items.append(.departure) }
            items += (rows[.day(day)] ?? []).map(PlanItem.row)
            items.append(.add(.day(day)))
            if day == returnDay { items.append(.return) }
        }
        if returnDay == nil { items.append(.return) }
        if !undated.isEmpty { items += [.header(.undated)] + undated }
        return items
    }

    /// 화면의 `source`번째 줄을 `offset` 자리에 놓았을 때 들어갈 날짜와 순서.
    func destination(from source: Int, to offset: Int) -> (row: PlanRow, slot: PlanSlot, index: Int)? {
        var items = items
        guard items.indices.contains(source), case .row(let row) = items.remove(at: source) else { return nil }
        let above = items.prefix(offset > source ? offset - 1 : offset)
        var slot = days.first.map(PlanSlot.day) ?? .undated
        var index = 0
        for item in above {
            switch item {
            case .header(let header): (slot, index) = (header, 0)
            case .row: index += 1
            default: break
            }
        }
        return (row, slot, index)
    }

    /// VoiceOver에서 한 칸 위나 아래로 옮길 자리. 날짜의 끝에서는 옆 날짜로 넘어간다.
    func neighbor(of row: PlanRow, up: Bool) -> (slot: PlanSlot, index: Int)? {
        let slot = row.day.map(PlanSlot.day) ?? .undated
        guard let siblings = rows[slot], let index = siblings.firstIndex(where: { $0.id == row.id }) else { return nil }
        if siblings.indices.contains(up ? index - 1 : index + 1) { return (slot, up ? index - 1 : index + 1) }
        let slots = days.map(PlanSlot.day) + (rows[.undated] == nil ? [] : [.undated])
        guard let place = slots.firstIndex(of: slot), slots.indices.contains(up ? place - 1 : place + 1) else { return nil }
        let next = slots[up ? place - 1 : place + 1]
        return (next, up ? rows[next]?.count ?? 0 : 0)
    }

    /// 여행 중 오늘 남은 일정 가운데 가장 가까운 것.
    static func next(in blocks: [PlanBlock], period: TripPeriod?, now: Date) -> (row: PlanRow, date: Date)? {
        guard let period, (period.start...period.end).contains(LocalDay(now, in: .current)) else { return nil }
        return blocks.flatMap { [PlanRow(block: $0, part: .start), PlanRow(block: $0, part: .end)] }
            .compactMap { row -> (row: PlanRow, date: Date)? in
                let block = row.block
                if row.part == .end && block.kind != .lodging { return nil }
                let fallback = block.role == .departure ? period.start : block.role == .return ? period.end : nil
                guard let day = row.day ?? fallback, let time = row.time else { return nil }
                let zone = row.part == .start ? block.start.timeZone : block.end.timeZone
                let date = time.date(on: day, in: zone)
                return date > now && day == LocalDay(now, in: zone) ? (row, date) : nil
            }
            .min { $0.date < $1.date }
    }
}

enum PlanFailure: LocalizedError {
    case checkoutBeforeCheckin
    var errorDescription: String? { "체크아웃은 체크인보다 빠를 수 없어요." }
}

extension ModelContext {
    /// 새 블록이나 날짜·시각이 바뀐 블록은 시간에 맞는 자리에 넣고, 나머지는 있던 순서를 지킨다.
    @discardableResult
    func saveBlock(_ existing: PlanBlock?, in trip: Trip, _ draft: BlockDraft, now: Date = .now) throws -> PlanBlock {
        let draft = draft.normalized()
        // 출발과 복귀는 여행마다 하나씩만 둔다.
        let existing = existing ?? (draft.role == .normal ? nil : trip.blocks.first { $0.role == draft.role })
        let old = existing?.draft
        let block = existing ?? PlanBlock(role: draft.role, kind: draft.kind, now: now)
        if existing == nil {
            insert(block)
            block.trip = trip
        }
        block.apply(draft)
        block.updatedAt = now
        if draft.role == .normal {
            let layout = PlanLayout(blocks: trip.blocks, period: nil, extraDays: [])
            if old == nil || old?.start.day != draft.start.day || old?.start.time != draft.start.time {
                place(PlanRow(block: block, part: .start), in: layout, now: now)
            }
            if draft.kind == .lodging, draft.end.day != nil,
               old == nil || old?.end.day != draft.end.day || old?.end.time != draft.end.time {
                place(PlanRow(block: block, part: .end), in: layout, now: now)
            }
        }
        try saveOrRollback()
        return block
    }

    func moveBlock(_ row: PlanRow, to slot: PlanSlot, at index: Int, in layout: PlanLayout, now: Date = .now) throws {
        let block = row.block
        var draft = block.draft
        if row.part == .end {
            draft.end.day = slot.day
        } else {
            // 밤을 넘기는 교통편은 도착 날짜도 같이 옮긴다.
            if draft.kind == .transport, let from = draft.start.day, let to = slot.day, let arrival = draft.end.day {
                draft.end.day = arrival.adding(days: to.days(since: from))
            }
            draft.start.day = slot.day
        }
        if draft.kind == .lodging, let from = draft.start.day, let to = draft.end.day, to < from {
            throw PlanFailure.checkoutBeforeCheckin
        }
        if slot.day == nil, draft.kind == .transport { draft.end.day = nil }
        block.apply(draft.normalized())
        block.updatedAt = now
        var siblings = (layout.rows[slot] ?? []).filter { $0.id != row.id }
        siblings.insert(row, at: min(index, siblings.count))
        renumber(siblings, now: now)
        try saveOrRollback()
    }

    /// 연결된 순간은 남긴다.
    func deleteBlock(_ block: PlanBlock) throws {
        delete(block)
        try saveOrRollback()
    }

    private func place(_ row: PlanRow, in layout: PlanLayout, now: Date) {
        let slot = row.day.map(PlanSlot.day) ?? .undated
        var siblings = (layout.rows[slot] ?? []).filter { $0.id != row.id }
        // 시각이 없으면 체크아웃은 그날의 처음, 나머지는 끝에 둔다.
        var index = row.part == .end ? 0 : siblings.count
        if let time = row.time {
            if let last = siblings.lastIndex(where: { $0.time.map { $0 <= time } ?? false }) {
                index = last + 1
            } else if let first = siblings.firstIndex(where: { $0.time != nil }) {
                index = first
            }
        }
        siblings.insert(row, at: index)
        renumber(siblings, now: now)
    }

    private func renumber(_ rows: [PlanRow], now: Date) {
        for (order, row) in rows.enumerated() where row.order != order {
            row.order = order
            // 복원할 때 밀려난 블록의 순서도 최근 것을 따르게 한다.
            row.block.updatedAt = now
        }
    }
}
