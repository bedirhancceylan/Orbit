import AppKit
import SwiftUI
import XCTest
@testable import Desk

final class CampusCopyAgeTests:XCTestCase {
    private let now=CampusClock.date(2026,12,28,14,0)
    private let day:TimeInterval=86400
    private func event(_ title:String,_ source:String,after hours:Double=3,kind:CampusCategory = .lesson) -> CampusEvent {
        CampusEvent(id:title,source:source,title:title,kind:kind,start:now+hours*3600,end:now+hours*3600+1800,timeZone:"Europe/Istanbul")
    }

    func testOnlyAFileOlderThanAWeekIsDoubted() {
        var agenda=CampusAgenda(saved:[event("A","file")],imported:["file":now-7*day])
        XCTAssertNil(agenda.doubtful(agenda.saved,at:now))
        XCTAssertNil(agenda.doubtful(agenda.saved,at:now-3600))
        XCTAssertEqual(agenda.doubtful(agenda.saved,at:now+1)?.read,now-7*day)
        // Entries by hand and from a connected calendar are never a copy.
        for source in ["manual","ek"] {
            XCTAssertNil(agenda.doubtful([event("B",source)],at:now+30*day))
        }
        // A clock that was set back says nothing about the file.
        agenda.imported["file"]=now+400*day
        XCTAssertNil(agenda.doubtful(agenda.saved,at:now))
    }

    func testEachEventAnswersForItsOwnFile() {
        let agenda=CampusAgenda(saved:[event("A","new",after:1),event("B","old",after:2),event("C","older",after:3)],
                                imported:["new":now-day,"old":now-16*day,"older":now-40*day])
        var read=[Date?]()
        for index in 0..<3 {
            guard case .upcoming(let data)=agenda.ink(at:now,live:[],permitted:false,index:index) else {return XCTFail("Missing event")}
            read.append(data.copy?.read)
        }
        XCTAssertEqual(read,[nil,now-16*day,now-40*day])
        // With nothing to show the oldest copy could hide what is new.
        XCTAssertEqual(agenda.doubtful([],at:now)?.source,"older")
        XCTAssertNil(CampusAgenda().doubtful([],at:now))
        // A failed new reading is told even when the copy is young.
        XCTAssertEqual(agenda.doubtful([agenda.saved[0]],at:now,failed:"new")?.read,now-day)
    }

    func testANewReadingEndsTheDoubtAndARemovedCopyLeavesNone() throws {
        var agenda=CampusAgenda(saved:[event("A","file")],imported:["file":now-20*day])
        try agenda.merge(CampusICS.Snapshot(source:"file",events:[event("A","file",after:5)]),at:now)
        XCTAssertNil(agenda.doubtful(agenda.saved,at:now))
        XCTAssertEqual(agenda.saved.map(\.start),[now+5*3600])
        agenda.imported["file"]=now-20*day
        agenda.removeImport("file")
        XCTAssertNil(agenda.doubtful([],at:now))
    }

