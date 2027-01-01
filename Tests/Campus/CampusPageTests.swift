import XCTest
@testable import Desk

/// The page of the upcoming card belongs to an entry, not to a number.
final class CampusPageTests:XCTestCase {
    private let now=CampusClock.date(2026,12,28,14,0)
    private func event(_ title:String,_ minutes:Double,lasts:Double=60,kind:CampusCategory = .lesson,source:String="manual")->CampusEvent {
        CampusEvent(id:title,source:source,title:title,kind:kind,start:now+minutes*60,end:now+(minutes+lasts)*60,timeZone:"Europe/Istanbul")
    }
    /// What the card shows after a number of minutes.
    private func shown(_ agenda:CampusAgenda,_ page:CampusPage?,after minutes:Double,live:[CampusEvent]=[])->String {
        let time=now+minutes*60,items=agenda.visibleEvents(at:time,live:live)
        guard case .upcoming(let data)=agenda.ink(at:time,live:live,permitted:!live.isEmpty,index:page?.index(in:items,at:time) ?? 0) else {return "-"}
        return data.title+" \(data.page)/\(data.count)"
    }

    func testTheChosenEntryStaysWhenTheOnesBeforeItEnd() {
        let physics=event("Fizik",-30),math=event("Matematik",60),exam=event("Sınav",180)
        let agenda=CampusAgenda(saved:[exam,physics,math]),page=CampusPage(math,at:now)
        XCTAssertEqual(shown(agenda,page,after:0),"Matematik 2/3")
        XCTAssertEqual(shown(agenda,page,after:31),"Matematik 1/2","Physics is over. Number two would be the exam")
        // It is over itself. The next one in time follows, and so on.
        XCTAssertEqual(shown(agenda,page,after:121),"Sınav 1/1")
        XCTAssertEqual(shown(agenda,page,after:300),"-")
        // Nobody has turned the page. The card goes with the time.
        XCTAssertEqual([0,31,121].map{shown(agenda,nil,after:$0)},["Fizik 1/3","Matematik 1/2","Sınav 1/1"])
    }
    func testANewEntryBeforeItDoesNotPushItAway() {
        var agenda=CampusAgenda(saved:[event("Matematik",60),event("Sınav",180)])
        let page=CampusPage(agenda.saved[1],at:now)
        agenda.saved.append(event("Toplantı",90,kind:.meeting))
        XCTAssertEqual(shown(agenda,page,after:0),"Sınav 3/3")
    }
    func testTheNextInTimeIsNotAnOldDeadlineOrAnEarlierEntry() {
        // The workshop began first and lasts all day, the report was due yesterday.
        let workshop=event("Atölye",-60,lasts:600),talk=event("Görüşme",10,lasts:20),report=event("Rapor",-1440,lasts:0,kind:.homework),exam=event("Sınav",120)
        let agenda=CampusAgenda(saved:[workshop,talk,report,exam])
        XCTAssertEqual(shown(agenda,CampusPage(talk,at:now),after:31),"Sınav 2/3")
        XCTAssertEqual(shown(CampusAgenda(saved:[workshop,talk,report]),CampusPage(talk,at:now),after:31),"Atölye 1/2","Nothing later is left")
    }
    func testADeadlineThatPassesStaysInSightForAQuarterOfAnHour() {
        let report=event("Rapor",10,lasts:0,kind:.homework),agenda=CampusAgenda(saved:[event("Fizik",-30),report,event("Sınav",120)])
        let page=CampusPage(report,at:now)
        XCTAssertEqual([0,11,24.9].map{shown(agenda,page,after:$0)},["Rapor 2/3","Rapor 3/3","Rapor 3/3"])
        // Then the card goes with the time again. The report keeps its place in the list.
        XCTAssertEqual([25,31,181].map{shown(agenda,page,after:$0)},["Fizik 1/3","Sınav 1/2","Rapor 1/1"])
    }
    func testADeadlineWithoutATimePassesAtTheEndOfItsDay() {
        var essay=event("Ödev",-840,lasts:1440,kind:.homework)
        essay.allDay=true
        let agenda=CampusAgenda(saved:[event("Gezi",-900,lasts:3000),essay,event("Sınav",900)]),page=CampusPage(essay,at:now)
        XCTAssertEqual([0,599,614].map{shown(agenda,page,after:$0)},["Ödev 2/3","Ödev 2/3","Ödev 3/3"])
        XCTAssertEqual(shown(agenda,page,after:615),"Gezi 1/3")
    }
    func testSomebodyCanStillTurnToAnOldDeadline() {
        let report=event("Rapor",-1440,lasts:0,kind:.homework),agenda=CampusAgenda(saved:[event("Fizik",60),report])
        let page=CampusPage(report,at:now)
        XCTAssertEqual([0,14].map{shown(agenda,page,after:$0)},["Rapor 2/2","Rapor 2/2"])
        XCTAssertEqual(shown(agenda,page,after:15),"Fizik 1/2")
    }
    func testOnlyHomeworkHasADeadline() {
        // A lesson that lasts three hours stays until it ends.
        let lab=event("Lab",10,lasts:180),agenda=CampusAgenda(saved:[event("Gezi",-60,lasts:600),lab])
        XCTAssertEqual(shown(agenda,CampusPage(lab,at:now),after:189),"Lab 2/2")
    }
    func testAnEntryOfACalendarThatIsReadAgainComesBack() {
        let agenda=CampusAgenda(saved:[event("Elle",60),event("Sınav",300)],calendarID:"okul"),club=event("Kulüp",120,source:"ek")
        let page=CampusPage(club,at:now)
        XCTAssertEqual(shown(agenda,page,after:0,live:[club]),"Kulüp 2/3")
        XCTAssertEqual(shown(agenda,page,after:0),"Sınav 2/2")
        XCTAssertEqual(shown(agenda,page,after:0,live:[club]),"Kulüp 2/3")
    }
    @MainActor func testTheCardSaysWhereAnEntryComesFrom() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let agenda=CampusAgenda(saved:[event("A",10),event("B",20,source:"digest")],imported:["digest":now])
        func origin(_ event:CampusEvent,_ calendar:String?=nil)->String {agenda.origin(of:event,calendar:calendar)}
        OrbitLanguage.english=false
        XCTAssertEqual(origin(agenda.saved[0]),"Kaynak: Elle eklendi")
        XCTAssertEqual(origin(agenda.saved[1]),"Kaynak: Takvim dosyası · Son okuma 28 Ara")
        XCTAssertEqual(origin(event("C",30,source:"ek"),"Okul"),"Kaynak: Takvim · Okul")
        XCTAssertEqual(origin(event("C",30,source:"ek")),"Kaynak: Takvim")
        guard case .upcoming(let data)=agenda.ink(at:now,live:[],permitted:false,index:1) else {return XCTFail("Missing entry")}
        XCTAssertEqual(data.help,"B\nKaynak: Takvim dosyası · Son okuma 28 Ara")
        OrbitLanguage.english=true
        XCTAssertEqual(origin(agenda.saved[0]),"Source: Added by hand")
        XCTAssertTrue(origin(agenda.saved[1]).hasPrefix("Source: Calendar file · Last read "))
    }
}
