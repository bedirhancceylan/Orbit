import XCTest
@testable import Desk

final class CampusPresentationTests:XCTestCase {
    @MainActor func testExamplesSwitchLanguageInProcessWithoutReplacingTaskIDs() async {
        let prior=OrbitLanguage.english
        defer { OrbitLanguage.english=prior }
        let ids=StudyBoard.example.rows.map(\.id)
        let dates=CampusAgenda.preview.saved.map(\.start)
        for english in [false,true,false] {
            OrbitLanguage.english=english
            let rows=StudyBoard.example.rows
            XCTAssertEqual(rows.map(\.id),ids)
            XCTAssertEqual(rows.first?.title,english ? "Solve the index exercises":"İndeks sorularını çöz")
            XCTAssertEqual(rows.last?.title,english ? "Draft the project summary":"Proje özetini hazırla")
            let events=CampusAgenda.preview.saved
            XCTAssertEqual(events.map(\.start),dates)
            XCTAssertEqual(events.first?.title,english ? "CS306 · Databases":"CS306 · Veritabanları")
            XCTAssertEqual(events.last?.title,english ? "CS306 · Project":"CS306 · Proje")
            XCTAssertEqual(CampusClock.locale,OrbitFormat.current.locale)
        }
    }

    @MainActor func testOnlyBuiltInCampusStopsAreLocalized() async throws {
        let prior=OrbitLanguage.english
        defer { OrbitLanguage.english=prior }
        let official=try XCTUnwrap(CampusRoute.officialRoutes.first(where:\.outbound))
        var manual=official
        manual.official=false
        OrbitLanguage.english=true
        XCTAssertEqual(official.departureStop,"Campus")
        XCTAssertEqual(manual.departureStop,"Kampüs")
        OrbitLanguage.english=false
        XCTAssertEqual(official.departureStop,"Kampüs")
        XCTAssertEqual(manual.departureStop,"Kampüs")
    }

    @MainActor func testPreviewAndDamagedTasksCannotOverwriteLocalStorage() async {
        let tile=Tile(PanelID.three.record())
        let raw=#"{"rows": [}"#
        tile.options["studyTasks"]=raw
        XCTAssertNil(tile.readableStudyBoard)
        tile.studySession.edit { $0.add("Sample",course:"",now:.now) }
        XCTAssertEqual(tile.options["studyTasks"],raw)
        XCTAssertFalse(tile.studySession.message.isEmpty)
        let draft=Tile(PanelID.three.record(),preview:true)
        draft.studySession.edit { $0.add("Sample",course:"",now:.now) }
        XCTAssertNil(draft.options["studyTasks"])
        XCTAssertTrue(draft.studyBoard.rows.isEmpty)
    }

    @MainActor func testStaleActionCannotMarkAnotherKindOfTask() async throws {
        let tile=Tile(PanelID.three.record())
        tile.studyBoard.add("Sample",course:"",now:.now)
        var stale=try XCTUnwrap(tile.studyBoard.rows.first)
        stale.remoteID="sample-remote"
        tile.studySession.mark(stale,done:true)
        XCTAssertNil(tile.studyBoard.rows.first?.finished)
        XCTAssertFalse(tile.studySession.message.isEmpty)
    }
}
