import AppleArchive
import CryptoKit
import Foundation
import System
import UniformTypeIdentifiers

/// 백업 파일의 data.json. DB 형식이 바뀌어도 예전 백업을 읽을 수 있게 DB 모델과 따로 둔다.
/// 필드를 바꿀 때는 `BackupManifest.currentVersion`을 올리고 예전 버전도 읽게 한다.
struct BackupData: Codable, Equatable, Sendable {
    var trips: [TripRecord]

    struct TripRecord: Codable, Equatable, Sendable {
        var id: UUID
        var title: String
        var subtitle: String
        var startDay: String?
        var endDay: String?
        var extraDays: [String]
        var createdAt: Date
        var updatedAt: Date
        var blocks: [BlockRecord]
        var moments: [MomentRecord]
    }

    struct StopRecord: Codable, Equatable, Sendable {
        var day: String?
        var time: String?
        var timeZoneID: String
        var placeName: String
        var address: String
        var latitude: Double?
        var longitude: Double?
    }

    struct BlockRecord: Codable, Equatable, Sendable {
        var id: UUID
        var kind: String
        var role: String
        var title: String
        var note: String
        var transportMode: String?
        var confirmationCode: String
        var link: String
        var start: StopRecord
        var end: StopRecord
        var startOrder: Int
        var endOrder: Int
        var createdAt: Date
        var updatedAt: Date
    }

    struct MomentRecord: Codable, Equatable, Sendable {
        var id: UUID
        var planBlockID: UUID?
        var capturedAt: Date
        var timeZoneID: String
        var timeSource: String
        var latitude: Double?
        var longitude: Double?
        var locationSource: String
        var address: String
        var placeName: String
        var note: String
        var createdAt: Date
        var updatedAt: Date
        var media: [MediaRecord]
    }

    struct MediaRecord: Codable, Equatable, Sendable {
        var id: UUID
        var kind: String
        var localAssetID: String?
        var cloudAssetID: String?
        var previewFileName: String
        var takenAt: Date?
        var durationSeconds: Double?
        var sortOrder: Int
    }

    var blocks: [BlockRecord] { trips.flatMap(\.blocks) }
    var moments: [MomentRecord] { trips.flatMap(\.moments) }
    var media: [MediaRecord] { moments.flatMap(\.media) }

    var counts: BackupCounts {
        BackupCounts(trips: trips.count, blocks: blocks.count, moments: moments.count, media: media.count)
    }
}

struct BackupCounts: Codable, Equatable, Sendable {
    var trips = 0, blocks = 0, moments = 0, media = 0
}

struct BackupManifest: Codable, Equatable, Sendable {
    static let currentVersion = 1

    struct File: Codable, Hashable, Sendable {
        var path: String
        var size: Int
        var sha256: String

        init(path: String, _ data: Data) {
            self.path = path
            size = data.count
            sha256 = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
    }

    var formatVersion = currentVersion
    var createdAt: Date
    var counts: BackupCounts
    /// manifest.json을 뺀 모든 파일.
    var files: [File]
    /// 백업할 때 이미 없어서 넣지 못한 미리보기.
    var missingPreviews: [String]
}

enum BackupFailure: LocalizedError, Equatable {
    case notABackup, damaged, newerVersion

    var errorDescription: String? {
        switch self {
        case .notABackup: "Memory Route 백업 파일이 아니거나 열 수 없어요."
        case .damaged: "백업 파일이 손상됐어요. 다른 백업 파일을 골라 주세요."
        case .newerVersion: "더 새로운 버전의 앱에서 만든 백업이에요. 앱을 업데이트한 뒤 다시 복원해 주세요."
        }
    }
}

/// Apple Archive 형식의 백업 파일. Mac에서도 풀 수 있다.
enum BackupFile {
    struct Contents: Sendable {
        var manifest: BackupManifest
        var data: BackupData
    }

    static let type = UTType.appleArchive
    private static let manifestPath = "manifest.json"
    private static let dataPath = "data.json"
    private static let previewFolder = "previews"
    /// 손상된 파일의 엉뚱한 크기를 믿고 메모리를 잡지 않게 한다.
    private static let maxFileSize = 200_000_000

