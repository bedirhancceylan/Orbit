import XCTest
@testable import Desk

final class InkWorkActionTests:XCTestCase {
    @MainActor func testTaskRowDescribesTheActionItRuns() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for english in [false,true] {
            OrbitLanguage.english=english
            for local in [false,true] {
                for available in [false,true] {
                    for active in [false,true] {
                        let task=InkTask(title:"A",course:"B",available:available,progress:active ? 0.4:nil,local:local)
                        let control=task.rowControl(at:2)
                        if local && available {
                            guard case .startTask(2,nil)=control.action else {return XCTFail("Expected the same task row")}
                            XCTAssertEqual(control.symbol,active ? "arrow.up.right":"play.fill")
                            XCTAssertEqual(control.title,active ? (english ? "Return to session":"Tura dön"):
                                (english ? "Focus on this":"Bu işle çalış"))
                        } else {
                            guard case .configure=control.action else {return XCTFail("Expected settings")}
                            XCTAssertEqual(control.symbol,"pencil")
                            XCTAssertEqual(control.title,english ? "Edit":"Düzenle")
                        }
                    }
                }
            }
            let done=InkTask(title:"A",course:"B",done:true).rowControl(at:0)
            guard case .configure=done.action else {return XCTFail("Completed tasks stay editable")}
            XCTAssertEqual(done.symbol,"checkmark")
            XCTAssertEqual(done.title,english ? "Edit":"Düzenle")
        }
    }

    @MainActor func testEventHintMatchesDetailsOrTheNextPage() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for english in [false,true] {
            OrbitLanguage.english=english
            let examples:[(Int,Int,Int?)]=[(0,0,nil),(1,1,nil),(1,2,1),(2,2,0),(2,3,2),(3,3,0)]
            for (page,count,next) in examples {
                let event=InkEvent(title:"A",stamp:"",detail:"",position:nil,page:page,count:count)
                XCTAssertEqual(event.nextIndex,next)
                XCTAssertEqual(event.navigationHint,next == nil ? (english ? "Open details":"Ayrıntıları aç"):
                    (english ? "Next event":"Sonraki kayıt"))
            }
        }
    }
}
