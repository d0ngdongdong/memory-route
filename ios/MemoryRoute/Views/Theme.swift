import SwiftUI

extension Color {
    static let ivory = Color(red: 0xFB / 255, green: 0xF4 / 255, blue: 0xE8 / 255)
    static let paper = Color(red: 0xFF / 255, green: 0xFA / 255, blue: 0xF1 / 255)
    static let ink = Color(red: 0x3E / 255, green: 0x31 / 255, blue: 0x29 / 255)
    static let mutedInk = Color(red: 0x76 / 255, green: 0x5F / 255, blue: 0x50 / 255)
    static let dash = Color(red: 0xB3 / 255, green: 0x95 / 255, blue: 0x7A / 255)
    static let divider = Color(red: 0xCD / 255, green: 0xB3 / 255, blue: 0x94 / 255)
    static let blush = Color(red: 0xF6 / 255, green: 0xE6 / 255, blue: 0xD8 / 255)
    static let brown80 = Color(red: 0x80 / 255, green: 0x54 / 255, blue: 0x3D / 255)
}

extension View {
    func paperCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Color.paper, in: .rect(cornerRadius: 20))
            .shadow(color: Color.ink.opacity(0.08), radius: 8, y: 3)
    }

    /// 저장이나 삭제가 실패했을 때 이유를 보여준다.
    func failureAlert(_ message: Binding<String?>) -> some View {
        alert("저장하지 못했어요", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

struct FloatingButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(minHeight: 52)
                .background(Color.brown80, in: .capsule)
                .shadow(color: Color.ink.opacity(0.25), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .padding(20)
    }
}

extension Moment {
    /// 장소 이름이 없으면 주소를 쓴다.
    var displayPlace: String {
        if !placeName.isEmpty { return placeName }
        guard let location else { return "" }
        return location.address.isEmpty ? "이름 없는 장소" : location.address
    }
}

enum Format {
    static let locale = Locale(identifier: "ko_KR")

    static func day(_ day: LocalDay, year: Bool = false) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: LocalDay.calendar(.gmt), timeZone: .gmt)
            .month(.wide).day().weekday(.wide)
        if year { style = style.year() }
        return day.noon(in: .gmt).formatted(style)
    }

    static func time(_ date: Date, in timeZone: TimeZone) -> String {
        let parts = LocalDay.calendar(timeZone).dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour!, parts.minute!)
    }

    /// 휴대폰 시간대의 날짜와 시각. 예: 2026년 12월 25일 오후 3:10
    static func dateTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale).year().month(.wide).day().hour().minute())
    }

    /// 예: Day 2 09:42, 기간이 없으면 4월 13일 09:42
    static func moment(_ moment: Moment, period: TripPeriod?) -> String {
        let time = time(moment.capturedAt, in: moment.timeZone)
        if case .day(let number, _) = Timeline.heading(for: moment.localDay, period: period) { return "Day \(number) \(time)" }
        return "\(shortDay(moment.localDay)) \(time)"
    }

    static func shortDay(_ day: LocalDay) -> String {
        day.noon(in: .gmt).formatted(
            Date.FormatStyle(locale: locale, calendar: LocalDay.calendar(.gmt), timeZone: .gmt).month(.wide).day())
    }

    static func period(_ period: TripPeriod?) -> String {
        guard let period else { return "기간 미정" }
        func text(_ day: LocalDay, year: Bool) -> String {
            var style = Date.FormatStyle(locale: locale, calendar: LocalDay.calendar(.gmt), timeZone: .gmt)
                .month(.wide).day()
            if year { style = style.year() }
            return day.noon(in: .gmt).formatted(style)
        }
        if period.nights == 0 { return text(period.start, year: true) + " · 당일" }
        let sameYear = period.start.rawValue.prefix(4) == period.end.rawValue.prefix(4)
        return "\(text(period.start, year: true)) – \(text(period.end, year: !sameYear))"
            + " · \(period.nights)박 \(period.nights + 1)일"
    }

    /// 시간대를 대표 도시 이름으로 보여준다. 예: 파리
    /// 도시를 모르고 시차만 알면 GMT+2처럼 보여준다.
    static func city(_ timeZone: TimeZone) -> String {
        if timeZone.identifier.hasPrefix("GMT") {
            return timeZone.localizedName(for: .shortStandard, locale: locale) ?? timeZone.identifier
        }
        return Date.now.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).timeZone(.exemplarLocation))
    }
}
