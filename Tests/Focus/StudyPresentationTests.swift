import XCTest
import Engine
@testable import Desk

final class StudyPresentationTests:XCTestCase {
    private let start=Date(timeIntervalSince1970:1_798_542_000)
    private var calendar:Calendar {FocusArchive(timeZone:"Europe/Istanbul").calendar}

    func testFractionHintIsNeverAnEditableDuration() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        for english in [false,true] {
            OrbitLanguage.english=english
            XCTAssertEqual(StudyTime.text(0),english ? "0 sec":"0 sn")
            XCTAssertEqual(StudyTime.text(0.4),english ? "<1 sec":"<1 sn")
            XCTAssertEqual(StudyTime.text(0.99,exact:true),english ? "<1 sec":"<1 sn")
            XCTAssertEqual(StudyTime.spoken(0.4),english ? "Less than one second":"Bir saniyeden az")
            XCTAssertEqual(StudyTime.input(0.4),"")
            XCTAssertNil(DurationText.parse(StudyTime.input(0.4)))
            XCTAssertEqual(StudyTime.text(1),english ? "1 sec":"1 sn")
            XCTAssertEqual(StudyTime.text(61.25),english ? "1 min":"1 dk")
            XCTAssertEqual(StudyTime.text(61.25,exact:true),"0:01:01")
        }
    }

    func testDayMergesBeforeFormattingBothColumns() {
        let a=StudySpan(start:start,end:start+0.6)
        let b=StudySpan(start:start+3,end:start+3.7)
        let c=StudySpan(start:start,end:start+0.7)
        let day=InkDay(at:start+5,calendar:calendar,study:[a,b],all:[])
        XCTAssertEqual(day.studySeconds,1.3,accuracy:0.000001)
        XCTAssertEqual(day.counterSeconds,day.studySeconds)
        XCTAssertEqual(StudyTime.text(day.studySeconds),orbitText("1 sn","1 sec"))
        let overlap=InkDay(at:start+5,calendar:calendar,study:[a,c],all:[a])
        XCTAssertEqual(overlap.studySeconds,0.7,accuracy:0.000001)
        XCTAssertEqual(overlap.counterSeconds,overlap.studySeconds)
        XCTAssertEqual(StudyTime.text(overlap.counterSeconds),orbitText("<1 sn","<1 sec"))
        let mixed=InkDay(at:start+5,calendar:calendar,study:[a],all:[b])
        XCTAssertEqual(mixed.studySeconds,0.6,accuracy:0.000001)
        XCTAssertEqual(mixed.counterSeconds,1.3,accuracy:0.000001)
    }

    func testMidnightClipsExactlyAndNameOnlyCommitKeepsFraction() throws {
        let midnight=calendar.startOfDay(for:start)
        let store=FocusStore()
        store.archive.timeZone="Europe/Istanbul"
        store.now={midnight+120}
        for amount in [0.8,61.25] {
            let from=amount<1 ? midnight-0.4:midnight+1
            let row=FocusEntry(id:UUID(),widget:UUID(),label:"B",started:from,
                               spans:[.init(start:from,end:from+amount)],completed:true)
            store.archive.sessions=[row.id:row]
            XCTAssertFalse(store.correct(row.id,label:"A",seconds:0))
            XCTAssertTrue(store.rename(row.id,to:"A"))
            XCTAssertEqual(store.archive.sessions[row.id]?.spans,row.spans)
            XCTAssertEqual(store.summary().week["A"] ?? -1,amount,accuracy:0.000001)
            XCTAssertEqual(store.archive.completedCount,1)
            if amount<1 {
                for date in [midnight-1,midnight] {
                    let seconds=try XCTUnwrap(store.day(date)["A"])
                    XCTAssertEqual(seconds,0.4,accuracy:0.000001)
                    XCTAssertEqual(StudyTime.text(seconds),orbitText("<1 sn","<1 sec"))
                }
                let day=InkDay(at:store.now(),calendar:calendar,study:row.spans,all:row.spans)
                XCTAssertEqual(day.counterSeconds,0.4,accuracy:0.000001)
            }
        }
    }
}
