import XCTest
@testable import Desk

final class GapTasksTests:XCTestCase {
    private let now=CampusClock.date(2026,12,28,14)

    private func board(_ rows:[(String,String,Int?)]) -> StudyBoard {
        var board=StudyBoard()
        for (title,course,minutes) in rows {board.add(title,course:course,now:now,minutes:minutes)}
        return board
    }
    private func offers(_ boards:StudyBoard...,free:Int) -> [GapTask] {GapTask.offers(boards,capacity:free,at:now)}

    func testAShortTaskFitsWholeAndALongerOneOffersItsFirstPart() throws {
        let list=offers(board([("Rapor","CS310",40),("Okuma","",15),("Notlar","",nil)]),free:28)
        XCTAssertEqual(list.map(\.title),["Okuma","Rapor"],"What can be finished leads")
        XCTAssertEqual(list.map(\.minutes),[15,28])
        XCTAssertEqual(list.map(\.estimate),[15,40])
        XCTAssertEqual(list.map(\.whole),[true,false])
        XCTAssertEqual(list.map(\.topic),["Okuma","CS310"],"The record gets the name that Today’s Three would give")
        for (english,times,spoken) in [(false,["15 dk","28 / 40 dk"],"Rapor, 40 dakikanın 28 dakikası sığıyor, Konu: CS310"),
                                       (true,["15 min","28 / 40 min"],"Rapor, 28 of 40 minutes fit, Topic: CS310")] {
            let previous=OrbitLanguage.snapshot
            defer {OrbitLanguage.snapshot=previous}
            OrbitLanguage.english=english
            XCTAssertEqual(list.map(\.time),times)
            XCTAssertEqual(list[1].spoken,spoken)
        }
    }

    func testTheEdgesOfTheFreeTime() {
        let tasks=board([("Kısa","",5),("Uzun","",120)])
        XCTAssertEqual(offers(tasks,free:5).map(\.minutes),[5,5])
        XCTAssertEqual(offers(tasks,free:5).map(\.whole),[true,false])
        for free in [4,0,-1] {XCTAssertEqual(offers(tasks,free:free),[])}
        XCTAssertEqual(offers(tasks,free:120).map(\.minutes),[5,120])
        XCTAssertEqual(offers(board([("Kısa","",5),("Uzun","",200)]),free:240).map(\.minutes),[5,150],"Nova never measures more than 150 minutes at once")
        XCTAssertEqual(offers(board([("Rapor","",28)]),free:28).map(\.whole),[true])
        XCTAssertEqual(offers(StudyBoard(),free:28),[])
    }

    func testOnlyOpenLocalTasksWithAnEstimateAreOffered() throws {
        var tasks=board([("Biten","",10),("Yarın","",10),("Açık","",10)])
        let ids=tasks.rows.map(\.id)
        try tasks.setDone(ids[0],done:true,now:now) {_,_ in}
        tasks.snooze(ids[1],now:now)
        tasks.add("",course:"",now:now,remoteID:"synthetic",minutes:10)
        XCTAssertEqual(offers(tasks,free:28).map(\.id),[ids[2]])
        // Damaged values and reused identifiers are no estimate and no task.
        for minutes in [-5,0,4,1441,Int.max] {
            var odd=tasks
            odd.rows[2].minutes=minutes
            XCTAssertEqual(offers(odd,free:28),[],"\(minutes)")
        }
        var twice=tasks
        twice.rows.append(tasks.rows[2])
        XCTAssertEqual(offers(twice,free:28),[])
        XCTAssertEqual(offers(tasks,tasks,free:28).count,1,"A copied card offers a task once")
    }

