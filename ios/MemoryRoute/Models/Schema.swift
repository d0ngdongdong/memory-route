import Foundation
import SwiftData

typealias Trip = SchemaV1.Trip
typealias Moment = SchemaV1.Moment
typealias Media = SchemaV1.Media
typealias PlanBlock = SchemaV1.PlanBlock

/// 휴대폰에 저장되는 형식. 실제 기록이 들어간 뒤 필드를 바꿀 때는
/// 이 버전을 고치지 말고 새 버전을 만들어 `MigrationPlan`에 추가한다.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Trip.self, Moment.self, Media.self, PlanBlock.self] }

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
        @Relationship(deleteRule: .cascade, inverse: \PlanBlock.trip) var blocks: [PlanBlock] = []
        /// 직접 추가한 날짜 구분선.
        private(set) var extraDayValues: [String] = []

        init(title: String, subtitle: String = "", period: TripPeriod? = nil, now: Date = .now) {
            id = UUID()
            self.title = title
            self.subtitle = subtitle
            startDayValue = period?.start.rawValue
            endDayValue = period?.end.rawValue
            createdAt = now
            updatedAt = now
        }

        var extraDays: [LocalDay] {
            get { extraDayValues.compactMap(LocalDay.init(rawValue:)) }
            set { extraDayValues = Set(newValue).sorted().map(\.rawValue) }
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
        /// 이 순간을 남긴 장소 블록. 블록을 지우면 비워진다.
        var planBlock: PlanBlock?
        /// 실제로 일어난 때. 정렬 기준이다.
        var capturedAt: Date
        /// 화면에 보일 날짜와 시각을 정하는 현지 시간대.
        var timeZoneID: String
        private(set) var timeSourceValue: String
        private(set) var latitude: Double?
        private(set) var longitude: Double?
        private(set) var locationSourceValue: String = LocationSource.none.rawValue
        private(set) var address: String = ""
        var placeName: String
        var note: String
        private(set) var createdAt: Date
        var updatedAt: Date
        @Relationship(deleteRule: .cascade, inverse: \Media.moment) var media: [Media] = []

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

        /// 위도와 경도는 항상 함께 있거나 함께 없다.
        var location: MomentLocation? {
            get {
                guard let latitude, let longitude,
                      let coordinate = Coordinate(latitude: latitude, longitude: longitude) else { return nil }
                return MomentLocation(
                    coordinate: coordinate, address: address,
                    source: LocationSource(rawValue: locationSourceValue) ?? .manual)
            }
            set {
                latitude = newValue?.coordinate.latitude
                longitude = newValue?.coordinate.longitude
                address = newValue?.address ?? ""
                locationSourceValue = (newValue?.source ?? LocationSource.none).rawValue
            }
        }

        var localDay: LocalDay { LocalDay(capturedAt, in: timeZone) }

        var sortedMedia: [Media] { media.sorted { $0.sortOrder < $1.sortOrder } }
    }

    /// 사진 앱에 있는 원본의 연결 정보와 앱에 저장한 미리보기. 원본은 복사하지 않는다.
    @Model
    final class Media {
        @Attribute(.unique) private(set) var id: UUID
        var moment: Moment?
        private(set) var kindValue: String
        /// 이 iPhone의 사진 앱에서 원본을 찾는 값.
        private(set) var localAssetID: String?
        /// 다른 iPhone에서 iCloud 사진으로 원본을 찾는 값.
        private(set) var cloudAssetID: String?
        private(set) var previewFileName: String
        private(set) var takenAt: Date?
        private(set) var durationSeconds: Double?
        var sortOrder: Int

        init(_ imported: ImportedMedia, previewFileName: String, sortOrder: Int) {
            id = UUID()
            kindValue = imported.kind.rawValue
            localAssetID = imported.localAssetID
            cloudAssetID = imported.cloudAssetID
            takenAt = imported.info.takenAt
            durationSeconds = imported.durationSeconds
            self.previewFileName = previewFileName
            self.sortOrder = sortOrder
        }

        var kind: MediaKind { MediaKind(rawValue: kindValue) ?? .photo }

        func relink(to imported: ImportedMedia, previewFileName: String) {
            localAssetID = imported.localAssetID
            cloudAssetID = imported.cloudAssetID
            takenAt = imported.info.takenAt
            durationSeconds = imported.durationSeconds
            self.previewFileName = previewFileName
        }
    }

    /// 계획의 장소, 숙소, 교통, 메모. 종류에 필요 없는 값은 비워 둔다.
    @Model
    final class PlanBlock {
        @Attribute(.unique) private(set) var id: UUID
        var trip: Trip?
        @Relationship(deleteRule: .nullify, inverse: \Moment.planBlock) var moments: [Moment] = []
        private(set) var kindValue: String
        private(set) var roleValue: String
        private(set) var title: String = ""
        private(set) var note: String = ""
        private(set) var transportModeValue: String?
        private(set) var confirmationCode: String = ""
        private(set) var link: String = ""

        private(set) var startDayValue: String?
        private(set) var startTimeValue: String?
        private(set) var startTimeZoneID: String = "GMT"
        private(set) var startPlaceName: String = ""
        private(set) var startAddress: String = ""
        private(set) var startLatitude: Double?
        private(set) var startLongitude: Double?

        private(set) var endDayValue: String?
        private(set) var endTimeValue: String?
        private(set) var endTimeZoneID: String = "GMT"
        private(set) var endPlaceName: String = ""
        private(set) var endAddress: String = ""
        private(set) var endLatitude: Double?
        private(set) var endLongitude: Double?

        /// 날짜 안에서 보이는 순서. endOrder는 체크아웃 줄에만 쓴다.
        var startOrder: Int = 0
        var endOrder: Int = 0
        private(set) var createdAt: Date
        var updatedAt: Date

        init(role: BlockRole, kind: BlockKind, now: Date = .now) {
            id = UUID()
            kindValue = kind.rawValue
            roleValue = role.rawValue
            createdAt = now
            updatedAt = now
        }

        var kind: BlockKind { BlockKind(rawValue: kindValue) ?? .note }
        var role: BlockRole { BlockRole(rawValue: roleValue) ?? .normal }
        var mode: TransportMode? { transportModeValue.flatMap(TransportMode.init(rawValue:)) }

        private(set) var start: PlanStop {
            get {
                PlanStop(
                    day: startDayValue.flatMap(LocalDay.init(rawValue:)), time: startTimeValue.flatMap(LocalTime.init(rawValue:)),
                    timeZone: TimeZone(identifier: startTimeZoneID) ?? .gmt,
                    place: PlanPlace(name: startPlaceName, address: startAddress, coordinate: coordinate(startLatitude, startLongitude)))
            }
            set {
                startDayValue = newValue.day?.rawValue
                startTimeValue = newValue.time?.rawValue
                startTimeZoneID = newValue.timeZone.identifier
                startPlaceName = newValue.place.name
                startAddress = newValue.place.address
                startLatitude = newValue.place.coordinate?.latitude
                startLongitude = newValue.place.coordinate?.longitude
            }
        }

        private(set) var end: PlanStop {
            get {
                PlanStop(
                    day: endDayValue.flatMap(LocalDay.init(rawValue:)), time: endTimeValue.flatMap(LocalTime.init(rawValue:)),
                    timeZone: TimeZone(identifier: endTimeZoneID) ?? .gmt,
                    place: PlanPlace(name: endPlaceName, address: endAddress, coordinate: coordinate(endLatitude, endLongitude)))
            }
            set {
                endDayValue = newValue.day?.rawValue
                endTimeValue = newValue.time?.rawValue
                endTimeZoneID = newValue.timeZone.identifier
                endPlaceName = newValue.place.name
                endAddress = newValue.place.address
                endLatitude = newValue.place.coordinate?.latitude
                endLongitude = newValue.place.coordinate?.longitude
            }
        }

        private func coordinate(_ latitude: Double?, _ longitude: Double?) -> Coordinate? {
            guard let latitude, let longitude else { return nil }
            return Coordinate(latitude: latitude, longitude: longitude)
        }

        var draft: BlockDraft {
            BlockDraft(
                kind: kind, role: role, title: title, note: note, start: start, end: end,
                mode: mode, confirmationCode: confirmationCode, link: link)
        }

        /// 종류와 역할은 만든 뒤 바꾸지 않는다.
        func apply(_ draft: BlockDraft) {
            title = draft.title
            note = draft.note
            start = draft.start
            end = draft.end
            transportModeValue = draft.mode?.rawValue
            confirmationCode = draft.confirmationCode
            link = draft.link
        }
    }
}

