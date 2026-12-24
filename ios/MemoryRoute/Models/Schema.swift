import Foundation
import SwiftData

typealias Trip = SchemaV1.Trip
typealias Moment = SchemaV1.Moment

/// 휴대폰에 저장되는 형식. 실제 기록이 들어간 뒤 필드를 바꿀 때는
/// 이 버전을 고치지 말고 새 버전을 만들어 `MigrationPlan`에 추가한다.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Trip.self, Moment.self] }

    @Model
    final class Trip {
        @Attribute(.unique) private(set) var id: UUID
        var title: String
        var subtitle: String
        private(set) var startDayValue: String?
        private(set) var endDayValue: String?
        private(set) var createdAt: Date
        var updatedAt: Date
        @Relationship(deleteRule: .cascade, inverse: \Moment.trip) var moments: [Moment] = []

        init(title: String, subtitle: String = "", period: TripPeriod? = nil, now: Date = .now) {
            id = UUID()
            self.title = title
            self.subtitle = subtitle
            startDayValue = period?.start.rawValue
            endDayValue = period?.end.rawValue
            createdAt = now
            updatedAt = now
        }

        /// 시작일과 종료일은 항상 함께 있거나 함께 없다.
        var period: TripPeriod? {
            get {
                guard let start = startDayValue.flatMap(LocalDay.init(rawValue:)),
                      let end = endDayValue.flatMap(LocalDay.init(rawValue:)) else { return nil }
                return TripPeriod(start: start, end: end)
            }
            set {
                startDayValue = newValue?.start.rawValue
                endDayValue = newValue?.end.rawValue
            }
        }
    }

    @Model
    final class Moment {
        @Attribute(.unique) private(set) var id: UUID
        var trip: Trip?
        /// 실제로 일어난 때. 정렬 기준이다.
        var capturedAt: Date
        /// 화면에 보일 날짜와 시각을 정하는 현지 시간대.
        var timeZoneID: String
        private(set) var timeSourceValue: String
        var placeName: String
        var note: String
        private(set) var createdAt: Date
        var updatedAt: Date

        init(capturedAt: Date, timeZone: TimeZone, timeSource: TimeSource,
             placeName: String = "", note: String, now: Date = .now) {
            id = UUID()
            self.capturedAt = capturedAt
            timeZoneID = timeZone.identifier
            timeSourceValue = timeSource.rawValue
            self.placeName = placeName
            self.note = note
            createdAt = now
            updatedAt = now
        }

        var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .gmt }

        var timeSource: TimeSource {
            get { TimeSource(rawValue: timeSourceValue) ?? .manual }
            set { timeSourceValue = newValue.rawValue }
        }

        var localDay: LocalDay { LocalDay(capturedAt, in: timeZone) }
    }
}

struct TripPeriod: Hashable, Sendable {
    let start: LocalDay
    let end: LocalDay

    init(start: LocalDay, end: LocalDay) {
        self.start = start
        self.end = max(start, end)
    }

    var nights: Int { end.days(since: start) }
}

enum TimeSource: String, Sendable {
    case current, photo, manual
}

enum MigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum Store {
    /// `url`은 테스트에서만 넘긴다. 앱은 Application Support에 저장한다.
    @MainActor
    static func open(at url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schema, migrationPlan: MigrationPlan.self, configurations: configuration)
        // 저장 실패를 화면에 알리려고 자동 저장 대신 직접 저장한다.
        container.mainContext.autosaveEnabled = false
        return container
    }
}

extension ModelContext {
    /// 저장하지 못하면 바꾼 내용을 되돌리고 오류를 던진다.
    func saveOrRollback() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
