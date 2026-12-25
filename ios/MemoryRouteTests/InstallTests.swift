import Foundation
import Testing
@testable import MemoryRoute

struct InstallTests {
    private let expiry = Date(timeIntervalSince1970: 1_798_700_000)

    /// 서명 데이터가 plist 앞뒤를 감싼 실제 프로파일과 같은 모양.
    private func profile(_ plist: [String: Any]) throws -> Data {
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        return Data([0x30, 0x82, 0xFF, 0x00]) + xml + Data([0xA0, 0x82, 0x00, 0xFE])
    }

    @Test func readsTheExpirationDateFromTheProfile() throws {
        let data = try profile([
            "Name": "iOS Team Provisioning Profile", "TimeToLive": 7,
            "CreationDate": expiry.addingTimeInterval(-7 * 86_400), "ExpirationDate": expiry,
        ])
        #expect(InstallExpiry(profile: data)?.date == expiry)
        // 잘라 낸 Data는 첫 번호가 0이 아니다.
        #expect(InstallExpiry(profile: (Data([1, 2, 3]) + data).dropFirst(3))?.date == expiry)
    }

    @Test func neverGuessesTheDate() throws {
        #expect(InstallExpiry(profile: Data()) == nil)
        #expect(InstallExpiry(profile: Data("<?xml <plist>".utf8)) == nil)
        #expect(InstallExpiry(profile: Data("</plist><?xml".utf8)) == nil)
        #expect(InstallExpiry(profile: try profile(["CreationDate": expiry])) == nil)
        #expect(InstallExpiry(profile: try profile(["ExpirationDate": "2026-12-31"])) == nil)
        // 시뮬레이터에는 프로파일이 없다.
        #expect(InstallExpiry.current == nil)
    }

    @Test func remindsOneDayBefore() {
        let install = InstallExpiry(date: expiry)
        #expect(!install.isDue(now: expiry.addingTimeInterval(-86_401)))
        #expect(install.isDue(now: expiry.addingTimeInterval(-86_400)))
        #expect(install.isDue(now: expiry.addingTimeInterval(60)))
    }
}
