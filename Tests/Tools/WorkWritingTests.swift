import XCTest
@testable import Desk

final class WorkWritingTests:XCTestCase {
    @MainActor func testPreserveNotesBetweenTabs() {
        let tile=Tile(Record(kind:.note),preview:true)
        tile.workItems=["İlk\nÇiçek\n","Şubat"]
        var next=tile.workItems
        next[1]="Şubat\nÖğle"
        tile.workItems=next
        XCTAssertEqual(tile.workItems,["İlk\nÇiçek\n","Şubat\nÖğle"])
    }
    func testManualQuoteDoesNotMoveAcrossMidnightOrTranslatePersonalText() {
        let input="Bir cümle.\n\n Another sentence."
        XCTAssertEqual(WorkQuotePage.values(input,english:false),WorkQuotePage.values(input,english:true))
        XCTAssertNotEqual(WorkQuotePage.values("",english:false),WorkQuotePage.values("",english:true))
        let midnight=Date(timeIntervalSince1970:1_800_000_000)
        for day in 0..<7 {
            let now=midnight+Double(day)*86400
            XCTAssertEqual(WorkQuotePage.index(period:"Elle",offset:1,count:2,now:now),1)
            XCTAssertEqual(WorkQuotePage.index(period:"Elle",offset:Int.max,count:2,now:now),1)
        }
    }
}
