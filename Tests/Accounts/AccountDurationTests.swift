import XCTest
@testable import Desk

@MainActor final class AccountDurationTests:XCTestCase {
    func testOnlyRenderedUnitsChangeWithTheAppLanguage() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let sample="0000-1111-2222"
        for round in 0..<10 {
            let english=round.isMultiple(of:2)
            OrbitLanguage.english=english
            XCTAssertEqual(FriendState.duration(59),english ? "59 s":"59 sn")
            XCTAssertEqual(FriendState.duration(60),english ? "1 min":"1 dk")
            XCTAssertEqual(FriendState.duration(3600),english ? "1 h":"1 saat")
            XCTAssertEqual(FriendState.duration(3660),english ? "1 h 1 min":"1 sa 1 dk")
            XCTAssertEqual(FriendState.duration(Int.max),english ? "25 h":"25 saat")
            XCTAssertEqual(CommunityProfile.display("000011112222"),sample)
        }
    }
}