    static func name(_ date: Date, in timeZone: TimeZone = .current) -> String {
        let time = LocalTime(date, in: timeZone).rawValue.replacing(":", with: "")
        return "MemoryRoute-\(LocalDay(date, in: timeZone).rawValue)-\(time).aar"
    }

    /// 백업 파일을 만들고 다시 읽어 검사한다. 실패하면 파일을 남기지 않는다.
    static func create(_ data: BackupData, at url: URL, files: MediaFiles = .shared, now: Date) throws -> Contents {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        let json = try encoder.encode(data)
        let names = Set(data.media.map(\.previewFileName)).sorted()
        let present = names.filter { FileManager.default.fileExists(atPath: files.url($0).path) }
        var entries = [BackupManifest.File(path: dataPath, json)]
        for name in present {
            try autoreleasepool {
                entries.append(.init(path: "\(previewFolder)/\(name)", try Data(contentsOf: files.url(name))))
            }
        }
        let manifest = BackupManifest(
            createdAt: now, counts: data.counts, files: entries,
            missingPreviews: names.filter { !present.contains($0) })
        try MediaFiles.checkSpace(for: entries.reduce(0) { $0 + $1.size })
        do {
            try write(to: url) { add in
                try add(manifestPath, try encoder.encode(manifest))
                try add(dataPath, json)
                for name in present {
                    try autoreleasepool { try add("\(previewFolder)/\(name)", try Data(contentsOf: files.url(name))) }
                }
            }
            let written = try read(url)
            guard written.manifest == manifest, written.data == data else { throw BackupFailure.damaged }
            return written
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    /// 형식 버전, 개수, SHA-256을 모두 검사한다. `folder`를 주면 미리보기를 그 안에 푼다.
    static func read(_ url: URL, extractingTo folder: URL? = nil) throws -> Contents {
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        var manifestJSON: Data?
        var dataJSON: Data?
        var found: [BackupManifest.File] = []
        try entries(of: url) { path, data in
            switch path {
            case manifestPath: manifestJSON = data
            case dataPath:
                dataJSON = data
                found.append(.init(path: path, data))
            default:
                let name = String(path.dropFirst(previewFolder.count + 1))
                // 정해진 이름만 받아 폴더 밖에 쓰는 일을 막는다.
                guard path == "\(previewFolder)/\(name)", isPreviewName(name) else { throw BackupFailure.damaged }
                found.append(.init(path: path, data))
                if let folder { try data.write(to: folder.appending(path: name)) }
            }
        }

        struct Version: Decodable { var formatVersion: Int }
        let decoder = JSONDecoder()
        guard let manifestJSON, let version = try? decoder.decode(Version.self, from: manifestJSON) else {
            throw BackupFailure.notABackup
        }
        guard version.formatVersion <= BackupManifest.currentVersion else { throw BackupFailure.newerVersion }
        guard let dataJSON,
              let manifest = try? decoder.decode(BackupManifest.self, from: manifestJSON),
              found.count == manifest.files.count, Set(found) == Set(manifest.files),
              let data = try? decoder.decode(BackupData.self, from: dataJSON),
              data.counts == manifest.counts, isConsistent(data, manifest) else { throw BackupFailure.damaged }
        return Contents(manifest: manifest, data: data)
    }

    private static func isPreviewName(_ name: String) -> Bool {
        name.hasSuffix(".jpg") && UUID(uuidString: String(name.dropLast(4))) != nil
    }

    private static func isConsistent(_ data: BackupData, _ manifest: BackupManifest) -> Bool {
        func unique(_ ids: [UUID]) -> Bool { Set(ids).count == ids.count }
        let names = Set(data.media.map(\.previewFileName))
        let stored = manifest.files.map(\.path).filter { $0 != dataPath }.map { String($0.dropFirst(previewFolder.count + 1)) }
        return unique(data.trips.map(\.id)) && unique(data.blocks.map(\.id))
            && unique(data.moments.map(\.id)) && unique(data.media.map(\.id))
            && names.allSatisfy(isPreviewName) && names == Set(stored + manifest.missingPreviews)
    }

    // MARK: Apple Archive

    private static var pathKey: ArchiveHeader.FieldKey { .init("PAT") }
    private static var typeKey: ArchiveHeader.FieldKey { .init("TYP") }
    private static var modeKey: ArchiveHeader.FieldKey { .init("MOD") }
    private static var dataKey: ArchiveHeader.FieldKey { .init("DAT") }

    static func write(to url: URL, _ body: ((String, Data) throws -> Void) throws -> Void) throws {
        guard let path = FilePath(url),
              let file = ArchiveByteStream.fileStream(
                path: path, mode: .writeOnly, options: [.create, .truncate], permissions: [.ownerReadWrite]),
              let compressed = ArchiveByteStream.compressionStream(using: .lzfse, writingTo: file),
              let archive = ArchiveStream.encodeStream(writingTo: compressed) else { throw CocoaError(.fileWriteUnknown) }
        func header(_ path: String, _ type: ArchiveHeader.EntryType, mode: UInt64) -> ArchiveHeader {
            let header = ArchiveHeader()
            header.append(.uint(key: typeKey, value: UInt64(type.rawValue)))
            header.append(.string(key: pathKey, value: path))
            header.append(.uint(key: modeKey, value: mode))
            return header
        }
        do {
            try archive.writeHeader(header(previewFolder, .directory, mode: 0o755))
            try body { path, data in
                let entry = header(path, .regularFile, mode: 0o644)
                entry.append(.blob(key: dataKey, size: UInt64(data.count)))
                try archive.writeHeader(entry)
                try data.withUnsafeBytes { try archive.writeBlob(key: dataKey, from: $0) }
            }
        } catch {
            archive.cancel()
            try? archive.close()
            try? compressed.close()
            try? file.close()
            throw error
        }
        // 닫을 때 남은 내용을 쓰므로 오류를 놓치지 않는다.
        try archive.close()
        try compressed.close()
        try file.close()
    }

    private static func entries(of url: URL, _ body: (String, Data) throws -> Void) throws {
        guard let path = FilePath(url),
              let file = ArchiveByteStream.fileStream(
                path: path, mode: .readOnly, options: [], permissions: []) else { throw BackupFailure.notABackup }
        defer { try? file.close() }
        guard let expanded = ArchiveByteStream.decompressionStream(readingFrom: file) else { throw BackupFailure.notABackup }
        defer { try? expanded.close() }
        guard let archive = ArchiveStream.decodeStream(readingFrom: expanded) else { throw BackupFailure.notABackup }
        defer { try? archive.close() }

        // 첫 항목도 읽지 못하면 다른 종류의 파일로 본다.
        var isFirst = true
        func next<T>(_ read: () throws -> T) throws -> T {
            do { return try read() } catch { throw isFirst ? BackupFailure.notABackup : .damaged }
        }
        while let header = try next({ try archive.readHeader() }) {
            isFirst = false
            guard case .uint(_, let type)? = header.field(forKey: typeKey),
                  case .string(_, let path)? = header.field(forKey: pathKey) else { throw BackupFailure.damaged }
            if type == UInt64(ArchiveHeader.EntryType.directory.rawValue) { continue }
            guard type == UInt64(ArchiveHeader.EntryType.regularFile.rawValue),
                  case .blob(_, let size, _)? = header.field(forKey: dataKey), size <= maxFileSize else {
                throw BackupFailure.damaged
            }
            try autoreleasepool {
                var data = Data(count: Int(size))
                if size > 0 { try next { try data.withUnsafeMutableBytes { try archive.readBlob(key: dataKey, into: $0) } } }
                try body(path, data)
            }
        }
    }
}

/// 마지막 백업과 백업 알림.
enum BackupReminder {
    static let key = "lastBackupAt"

    /// 바뀐 기록이 있고 마지막 백업(없으면 첫 기록)에서 7일이 지났는지.
    static func isDue(last: Date?, firstRecord: Date?, lastChange: Date?, now: Date = .now) -> Bool {
        guard let firstRecord, let lastChange, lastChange > last ?? .distantPast else { return false }
        return now.timeIntervalSince(last ?? firstRecord) >= 7 * 86_400
    }
}