    func testTodayLeadsAndManyLongNamesStayBounded() {
        let long=String(repeating:"Diferansiyel denklemler ",count:12)
        var tasks=board((0..<20).map{(long+String($0),"",$0<3 ? 60:10)})
        let list=offers(tasks,free:28)
        XCTAssertEqual(list.count,GapTask.limit)
        XCTAssertEqual(list.prefix(3).map(\.id),tasks.today(now).map(\.id),"Today’s three come before shorter tasks of another day")
        XCTAssertTrue(list.allSatisfy{$0.title.count<=72 && $0.topic.count<=44 && StudyTopic.named($0.topic) != nil})
        tasks.rows.reverse()
        XCTAssertEqual(offers(tasks,free:28).prefix(3).map(\.id),tasks.today(now).map(\.id))
    }

    func testAnEstimateIsWrittenAndTakenAwayByThePersonOnly() {
        var tasks=board([("Okuma","",nil)])
        let id=tasks.rows[0].id
        XCTAssertNil(tasks.rows[0].estimate)
        tasks.setEstimate(id,25)
        XCTAssertEqual(tasks.rows[0].estimate,25)
        tasks.setEstimate(id,3)
        tasks.setEstimate(UUID(),50)
        XCTAssertEqual(tasks.rows[0].estimate,25)
        tasks.setEstimate(id,nil)
        XCTAssertNil(tasks.rows[0].minutes)
        XCTAssertEqual(StudyAction.lengths(with:35).filter{(30...40).contains($0)},[30,35,40])
        XCTAssertEqual(StudyAction.lengths(with:nil),StudyAction.lengths(with:15))
    }

    /// The row as version 128 reads and writes it.
    private struct Row128:Codable {
        var id:UUID,title:String,course:String,listed:Bool,start:Date
        var finished:Date?
        var remoteID:String?
        var assignmentKey:String?
    }
    private struct Board128:Codable {var rows:[Row128]}

    func testBothVersionsKeepEveryTaskOfTheOther() throws {
        let old=#"{"rows":[{"id":"D509DE99-DB09-4225-A9DD-D5B5C938F885","title":"Okuma","course":"CS405","listed":true,"start":0}]}"#
        var record=PanelID.three.record()
        record.options["studyTasks"]=old
        let tile=Tile(record)
        XCTAssertEqual(tile.studyBoard.rows.map(\.title),["Okuma"])
        XCTAssertNil(tile.studyBoard.rows[0].estimate)
        let read=tile.studyBoard
        tile.studyBoard=read
        XCTAssertEqual(tile.options["studyTasks"]?.contains("minutes"),false,"A task without an estimate is written as before")

        let id=tile.studyBoard.rows[0].id
        tile.studyBoard.setEstimate(id,40)
        tile.studyBoard.add("Rapor",course:"",now:now)
        let saved=try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(tile.record))
        XCTAssertEqual(Tile(saved).studyBoard,tile.studyBoard)
        let text=try XCTUnwrap(saved.options["studyTasks"])
        let back=try JSONDecoder().decode(Board128.self,from:Data(text.utf8))
        XCTAssertEqual(back.rows.map(\.title),["Okuma","Rapor"])
        XCTAssertEqual(back.rows.map(\.id),tile.studyBoard.rows.map(\.id))
        // After an edit in the old version the names stay and the estimate is gone, never guessed.
        let again=try JSONDecoder().decode(StudyBoard.self,from:JSONEncoder().encode(back))
        XCTAssertEqual(again.rows.map(\.title),["Okuma","Rapor"])
        XCTAssertEqual(again.rows.map(\.estimate),[nil,nil])
    }

    /// Nova asks every second, the answer still follows each edit.
    func testTheKeptListFollowsEveryEdit() {
        let tile=Tile(PanelID.three.record())
        XCTAssertNil(tile.indexedStudyBoard)
        tile.studyBoard=board([("Okuma","",15)])
        XCTAssertEqual(tile.indexedStudyBoard,tile.studyBoard)
        tile.studyBoard.setEstimate(tile.studyBoard.rows[0].id,40)
        XCTAssertEqual(tile.indexedStudyBoard?.rows.map(\.estimate),[40])
        tile.options["studyTasks"]="damaged"
        XCTAssertNil(tile.indexedStudyBoard)
        XCTAssertEqual(tile.options["studyTasks"],"damaged")
    }
}
