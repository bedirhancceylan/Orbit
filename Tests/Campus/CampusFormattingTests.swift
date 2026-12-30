import XCTest
@testable import Desk

final class CampusFormattingTests:XCTestCase {
    @MainActor func testRegionalOrderClockAndLanguageStaySeparateAcrossTenSwitches() async {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let tile=Tile(PanelID.timer.record())
        tile.label="Kampüs"
        let instant=CampusClock.date(2026,12,28,18,5)
        tile.timer.toggle(at:instant)
        let before=tile.record
        let plans:[(OrbitLanguageChoice,[String],String,Bool,String)]=[
            (.system,["tr-TR"],"en_US",false,"ÖS 6:05"),
            (.system,["en-US"],"tr_TR",true,"18:05"),
            (.system,["de-DE"],"de_DE",true,"18:05"),
            (.system,["de-DE","tr-TR"],"de_DE",false,"18:05"),
            (.turkish,["en-GB"],"en_US",false,"18:05"),
            (.english,["tr-TR"],"tr_TR",true,"6:05 PM")
        ]
        for index in 0..<10 {
            let (choice,languages,region,english,time)=plans[index%plans.count]
            let format=OrbitFormat(choice:choice,languages:languages,region:Locale(identifier:region))
            OrbitLanguage.snapshot=format
            XCTAssertEqual(OrbitLanguage.english,english)
            XCTAssertEqual(CampusClock.clock(instant),"18:05")
            XCTAssertEqual(CampusClock.format(instant,"HH:mm"),time)
            XCTAssertEqual(CampusClock.format(instant,"d MMM HH:mm"),
                           format.date(instant,zone:CampusClock.istanbul.timeZone,template:"d MMM")+" "+time)
            XCTAssertEqual(tile.record,before)
            XCTAssertEqual(tile.timerSubtitle,"Kampüs")
            XCTAssertEqual(CampusPlan.example.window(at:instant).leave,instant+12*60)
        }
    }

    @MainActor func testStoredErrorsAreLocalizedWithoutRetryingOrTouchingTheBadRecord() async {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let tile=Tile(PanelID.three.record())
        tile.options["studyTasks"]="{"
        OrbitLanguage.english=false
        tile.studySession.edit { $0.rows=[] }
        XCTAssertEqual(tile.studySession.message,"Değişiklik kaydedilemedi.")
        OrbitLanguage.english=true
        XCTAssertEqual(tile.studySession.message,"Could not save the change.")
        XCTAssertEqual(tile.options["studyTasks"],"{")
    }
}