// MARK: 백업에 넣고 꺼내는 값

extension SchemaV1.Trip {
    convenience init(_ record: BackupData.TripRecord) {
        self.init(title: record.title, now: record.createdAt)
        id = record.id
        apply(record)
    }

    func apply(_ record: BackupData.TripRecord) {
        title = record.title
        subtitle = record.subtitle
        startDayValue = record.startDay
        endDayValue = record.endDay
        extraDayValues = record.extraDays
        updatedAt = record.updatedAt
    }

    var record: BackupData.TripRecord {
        .init(
            id: id, title: title, subtitle: subtitle, startDay: startDayValue, endDay: endDayValue,
            extraDays: extraDayValues, createdAt: createdAt, updatedAt: updatedAt,
            blocks: blocks.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }.map(\.record),
            moments: moments.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }.map(\.record))
    }
}

extension SchemaV1.PlanBlock {
    convenience init(_ record: BackupData.BlockRecord) {
        self.init(role: .normal, kind: .note, now: record.createdAt)
        id = record.id
        kindValue = record.kind
        roleValue = record.role
        apply(record)
    }

    func apply(_ record: BackupData.BlockRecord) {
        title = record.title
        note = record.note
        transportModeValue = record.transportMode
        confirmationCode = record.confirmationCode
        link = record.link
        startDayValue = record.start.day
        startTimeValue = record.start.time
        startTimeZoneID = record.start.timeZoneID
        startPlaceName = record.start.placeName
        startAddress = record.start.address
        startLatitude = record.start.latitude
        startLongitude = record.start.longitude
        endDayValue = record.end.day
        endTimeValue = record.end.time
        endTimeZoneID = record.end.timeZoneID
        endPlaceName = record.end.placeName
        endAddress = record.end.address
        endLatitude = record.end.latitude
        endLongitude = record.end.longitude
        startOrder = record.startOrder
        endOrder = record.endOrder
        updatedAt = record.updatedAt
    }