    @MainActor func testALayoutOfVersion128KnowsItsAgeWithoutANewField() throws {
        let start=now.timeIntervalSinceReferenceDate+3600,read=now.timeIntervalSinceReferenceDate-12*day
        let old=#"{"saved":[{"id":"x","source":"f","series":"s","title":"Rapor","room":"","kind":"homework","start":\#(start),"end":\#(start+60),"allDay":false,"timeZone":"Europe/Istanbul"}],"enabled":["homework","lesson"],"imported":{"f":\#(read)}}"#
        let tile=Tile(PanelID.calendar.record())
        tile.options["campusAgenda"]=old
        let agenda=tile.campusAgenda
        XCTAssertFalse(tile.campus.badAgenda)
        XCTAssertEqual(agenda.doubtful(agenda.saved,at:now)?.read,now-12*day)
        XCTAssertEqual(tile.options["campusAgenda"],old)
        tile.campusAgenda=agenda
        let data=Data(try XCTUnwrap(tile.options["campusAgenda"]).utf8)
        let keys=try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any]).keys
        XCTAssertEqual(Set(keys),["saved","enabled","imported"])
    }

    @MainActor func testWordsNameTheDayInBothLanguages() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let copy=CampusCopy(source:"f",read:CampusClock.date(2026,12,12,14,30))
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        XCTAssertEqual(copy.text(at:now),"Eski veri · 12 Ara")
        XCTAssertEqual(copy.text(at:now+10*day),"Eski veri · 12 Ara")
        XCTAssertEqual(copy.text(at:now+400*day),"Eski veri · 12 Ara 2026")
        XCTAssertEqual(copy.text(at:now,failed:true),"Yenilenemedi · 12 Ara")
        XCTAssertTrue(copy.detail.hasPrefix("Takvim dosyası, son okuma 12 Aralık 2026"))
        OrbitLanguage.snapshot=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertTrue(copy.text(at:now).hasPrefix("Old data · "))
        XCTAssertTrue(copy.text(at:now,failed:true).hasPrefix("Refresh failed · "))
        XCTAssertTrue(copy.detail.hasPrefix("Calendar file, last read "))
    }

    @MainActor func testWordsFitTheirPlaces() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        func width(_ text:String,_ size:CGFloat) -> CGFloat {
            (text as NSString).size(withAttributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:size,weight:.semibold)]).width
        }
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish)
            for month in 1...12 {
                let read=CampusClock.date(2026,month,28,12,0),copy=CampusCopy(source:"f",read:read)
                // The pill keeps 36 points for its ends and the arrow, the line 13.
                XCTAssertLessThanOrEqual(width(copy.text(at:read+8*day),12),CampusCopyButton.width-36)
                XCTAssertLessThanOrEqual(width(copy.text(at:read+8*day),12),150-13)
                for age in [8*day,400*day] {
                    let failed=copy.text(at:read+age,failed:true)
                    XCTAssertLessThanOrEqual(width(failed,12)*0.75,CampusCopyButton.width-36,failed)
                    XCTAssertLessThanOrEqual(width(failed,12)*0.75,150-13,failed)
                }
            }
        }
    }

    /// The same card with a young and with an old copy differs only where the words are.
    @MainActor func testNothingOnTheCardMoves() throws {
        let begin=Calendar.current.startOfDay(for:.now)+4*day
        @MainActor func picture(_ kind:CampusCategory?,allDay:Bool,denied:Bool,visible:Bool,age:Double) throws -> NSBitmapImageRep {
            let tile=Tile(PanelID.calendar.record())
            var agenda=CampusAgenda(imported:["f":Date.now-age*day])
            if let kind {
                agenda.saved=[CampusEvent(id:"a",source:"f",title:"Fizik",kind:kind,start:begin,end:begin+day,allDay:allDay)]
            }
            if denied {agenda.calendarID="demo"}
            tile.campusAgenda=agenda
            return try CardSheetTests.image(InkUpcoming(tile:tile,session:tile.campus,visible:visible),WidgetSize.wide.size)
        }
        let cases:[(CampusCategory?,Bool,Bool,Bool,CGRect)]=[
            (.lesson,false,false,false,CGRect(x:73,y:102,width:174,height:30)),
            (.lesson,true,false,false,CGRect(x:73,y:102,width:174,height:30)),
            (.homework,true,false,true,CGRect(x:22,y:89,width:174,height:30)),
            (.homework,true,true,true,CGRect(x:124,y:130,width:174,height:30)),
            (nil,false,false,false,CGRect(x:73,y:133,width:174,height:30))
        ]
        for (kind,allDay,denied,visible,area) in cases {
            let young=try picture(kind,allDay:allDay,denied:denied,visible:visible,age:1)
            let old=try picture(kind,allDay:allDay,denied:denied,visible:visible,age:20)
            var inside=0,outside=0
            for y in 0..<168 {
                for x in 0..<320 where young.colorAt(x:x,y:y) != old.colorAt(x:x,y:y) {
                    if area.contains(CGPoint(x:x,y:y)) {inside+=1} else {outside+=1}
                }
            }
            XCTAssertGreaterThan(inside,200,"\(String(describing:kind)) \(area)")
            XCTAssertEqual(outside,0,"\(String(describing:kind)) \(area)")
        }
    }

    @MainActor private func settle(_ session:CampusSession) async throws {
        for _ in 0..<500 where session.importBusy {try await Task.sleep(for:.milliseconds(10))}
        XCTAssertFalse(session.importBusy)
    }

    @MainActor func testAFileThatMovedKeepsTheCopyAndCanBeChosenAtItsNewPlace() async throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        let s=GapWindowTests.Scenario(),tile=s.tile,session=tile.campus
        let first=folder.appendingPathComponent("a.ics"),second=folder.appendingPathComponent("b.ics"),broken=folder.appendingPathComponent("c.ics")
        func calendar(_ hour:Int) -> Data {
            Data("BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:1\nDTSTART:20261228T\(hour)0000Z\nDURATION:PT1H\nSUMMARY:Physics\nEND:VEVENT\nEND:VCALENDAR".utf8)
        }
        // A file that never arrived leaves the plans unknown.
        session.read(first,for:tile)
        try await settle(session)
        XCTAssertTrue(session.importFailed)
        XCTAssertNil(session.failedCopy)
        XCTAssertEqual(s.plan.source,.unavailable)
        try calendar(12).write(to:first)
        session.read(first,for:tile)
        try await settle(session)
        let key=try XCTUnwrap(tile.campusAgenda.imported.keys.first)
        tile.campusAgenda.imported[key]=s.now-20*day
        let before=tile.campusAgenda
        XCTAssertEqual(s.plan.source,.agenda)
        // It moved, or it is not a calendar any more. Events and date stay, and so do the plans.
        try FileManager.default.moveItem(at:first,to:second)
        try Data("no calendar".utf8).write(to:broken)
        for url in [first,broken] {
            session.read(url,for:tile,replacing:key)
            try await settle(session)
            XCTAssertEqual(session.failedCopy,key)
            XCTAssertFalse(session.importFailed)
            XCTAssertFalse((session.note ?? "").isEmpty)
            XCTAssertEqual(tile.campusAgenda,before)
            XCTAssertEqual(s.plan.source,.agenda)
            XCTAssertEqual(s.desk.gapCopy(for:tile,at:s.now)?.copy.source,key)
        }
        // The new place updates the same copy instead of adding a second one.
        try calendar(13).write(to:second)
        session.read(second,for:tile,replacing:key)
        try await settle(session)
        XCTAssertNil(session.failedCopy)
        XCTAssertEqual(Array(tile.campusAgenda.imported.keys),[key])
        XCTAssertEqual(tile.campusAgenda.saved.count,1)
        XCTAssertEqual(tile.campusAgenda.saved.first?.start,before.saved.first.map{$0.start+3600})
        XCTAssertNil(tile.campusAgenda.doubtful([],at:.now))
    }

    @MainActor func testNovaDoubtsOnlyTheCopiesItUses() {
        let s=GapWindowTests.Scenario()
        XCTAssertNil(s.desk.gapCopy(for:s.tile,at:s.now))
        let card=Tile(PanelID.calendar.record())
        card.options["orbitMode"]="upcoming"
        s.register(card)
        card.campusAgenda=CampusAgenda(saved:[event("A","f",after:1)],imported:["f":s.now-9*day])
        XCTAssertTrue(s.desk.gapCopy(for:s.tile,at:s.now)?.card === card)
        // Its free time stays usable. Only the doubt is told.
        XCTAssertTrue(s.plan.canStart(25))
        s.tile.campusAgenda=CampusAgenda(imported:["g":s.now-30*day])
        XCTAssertTrue(s.desk.gapCopy(for:s.tile,at:s.now)?.card === s.tile)
        s.tile.options["gapManualOnly"]="1"
        XCTAssertNil(s.desk.gapCopy(for:s.tile,at:s.now))
        s.tile.options["gapManualOnly"]=nil
        s.tile.campusAgenda=CampusAgenda()
        s.tile.options["gapLocalOnly"]="1"
        XCTAssertNil(s.desk.gapCopy(for:s.tile,at:s.now))
        s.tile.options["gapLocalOnly"]=nil
        card.campusAgenda.imported["f"]=s.now
        XCTAssertNil(s.desk.gapCopy(for:s.tile,at:s.now))
    }
}
