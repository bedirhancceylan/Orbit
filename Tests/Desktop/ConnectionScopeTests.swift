import XCTest
@testable import Desk

final class ConnectionScopeTests:XCTestCase {
    @MainActor func testChangingProfileOrPlaceInvalidatesPendingDisconnection() throws {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:file))
        let empty=ForecastScope(desk:desk)
        desk.board.current.forecastDefault="41.01,28.98"
        desk.board.current.forecastName="İstanbul"
        let chosen=ForecastScope(desk:desk)
        XCTAssertNotNil(chosen.saved)
        XCTAssertNotEqual(empty,chosen)
        XCTAssertEqual(chosen,ForecastScope(desk:desk))
        let other=try XCTUnwrap(desk.board.profiles.first{$0.id != chosen.profile})
        desk.board.active=other.id
        XCTAssertNotEqual(chosen,ForecastScope(desk:desk))
        XCTAssertNotEqual(empty,ForecastScope(desk:desk))
        XCTAssertTrue(desk.items.isEmpty)
    }
}