    var record: BackupData.BlockRecord {
        .init(
            id: id, kind: kindValue, role: roleValue, title: title, note: note, transportMode: transportModeValue,
            confirmationCode: confirmationCode, link: link,
            start: .init(
                day: startDayValue, time: startTimeValue, timeZoneID: startTimeZoneID, placeName: startPlaceName,
                address: startAddress, latitude: startLatitude, longitude: startLongitude),
            end: .init(
                day: endDayValue, time: endTimeValue, timeZoneID: endTimeZoneID, placeName: endPlaceName,
                address: endAddress, latitude: endLatitude, longitude: endLongitude),
            startOrder: startOrder, endOrder: endOrder, createdAt: createdAt, updatedAt: updatedAt)
    }
}

extension SchemaV1.Moment {
    convenience init(_ record: BackupData.MomentRecord) {
        self.init(capturedAt: record.capturedAt, timeZone: .gmt, timeSource: .manual, note: record.note, now: record.createdAt)
        id = record.id
        apply(record)
    }

    func apply(_ record: BackupData.MomentRecord) {
        capturedAt = record.capturedAt
        timeZoneID = record.timeZoneID
        timeSourceValue = record.timeSource
        latitude = record.latitude
        longitude = record.longitude
        locationSourceValue = record.locationSource
        address = record.address
        placeName = record.placeName
        note = record.note
        updatedAt = record.updatedAt
    }

    var record: BackupData.MomentRecord {
        .init(
            id: id, planBlockID: planBlock?.id, capturedAt: capturedAt, timeZoneID: timeZoneID,
            timeSource: timeSourceValue, latitude: latitude, longitude: longitude,
            locationSource: locationSourceValue, address: address, placeName: placeName, note: note,
            createdAt: createdAt, updatedAt: updatedAt, media: sortedMedia.map(\.record))
    }
}

extension SchemaV1.Media {
    convenience init(_ record: BackupData.MediaRecord) {
        self.init(
            ImportedMedia(kind: .photo, preview: Data()),
            previewFileName: record.previewFileName, sortOrder: record.sortOrder)
        id = record.id
        apply(record)
    }

    func apply(_ record: BackupData.MediaRecord) {
        kindValue = record.kind
        localAssetID = record.localAssetID
        cloudAssetID = record.cloudAssetID
        previewFileName = record.previewFileName
        takenAt = record.takenAt
        durationSeconds = record.durationSeconds
        sortOrder = record.sortOrder
    }

    var record: BackupData.MediaRecord {
        .init(
            id: id, kind: kindValue, localAssetID: localAssetID, cloudAssetID: cloudAssetID,
            previewFileName: previewFileName, takenAt: takenAt, durationSeconds: durationSeconds, sortOrder: sortOrder)
    }
}

struct TripPeriod: Hashable, Sendable {
    let start: LocalDay
    let end: LocalDay

    init(start: LocalDay, end: LocalDay) {
        self.start = start
        self.end = max(start, end)
    }

    var days: [LocalDay] { (0...nights).map(start.adding(days:)) }

    var nights: Int { end.days(since: start) }
}

enum MediaKind: String, Sendable {
    case photo, video
}

/// 사진 앱에서 고른 항목을 저장하기 직전의 값.
struct ImportedMedia: Sendable {
    var kind: MediaKind
    var preview: Data
    var localAssetID: String?
    var cloudAssetID: String?
    var info = PhotoInfo()
    var durationSeconds: Double?
}

enum TimeSource: String, Sendable {
    case current, photo, manual
}

enum LocationSource: String, Sendable {
    case current, photo, manual, none
}

struct MomentLocation: Equatable, Sendable {
    var coordinate: Coordinate
    var address = ""
    var source: LocationSource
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
