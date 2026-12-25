import Foundation

/// 시각과 시간대가 없는 달력 날짜. `YYYY-MM-DD` 문자열로 저장한다.
struct LocalDay: Hashable, Comparable, Sendable {
    let rawValue: String

    /// 그 시간대의 달력에서 `date`가 속한 날짜.
    init(_ date: Date, in timeZone: TimeZone) {
        let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        rawValue = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    /// 형식이 틀리거나 달력에 없는 날짜면 nil이다.
    init?(rawValue: String) {
        let numbers = rawValue.split(separator: "-").compactMap { Int($0) }
        guard numbers.count == 3 else { return nil }
        let parts = DateComponents(year: numbers[0], month: numbers[1], day: numbers[2])
        guard let date = Self.calendar(.gmt).date(from: parts),
              LocalDay(date, in: .gmt).rawValue == rawValue else { return nil }
        self.rawValue = rawValue
    }

    /// 날짜 선택기에 넣을 값. 서머타임으로 자정이 없는 날을 피하려고 정오를 쓴다.
    func noon(in timeZone: TimeZone) -> Date {
        let numbers = rawValue.split(separator: "-").compactMap { Int($0) }
        let parts = DateComponents(year: numbers[0], month: numbers[1], day: numbers[2], hour: 12)
        return Self.calendar(timeZone).date(from: parts)!
    }

    func days(since other: LocalDay) -> Int {
        Self.calendar(.gmt)
            .dateComponents([.day], from: other.noon(in: .gmt), to: noon(in: .gmt)).day!
    }

    func adding(days: Int) -> LocalDay {
        LocalDay(Self.calendar(.gmt).date(byAdding: .day, value: days, to: noon(in: .gmt))!, in: .gmt)
    }

    static func < (lhs: LocalDay, rhs: LocalDay) -> Bool { lhs.rawValue < rhs.rawValue }

    static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
