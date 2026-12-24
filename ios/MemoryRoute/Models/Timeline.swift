import Foundation

/// 타임라인에서 같은 제목 아래 묶이는 순간들.
struct TimelineSection: Identifiable {
    enum Heading: Hashable {
        case beforeTrip
        case day(Int, LocalDay)
        case date(LocalDay)
    }

    let id: Heading
    var moments: [Moment]
}

enum Timeline {
    static func sections(_ moments: [Moment], period: TripPeriod?) -> [TimelineSection] {
        let sorted = moments.sorted {
            ($0.capturedAt, $0.createdAt) < ($1.capturedAt, $1.createdAt)
        }
        var sections: [TimelineSection] = []
        for moment in sorted {
            let heading = heading(for: moment.localDay, period: period)
            // 시간대가 다른 순간이 섞이면 같은 날짜가 떨어져 나올 수 있어 기존 묶음을 먼저 찾는다.
            if let index = sections.firstIndex(where: { $0.id == heading }) {
                sections[index].moments.append(moment)
            } else {
                sections.append(TimelineSection(id: heading, moments: [moment]))
            }
        }
        return sections
    }

    static func heading(for day: LocalDay, period: TripPeriod?) -> TimelineSection.Heading {
        guard let period else { return .date(day) }
        let offset = day.days(since: period.start)
        return offset < 0 ? .beforeTrip : .day(offset + 1, day)
    }
}

extension Date {
    /// 시간대를 바꿔도 화면에 보이는 현지 날짜와 시각이 그대로이도록 절대 시각을 다시 계산한다.
    func keepingWallClock(from old: TimeZone, to new: TimeZone) -> Date {
        let parts = LocalDay.calendar(old)
            .dateComponents([.year, .month, .day, .hour, .minute, .second], from: self)
        return LocalDay.calendar(new).date(from: parts) ?? self
    }
}
