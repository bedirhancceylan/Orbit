import AppKit
import SwiftUI
import XCTest
@testable import Desk

final class GapWindowTests:XCTestCase {
    @MainActor func testShortPomodoroPhasesFillTheEntireFourHourRibbon() throws {
        for length in [120,1] {
            let s=Scenario(),pomo=Tile(Record(kind:.pomodoro))
            s.register(pomo)
            pomo.options=["rounds":"3","focusSeconds":String(length),"restSeconds":String(length),"longSeconds":String(length)]
            XCTAssertTrue(pomo.toggleClockRun())
            let begin=s.now
            for offset in [0,length] {
                s.advance(Double(offset))
                let line=CounterTimeline(try XCTUnwrap(s.desk.gapBlocker(s.tile)),now:s.now)
                XCTAssertEqual(line.parts.count,6)
                XCTAssertTrue(line.continuesRight)
                XCTAssertNil(line.part(at:line.origin-1))
                for second in [0,length-1,length,length*6,7680,13500,14399] {
                    let part=try XCTUnwrap(line.part(at:line.origin+Double(second)))
                    XCTAssertEqual(part.rest,((second+offset)/length)%2==1)
                    XCTAssertEqual(part.current,second<length)
                    XCTAssertEqual(part.start,begin+Double(offset+second/length*length))
                }
            }
        }
    }

    @MainActor func testNovaFourHoursFrom1155AndMinutePrecision() throws {
        let date=try XCTUnwrap(Calendar.current.date(from:DateComponents(year:2027,month:1,day:1,hour:11,minute:55)))
        let s=Scenario(date)
        let hours=GapHourRow.labels(from:date,format:OrbitFormat(choice:.english),twelveHour:false)
        XCTAssertEqual(hours,["11:55","12:55","13:55","14:55","15:55"])
        XCTAssertEqual(OrbitGapRibbon.x(150*60),175)
        XCTAssertEqual(s.plan.fraction(date+9000),0.625)
        for minute in 5...150 {
            XCTAssertTrue(s.plan.canStart(minute))
            let point=OrbitGapRibbon.x(Double(minute*60))
            XCTAssertEqual(OrbitGapRibbon.minutes(forTranslation:point),Double(minute),accuracy:0.000001)
        }
        XCTAssertEqual(GapLead.choices(GapPlan.longest),[5,15,25,50,90,150])
        XCTAssertFalse(s.start(151))
        s.tile.options["gapMinutes"]="150"
        XCTAssertEqual(s.desk.widgetFeed(at:s.now).minutes,150)
        XCTAssertTrue(s.start(150))
        XCTAssertEqual(s.left,9000)
        let session=try XCTUnwrap(s.desk.widgetFeed(at:s.now).session)
        XCTAssertEqual(session.total,9000)
        XCTAssertEqual(session.ends,date+9000)
        s.advance(7201)
        s.update()
        XCTAssertEqual(s.left,1799)
        XCTAssertEqual(s.tile.gapRun?.origin(at:s.now,fallback:s.now),date)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(60)
        XCTAssertTrue(s.desk.resumeGap(s.tile,at:s.now))
        s.advance(1799)
        s.update()
        XCTAssertEqual(s.saved,9000,accuracy:0.01)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
    }

    @MainActor func testNovaHourRowMaintainsFiveLocalTimesAcrossMidnightAndNoon() throws {
        var calendar=Calendar.current
        calendar.timeZone = .current
        for hour in [11,23] {
            let date=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:12,day:30,hour:hour,minute:21)))
            let instants=GapHourRow.dates(from:date)
            XCTAssertEqual(instants.map{$0.timeIntervalSince(date)},[0,3600,7200,10800,14400])
            for language in ["tr","en"] {
                let format=OrbitFormat(choice:.system,languages:[language],region:Locale(identifier:"en_TR"))
                for twelve in [false,true] {
                    let ticks=GapHourRow.labels(from:date,format:format,twelveHour:twelve)
                    XCTAssertEqual(ticks.count,5)
                    XCTAssertEqual(ticks[0],format.time(date,twelveHour:twelve))
                    // The period changes at noon or midnight, one hour from each origin.
                    XCTAssertEqual(ticks[1],format.time(date+3600,twelveHour:twelve))
                    XCTAssertEqual(ticks[2],twelve ? "1:21":format.time(date+7200,twelveHour:false))
                    XCTAssertTrue(ticks.allSatisfy{!$0.isEmpty})
                }
            }
        }
    }

    /// 30 December 2026 is a Wednesday.
    @MainActor func testTheFirstHourAfterMidnightNamesItsDay() throws {
        var calendar=Calendar(identifier:.gregorian)
        let zone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        calendar.timeZone=zone
        let date=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:12,day:30,hour:22,minute:51)))
        let tr=OrbitFormat(choice:.turkish),en=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertEqual(GapHourRow.spoken(from:date,format:tr,zone:zone,twelveHour:false),["22:51","23:51","Perşembe 00:51","01:51","02:51"])
        XCTAssertEqual(GapHourRow.spoken(from:date,format:en,zone:zone,twelveHour:true)[2],"Thursday 12:51 AM")
        XCTAssertEqual(GapHourRow.spoken(from:date-3*3600,format:tr,zone:zone,twelveHour:false).last,"23:51","The same day needs no name")
    }

    @MainActor final class Scenario {
        final class Time {
            let base:Date
            var elapsed:TimeInterval=0
            var now:Date {base+elapsed}
            init(_ base:Date) {self.base=base}
        }
        let time:Time
        let desk:Desktop
        let tile:Tile
        var now:Date {time.now}
        var plan:GapPlan {desk.gapPlan(for:tile,at:now)}
        var left:TimeInterval {tile.timer.remaining(at:now)}
        var saved:TimeInterval {desk.focus.gapEntry(tile)?.seconds ?? 0}
        init(_ base:Date=CampusClock.date(2026,12,28,14)) {
            let clock=Time(base)
            time=clock
            desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
            desk.focus.now={clock.now}
            desk.focus.reading={.init(continuous:clock.elapsed,awake:clock.elapsed)}
            desk.focus.archive.timeZone="Europe/Istanbul"
            desk.focus.announce={_,_ in XCTFail("Unrequested alert")}
            tile=Tile(PanelID.timer.record())
            tile.options[InkDesign.key]="1"
            tile.options["orbitGap"]="1"
            tile.setMode("focus")
            tile.timer.tone = .silent
            register(tile)
        }
        func register(_ card:Tile) {
            card.desktop=desk
            desk.items.append(card)
            desk.itemsByID[card.id]=card
            desk.board.current.put(OrbitLocation(card.record))
        }
        func busy(_ minute:Int) {
            let begin=time.base+Double(minute*60)
            tile.campusAgenda.saved=[.init(title:"Test",kind:.meeting,start:begin,end:begin+1800)]
        }
        func shuttle() -> Tile {
            let card=Tile(PanelID.shuttle.record())
            register(card)
            var schedule=CampusPlan.example
            schedule.custom[0].byDay=[2:[871,942]]
            card.campusPlan=schedule
            tile.gapDeparture=GapDeparture(card:card.id,plan:schedule,at:now)
            return card
        }
        @discardableResult func tasks(_ rows:[(String,String,Int?)]) -> Tile {
            let card=Tile(PanelID.three.record())
            var board=StudyBoard()
            for (title,course,minutes) in rows {board.add(title,course:course,now:now,minutes:minutes)}
            card.studyBoard=board
            register(card)
            return card
        }
        @discardableResult func start(_ minutes:Int=25) -> Bool {desk.startGap(tile,minutes:minutes,at:now)}
        func advance(_ seconds:TimeInterval) {time.elapsed+=seconds}
        func update() {desk.focus.update(tile,at:now)}
        func novaAxis() throws -> GapAxis {
            let run=try XCTUnwrap(tile.gapRun)
            let anchor=tile.timer.phase == .finished || tile.timer.ringing ? desk.focus.gapEntry(tile)?.spans.last?.end ?? now:now
            let origin=run.origin(at:anchor,fallback:time.base)
            let plan=desk.gapPlan(for:tile,at:now,origin:origin)
            let face=InkGapFace(tile:tile,desk:desk,plan:plan,now:now,minutes:Int(run.target/60),reference:time.base,
                                visible:true,refresh:{})
            return face.axis(mode:.still,covered:false)
        }
    }

    /// The hours own their strip. No title, control or overlay may cover it.
    @MainActor func testHoursStayVisibleInEveryStateAndLanguage() throws {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        func other(_ s:Scenario,_ kind:Kind,_ options:[String:String]=[:]) {
            let card=Tile(Record(kind:kind))
            card.options=options
            card.options["anchor"]=String(s.now.timeIntervalSince1970-960)
            s.register(card)
        }
        struct State {
            let name:String
            var hour=14.0,typing=false,inspecting=false,naming=false,picking=false
            var prepare:(Scenario)->Void={_ in}
        }
        let states:[State]=[
            .init(name:"idle"),
            .init(name:"event ahead",prepare:{$0.busy(55)}),
            .init(name:"busy now",prepare:{$0.busy(-5)}),
            .init(name:"entering a duration",typing:true),
            .init(name:"naming a topic",naming:true),
            .init(name:"naming with recent topics",naming:true,prepare:{ s in
                for (days,topic) in [(3.0,"CS 301"),(2,"CS 310"),(1,"A very long name of a project")] {
                    let id=UUID(),start=s.now-days*86400
                    s.desk.focus.archive.sessions[id]=FocusEntry(id:id,widget:id,label:topic,started:start,spans:[.init(start:start,end:start+600)],completed:true)
                }
                s.desk.setGapTopic(s.tile,"CS 301");s.start();s.advance(300);s.update()
            }),
            .init(name:"running with a topic",prepare:{ s in
                s.desk.setGapTopic(s.tile,"A very long name of a project");s.start();s.advance(300);s.update()
            }),
            .init(name:"tasks that fit",prepare:{$0.busy(30);$0.tasks([("Okuma","",15),("Rapor","CS310",40)])}),
            .init(name:"choosing a task",picking:true,prepare:{ s in
                s.busy(30);s.tasks([("Okuma","",15),("A very long name of a report that goes on","CS310",40),("Notlar","",10)])
            }),
            .init(name:"details",inspecting:true,prepare:{$0.busy(55)}),
            .init(name:"running",prepare:{$0.start();$0.advance(300);$0.update()}),
            .init(name:"running details",inspecting:true,prepare:{$0.start();$0.advance(300);$0.update()}),
            .init(name:"paused",prepare:{$0.start();$0.advance(300);$0.update();_=$0.desk.pauseGap($0.tile)}),
            .init(name:"ended early",prepare:{ s in
                s.start();s.advance(600);s.update()
                if let request=s.desk.beginEndingGap(s.tile) {_=s.desk.confirmEndGap(s.tile,request:request)}
            }),
            .init(name:"pomodoro elsewhere",prepare:{other($0,.pomodoro,["focus":"48","rest":"5"])}),
            .init(name:"stopwatch elsewhere",prepare:{other($0,.stopwatch)}),
            .init(name:"across midnight",hour:23.6),
            .init(name:"running across midnight",hour:23.6,prepare:{$0.start();$0.advance(300);$0.update()})
        ]
        let size=CGSize(width:320,height:168),colors=GapPalette(dark:true)
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish,region:Locale(identifier:english ? "en_US":"tr_TR"))
            for state in states {
                let s=Scenario(CampusClock.date(2026,12,28,0)+state.hour*3600)
                state.prepare(s)
                let mirrored=s.tile.timer.phase == .ready || s.tile.timer.paused ? s.desk.gapBlocker(s.tile,at:s.now):nil
                XCTAssertEqual(mirrored != nil,state.name.hasSuffix("elsewhere"),state.name)
                let plan=s.plan,origin=mirrored.map{CounterTimeline($0,now:s.now).origin} ?? plan.origin
                let face=InkGapFace(tile:s.tile,desk:s.desk,plan:plan,now:s.now,minutes:25,reference:s.now,visible:false,
                                    refresh:{},typing:state.typing,inspecting:state.inspecting,naming:state.naming,picking:state.picking)
                // The row ends the axis, and it has its own place under the line of another counter.
                let middle=mirrored == nil ? GapLead.axis+20:GapCounterStrip.hours
                XCTAssertEqual(middle,96,"The clock row never moves between planning, running and mirroring")
                // The early stop above is confirmed at the same instant as the last work interval ends.
                let onNow=mirrored != nil || s.tile.timer.running || s.tile.timer.paused || state.name=="ended early"
                let hours=ZStack {
                    colors.card
                    GapHourRow(origin:origin,colors:colors,twelveHour:OrbitFormat.current.usesTwelveHour(nil),chosen:onNow ? s.now:nil).position(x:160,y:middle)
                }
                let card=try CardSheetTests.image(face,size,scale:2),alone=try CardSheetTests.image(hours,size,scale:2)
                let a=try XCTUnwrap(card.bitmapData),b=try XCTUnwrap(alone.bitmapData)
                var ink=0,visible=0
                for y in Int((middle-8)*2)..<Int((middle+8)*2) {
                    for x in 0..<card.pixelsWide where b[y*alone.bytesPerRow+x*4]>110 {
                        ink+=1
                        if abs(Int(a[y*card.bytesPerRow+x*4])-Int(b[y*alone.bytesPerRow+x*4]))<48 {visible+=1}
                    }
                }
                let name=state.name+(english ? " en":" tr")
                XCTAssertGreaterThan(ink,400,name)
                XCTAssertGreaterThan(Double(visible)/Double(max(1,ink)),0.97,name)
            }
        }
    }

    /// The topic goes with the time that is measured, never with time before it.
    @MainActor func testATopicNamesTheTimeFromTheMomentItIsChosen() throws {
        let s=Scenario(),desk=s.desk,tile=s.tile
        XCTAssertNil(tile.gapTopic(at:s.now))
        XCTAssertTrue(desk.setGapTopic(tile,"  CS   301 "))
        XCTAssertEqual(tile.gapTopic(at:s.now),"CS 301")
        XCTAssertTrue(s.start())
        s.advance(600);s.update()
        let run=try XCTUnwrap(tile.timer.runID),left=s.left
        XCTAssertTrue(desk.setGapTopic(tile,"CS 310"))
        XCTAssertEqual(tile.timer.runID,run,"The same session goes on")
        XCTAssertEqual(s.left,left)
        s.advance(300);s.update()
        XCTAssertTrue(desk.setGapTopic(tile,""),"No topic is a choice too")
        XCTAssertNil(tile.gapTopic(at:s.now))
        s.advance(120);s.update()
        XCTAssertTrue(desk.pauseGap(tile))
        s.advance(900)
        XCTAssertTrue(desk.setGapTopic(tile,"CS 301"))
        XCTAssertTrue(desk.resumeGap(tile,at:s.now))
        s.advance(480);s.update()
        let entry=try XCTUnwrap(desk.focus.gapEntry(tile))
        XCTAssertEqual(entry.pieces.map(\.topic),["CS 301","CS 310",nil,"CS 301"])
        XCTAssertEqual(entry.pieces.map{$0.seconds.rounded()},[600,300,120,480])
        XCTAssertEqual(entry.pieces.reduce(0){$0+$1.seconds},entry.seconds,accuracy:0.001)
        XCTAssertTrue(tile.timer.ringing || tile.timer.phase == .finished,"25 minutes of work are over")
    }

    /// One press sets the topic and the time. Only Start starts.
    @MainActor func testChoosingATaskSetsTopicAndTimeAndStartsNothing() throws {
        let s=Scenario(),desk=s.desk,tile=s.tile
        s.busy(30)
        let list=s.tasks([("Okuma","",15),("Rapor","CS310",40),("Notlar","",nil)]),rows=list.studyBoard.rows
        let offers=desk.gapTasks(for:tile,plan:s.plan)
        XCTAssertEqual(offers.map(\.title),["Okuma","Rapor"])
        XCTAssertEqual(offers.map(\.minutes),[15,28])
        desk.setGapTopic(tile,"Fizik")
        XCTAssertTrue(desk.chooseGapTask(tile,rows[1].id,at:s.now))
        XCTAssertEqual(tile.gapTopic(at:s.now),"CS310")
        XCTAssertEqual(tile.options["gapMinutes"],"28")
        XCTAssertEqual(tile.timer.phase,.ready)
        XCTAssertTrue(desk.focus.archive.sessions.isEmpty)
        XCTAssertFalse(desk.chooseGapTask(tile,rows[2].id,at:s.now),"No estimate, no offer")
        XCTAssertFalse(desk.chooseGapTask(tile,UUID(),at:s.now))
        XCTAssertEqual(tile.gapTopic(at:s.now),"CS310")
        XCTAssertTrue(s.start(28))
        XCTAssertEqual(desk.gapTasks(for:tile,plan:s.plan),[],"One task at a time")
        s.advance(28*60);s.update()
        let entry=try XCTUnwrap(desk.focus.gapEntry(tile))
        XCTAssertEqual(entry.pieces.map(\.topic),["CS310"])
        XCTAssertEqual(entry.seconds,1680,accuracy:0.001,"The record holds the time that was measured, not the estimate")
        XCTAssertEqual(desk.focus.palette()["CS310"],0)
        XCTAssertEqual(list.studyBoard.rows,rows,"Nova neither finishes nor changes a task")
    }

    /// The names on the card may be a second old.
    @MainActor func testAChosenTaskIsCheckedAgain() throws {
        let s=Scenario(),desk=s.desk,tile=s.tile
        s.busy(30)
        let list=s.tasks([("Okuma","",15),("Rapor","",40)]),rows=list.studyBoard.rows
        s.advance(600)
        XCTAssertTrue(desk.chooseGapTask(tile,rows[1].id,at:s.now))
        XCTAssertEqual(tile.options["gapMinutes"],"18","The part shrinks with the free time")
        list.studySession.mark(rows[0],done:true,now:s.now)
        XCTAssertFalse(desk.chooseGapTask(tile,rows[0].id,at:s.now))
        XCTAssertEqual(tile.gapTopic(at:s.now),"Rapor")
        s.advance(14*60)
        XCTAssertEqual(desk.gapTasks(for:tile,plan:s.plan),[],"Four minutes are too short")
        XCTAssertFalse(desk.chooseGapTask(tile,rows[1].id,at:s.now))
        // Busy, or free only later.
        let busy=Scenario()
        busy.busy(-5);busy.tasks([("Okuma","",15)])
        XCTAssertEqual(busy.desk.gapTasks(for:busy.tile,plan:busy.plan),[])
        // Another counter is running.
        let other=Scenario(),row=other.tasks([("Okuma","",15)]).studyBoard.rows[0]
        let card=Tile(Record(kind:.stopwatch))
        card.options["anchor"]=String(other.now.timeIntervalSince1970-960)
        other.register(card)
        XCTAssertFalse(other.desk.chooseGapTask(other.tile,row.id,at:other.now))
        XCTAssertNil(other.tile.options["gapMinutes"])
        XCTAssertNil(other.tile.gapTopic(at:other.now))
    }

    @MainActor func testATopicWaitsTwoHoursAndNeverNamesTheNextDay() throws {
        let s=Scenario(),desk=s.desk,tile=s.tile
        desk.setGapTopic(tile,"Fizik")
        s.start();s.advance(1500);s.update()
        tile.acknowledge()
        XCTAssertTrue(desk.resetGap(tile))
        XCTAssertEqual(tile.gapTopic(at:s.now),"Fizik","The next session often continues the subject")
        XCTAssertEqual(tile.label,"","An older Orbit would name every later session with it")
        XCTAssertEqual(Tile.gapTopicRest,7200)
        s.advance(Tile.gapTopicRest)
        XCTAssertEqual(tile.gapTopic(at:s.now),"Fizik")
        s.advance(1)
        XCTAssertNil(tile.gapTopic(at:s.now))
        XCTAssertTrue(s.start(5))
        XCTAssertNil(tile.gapTopic(at:s.now))
        s.advance(300);s.update()
        let last=try XCTUnwrap(desk.focus.gapEntry(tile))
        XCTAssertEqual(last.pieces.map(\.topic),[nil])
        XCTAssertEqual(desk.focus.palette()["Fizik"],0)
    }

    /// The two hours begin with the end of the work, not with the next click.
    @MainActor func testASessionThatWaitedOvernightLeavesNoTopic() throws {
        let s=Scenario(),desk=s.desk,tile=s.tile
        desk.setGapTopic(tile,"Fizik")
        s.start();s.advance(1500);s.update()
        tile.acknowledge()
        s.advance(12*3600)
        XCTAssertEqual(tile.gapTopic(at:s.now),"Fizik","The ended session is still on the card")
        XCTAssertTrue(desk.resetGap(tile))
        XCTAssertNil(tile.gapTopic(at:s.now))
    }

    /// An ended session shows its record. What was chosen after the last minute
    /// never had any time, and Done must not write it over the record.
    @MainActor func testAnEndedSessionShowsWhatWasRecorded() throws {
        let cases:[(String,String?)]=[("",nil),("Fizik","Fizik")]
        for (first,recorded) in cases {
            let s=Scenario(),desk=s.desk,tile=s.tile
            desk.setGapTopic(tile,first)
            s.start();s.advance(600);s.update()
            XCTAssertTrue(desk.pauseGap(tile))
            XCTAssertTrue(desk.setGapTopic(tile,"Kimya"))
            XCTAssertEqual(tile.gapTopic(at:s.now),"Kimya","It names the time after the pause")
            let request=try XCTUnwrap(desk.beginEndingGap(tile))
            XCTAssertTrue(desk.confirmEndGap(tile,request:request))
            XCTAssertEqual(tile.gapTopic(at:s.now),recorded)
            XCTAssertEqual(desk.focus.gapEntry(tile)?.pieces.map(\.topic),[recorded])
            s.advance(30)
            XCTAssertTrue(desk.resetGap(tile))
            XCTAssertEqual(tile.gapTopic(at:s.now),"Kimya","The last choice goes on in the next session")
        }
        // Taking the topic away during the pause is such a choice too.
        let bare=Scenario()
        bare.desk.setGapTopic(bare.tile,"Fizik")
        bare.start();bare.advance(600);bare.update()
        XCTAssertTrue(bare.desk.pauseGap(bare.tile))
        XCTAssertTrue(bare.desk.setGapTopic(bare.tile,""))
        let end=try XCTUnwrap(bare.desk.beginEndingGap(bare.tile))
        XCTAssertTrue(bare.desk.confirmEndGap(bare.tile,request:end))
        XCTAssertEqual(bare.tile.gapTopic(at:bare.now),"Fizik")
        XCTAssertTrue(bare.desk.resetGap(bare.tile))
        XCTAssertNil(bare.tile.gapTopic(at:bare.now))
        // A correction in the history reaches the card that still shows the session.
        let s=Scenario(),tile=s.tile
        s.desk.setGapTopic(tile,"Fizik")
        s.start();s.advance(1500);s.update()
        tile.acknowledge()
        let run=try XCTUnwrap(tile.timer.runID)
        XCTAssertTrue(s.desk.focus.rename(run,to:"Kimya"))
        XCTAssertEqual(tile.gapTopic(at:s.now),"Kimya")
        XCTAssertTrue(s.desk.resetGap(tile))
        XCTAssertEqual(tile.gapTopic(at:s.now),"Kimya","The next session offers the corrected name")
        // Also when the session had no topic at first.
        let plain=Scenario()
        plain.start();plain.advance(1500);plain.update()
        plain.tile.acknowledge()
        XCTAssertTrue(plain.desk.focus.rename(try XCTUnwrap(plain.tile.timer.runID),to:"Kimya"))
        XCTAssertTrue(plain.desk.resetGap(plain.tile))
        XCTAssertEqual(plain.tile.gapTopic(at:plain.now),"Kimya")
        // Named on the ended card, then corrected or cleared in the history.
        for (corrected,offered) in [("CS 301","CS 301"),(StudyTopic.name(""),nil)] as [(String,String?)] {
            let late=Scenario()
            late.start();late.advance(1500);late.update()
            late.tile.acknowledge()
            XCTAssertTrue(late.desk.setGapTopic(late.tile,"CS301"))
            late.advance(60)
            XCTAssertTrue(late.desk.focus.rename(try XCTUnwrap(late.tile.timer.runID),to:corrected))
            XCTAssertTrue(late.desk.resetGap(late.tile))
            XCTAssertEqual(late.tile.gapTopic(at:late.now),offered)
        }
    }

    /// Emptying the topic of a paused card in the history writes no word into it.
    @MainActor func testAnEmptiedTopicLeavesTheCardWithoutAWord() throws {
        let s=Scenario(),tile=s.tile
        s.desk.setGapTopic(tile,"Fizik")
        s.start();s.advance(600);s.update()
        XCTAssertTrue(s.desk.pauseGap(tile))
        let run=try XCTUnwrap(tile.timer.runID)
        XCTAssertTrue(s.desk.focus.rename(run,to:StudyTopic.name("")))
        XCTAssertEqual(tile.label,"")
        XCTAssertNil(tile.gapTopic(at:s.now))
        XCTAssertEqual(s.desk.focus.gapEntry(tile)?.pieces.map(\.topic),[nil])
    }

    /// Esc belongs to an open field on the card. The desktop takes it only while
    /// it has something of its own to cancel.
    @MainActor func testEscapeReachesTheContentOfACard() throws {
        final class Listener:NSView {
            var keys:[UInt16]=[]
            override var acceptsFirstResponder:Bool {true}
            override func keyDown(with event:NSEvent) {keys.append(event.keyCode)}
        }
        _=NSApplication.shared
        let s=Scenario(),panel=DeskPanel(s.tile,desk:s.desk,show:false),listener=Listener()
        defer {panel.close()}
        panel.contentView?.addSubview(listener)
        XCTAssertTrue(panel.makeFirstResponder(listener))
        func escape() throws {
            panel.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,
                                                           context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53)))
        }
        try escape()
        XCTAssertEqual(listener.keys,[53])
        panel.chrome.highlighted=true
        try escape()
        XCTAssertEqual(listener.keys,[53],"A selected card is released first")
    }

    /// A session can be named after its end. One with several topics is
    /// corrected in the history, where every part keeps its own name.
    @MainActor func testAFinishedSessionCanStillBeNamed() throws {
        let s=Scenario(),desk=s.desk,tile=s.tile
        s.start();s.advance(1500);s.update()
        tile.acknowledge()
        XCTAssertTrue(desk.setGapTopic(tile,"Bitirme projesi"))
        XCTAssertEqual(desk.focus.gapEntry(tile)?.pieces.map(\.topic),["Bitirme projesi"])
        XCTAssertEqual(desk.focus.gapEntry(tile)?.seconds ?? 0,1500,accuracy:0.001)
        XCTAssertTrue(desk.setGapTopic(tile,""))
        XCTAssertEqual(desk.focus.gapEntry(tile)?.pieces.map(\.topic),[nil])

        let two=Scenario()
        two.desk.setGapTopic(two.tile,"A");two.start();two.advance(600);two.update()
        two.desk.setGapTopic(two.tile,"B");two.advance(900);two.update()
        two.tile.acknowledge()
        XCTAssertFalse(two.desk.setGapTopic(two.tile,"C"))
        XCTAssertEqual(two.desk.focus.gapEntry(two.tile)?.pieces.map(\.topic),["A","B"])
    }

    @MainActor func testOldLabelsStayAndPreviewsTakeNoTopic() throws {
        let s=Scenario(),old=Scenario()
        old.tile.label="Lineer cebir"
        XCTAssertEqual(old.tile.gapTopic(at:old.now),"Lineer cebir","A name from the settings of an older version")
        old.start();old.advance(60);old.update()
        XCTAssertEqual(old.desk.focus.gapEntry(old.tile)?.label,"Lineer cebir")
        let preview=InkDesign.gap.draft(s.desk)
        XCTAssertFalse(s.desk.setGapTopic(preview,"CS 301"))
        s.desk.writable=false
        XCTAssertFalse(s.desk.setGapTopic(s.tile,"CS 301"))
        XCTAssertNil(s.tile.gapTopic(at:s.now))
    }

    /// Return names the time and Return again starts it, without the pointer.
    @MainActor func testReturnStartsRightAfterNaming() throws {
        _=NSApplication.shared
        for armed in [false,true] {
            let s=Scenario()
            s.desk.setGapTopic(s.tile,"CS 301")
            let face=InkGapFace(tile:s.tile,desk:s.desk,plan:s.plan,now:s.now,minutes:25,reference:s.now,visible:true,refresh:{},armed:armed)
            let host=NSHostingView(rootView:face),box=CGRect(x:0,y:0,width:320,height:168)
            host.sizingOptions=[]
            host.frame=box
            let panel=NSPanel(contentRect:box,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.isReleasedWhenClosed=false
            defer {panel.close()}
            panel.contentView=host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:.now+0.05)
            let event=try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,
                                                     context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:36))
            _=host.performKeyEquivalent(with:event)
            RunLoop.main.run(until:.now+0.05)
            XCTAssertEqual(s.tile.timer.running,armed)
            if armed {XCTAssertEqual(s.desk.focus.gapEntry(s.tile)?.label,"CS 301")}
        }
    }

    @MainActor func testNovaFindsRunningCopyAcrossProfilesStacksAndUnplacedCards() throws {
        let s=Scenario(),desk=s.desk,other=s.tile
        let card=Tile(InkDesign.gap.draft(desk).record)
        card.options["gapMinutes"]="26"
        s.register(card)
        XCTAssertTrue(s.start())
        s.advance(90)
        let timer=other.timer,history=desk.focus.archive,run=other.gapRun
        let conflict=try XCTUnwrap(desk.gapBlocker(card))
        XCTAssertEqual(conflict.state,.working)
        XCTAssertEqual(conflict.run,timer.runID)
        XCTAssertNil(desk.gapBlocker(other))
        XCTAssertNil(desk.gapBlocker(InkDesign.gap.draft(desk)))
        func checkTarget() {
            let board=desk.board
            XCTAssertTrue(desk.gapDestination(from:card,matching:conflict) === other)
            XCTAssertFalse(desk.startGap(card,minutes:26,at:s.now))
            XCTAssertEqual(desk.board,board)
            XCTAssertEqual(card.options["gapMinutes"],"26")
            XCTAssertEqual(card.timer.phase,.ready)
            XCTAssertEqual(other.timer,timer)
            XCTAssertEqual(other.gapRun,run)
            XCTAssertEqual(desk.focus.archive,history)
        }
        checkTarget()
        desk.board.current.stacks=[OrbitStack(members:[card.id,other.id],selected:card.id)]
        XCTAssertFalse(desk.current.exposed.contains(other.id))
        checkTarget()
        desk.board.current.remove(other.id)
        checkTarget()
        desk.board.profiles[1].put(OrbitLocation(other.record))
        checkTarget()
        XCTAssertNil(desk.gapDestination(from:InkDesign.gap.draft(desk),matching:conflict))
        XCTAssertTrue(desk.pauseFromGap(card,matching:conflict))
        XCTAssertNil(desk.gapBlocker(card))
        XCTAssertEqual(other.timer.runID,timer.runID)
        XCTAssertEqual(other.timer.remaining(at:s.now),1410)
        XCTAssertTrue(desk.startGap(card,minutes:26,at:s.now))
        XCTAssertTrue(other.timer.paused)
    }

    @MainActor func testNovaRechecksDestinationAndNeverStartsAReplacement() throws {
        let s=Scenario(),desk=s.desk
        let timer=Tile(InkDesign.timer.draft(desk).record)
        s.register(timer)
        timer.timer.start(minutes:5,at:s.now)
        XCTAssertEqual(desk.gapBlocker(s.tile)?.source,.dial)
        timer.reset()
        let other=Tile(InkDesign.study.draft(desk).record)
        s.register(other)
        other.timer.start(minutes:25,at:s.now)
        let initial=try XCTUnwrap(desk.gapBlocker(s.tile))
        XCTAssertEqual(initial.state,.working)
        other.timer.start(minutes:25,at:s.now)
        XCTAssertNil(desk.gapDestination(from:s.tile,matching:initial))
        other.options["studyBreak"]="1"
        XCTAssertEqual(desk.gapBlocker(s.tile)?.state,.onBreak)
        other.timer.toggle(at:s.now+60)
        XCTAssertNil(desk.gapBlocker(s.tile))
        other.timer.toggle(at:s.now+60)
        other.timer.update(at:s.now+1500)
        XCTAssertNil(desk.gapBlocker(s.tile))
        XCTAssertNil(desk.gapDestination(from:s.tile,matching:initial))
        XCTAssertTrue(other.timer.ringing)
        other.timer.silence()
        XCTAssertNil(desk.gapBlocker(s.tile))
        XCTAssertTrue(s.plan.canStart(26))
        s.busy(15)
        XCTAssertEqual(s.plan.minutes(26),13)
        XCTAssertEqual(s.tile.timer.phase,.ready)
        XCTAssertFalse(timer.timer.running)
    }

    @MainActor func testNovaMirrorsConfiguredPomodoroAndKeepsBothSuspendedSessions() throws {
        let s=Scenario(),pomo=Tile(Record(kind:.pomodoro))
        s.register(pomo)
        s.tile.options["gapMinutes"]="26"
        pomo.options=["rounds":"3","focus":"40","rest":"7","long":"18"]
        XCTAssertTrue(pomo.toggleClockRun())
        s.advance((40+7+12)*60)
        let reading=try XCTUnwrap(s.desk.gapBlocker(s.tile))
        XCTAssertEqual(reading.source,.pomodoro)
        XCTAssertEqual(reading.segments,[2400,420,2400,420,2400,1080])
        XCTAssertEqual(reading.segment,2)
        XCTAssertEqual(reading.remaining,1680)
        XCTAssertEqual(reading.fraction,0.3)
        XCTAssertFalse(s.start(26))
        XCTAssertTrue(s.desk.pauseFromGap(s.tile,matching:reading))
        XCTAssertNil(s.desk.gapBlocker(s.tile))
        XCTAssertEqual(s.tile.options["gapMinutes"],"26")
        XCTAssertTrue(s.start(26))
        let id=s.tile.timer.runID,paused=pomo.record
        s.advance(17)
        XCTAssertFalse(pomo.toggleClockRun())
        XCTAssertEqual(pomo.record,paused)
        XCTAssertEqual(s.desk.runningCounter()?.source,.nova)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        XCTAssertTrue(pomo.toggleClockRun())
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.remaining,1680)
        XCTAssertFalse(s.desk.pauseFromGap(s.tile,matching:reading))
        XCTAssertFalse(s.desk.resumeGap(s.tile,at:s.now))
        s.advance(1680)
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.state,.onBreak)
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.remaining,420)
        XCTAssertTrue(pomo.advancePomodoro())
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.segment,4)
        XCTAssertTrue(pomo.advancePomodoro())
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.remaining,1080)
        XCTAssertTrue(pomo.toggleClockRun())
        XCTAssertTrue(s.desk.resumeGap(s.tile,at:s.now))
        XCTAssertEqual(s.tile.timer.runID,id)
        XCTAssertEqual(s.left,26*60-17)
        XCTAssertEqual(s.desk.focus.archive.sessions.count,1)
    }

    /// Two and a half hours that begin before midnight end on the next day and are saved as one session.
    @MainActor func testTheLongestTimeRunsPastMidnight() throws {
        let s=Scenario(CampusClock.date(2026,12,28,23)),begin=s.now
        XCTAssertEqual(s.plan.slot?.end,begin+GapPlan.horizon)
        XCTAssertFalse(s.start(151))
        XCTAssertTrue(s.start(150))
        XCTAssertEqual(s.tile.gapRun?.target,9000)
        for _ in 0..<5 {
            s.advance(1700);s.update()
            XCTAssertTrue(s.tile.timer.running)
            XCTAssertEqual(s.tile.gapRun?.origin(at:s.now,fallback:s.now),begin,"The band stands still for the whole session")
        }
        s.advance(500);s.update()
        XCTAssertFalse(s.tile.timer.running)
        XCTAssertEqual(s.saved,9000,accuracy:0.01)
        XCTAssertEqual(s.desk.focus.gapEntry(s.tile)?.spans.last?.end.timeIntervalSince(begin) ?? 0,9000,accuracy:0.01)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
    }

    @MainActor func testNovaSpeaksTheEndBeyondTheFourHourAxisAfterAMidnightPause() throws {
        let begin=try XCTUnwrap(Calendar(identifier:.gregorian).date(from:.init(year:2026,month:12,day:30,hour:23)))
        let s=Scenario(begin)
        s.tile.options["12h"]="0"
        XCTAssertTrue(s.start(150))
        s.advance(30*60)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(100*60)
        let paused=try s.novaAxis()
        XCTAssertEqual(paused.plan.origin,begin)
        XCTAssertEqual(paused.edge,1)
        XCTAssertEqual(paused.hours.chosen,s.now)
        XCTAssertTrue(paused.description.hasSuffix("23:00 – 03:10"),paused.description)

        XCTAssertTrue(s.desk.resumeGap(s.tile,at:s.now))
        let running=try s.novaAxis()
        XCTAssertEqual(running.edge,1)
        XCTAssertTrue(running.description.hasSuffix("23:00 – 03:10"),running.description)
        s.advance(120*60)
        s.update()
        let completed=try s.novaAxis()
        XCTAssertTrue(completed.finished)
        XCTAssertFalse(completed.early)
        XCTAssertEqual(completed.plan.origin,begin+GapPlan.horizon)
        XCTAssertEqual(completed.hours.chosen,begin+250*60)
        XCTAssertTrue(completed.description.hasSuffix("23:00 – 03:10"),completed.description)
    }

    @MainActor func testNovaEarlyFinishHighlightsMidnightAndPreservesThePlannedEnd() throws {
        let begin=try XCTUnwrap(Calendar(identifier:.gregorian).date(from:.init(year:2026,month:12,day:30,hour:23)))
        let s=Scenario(begin)
        s.tile.options["12h"]="0"
        XCTAssertTrue(s.start(150))
        s.advance(60*60)
        let midnight=s.now
        let request=try XCTUnwrap(s.desk.beginEndingGap(s.tile))
        s.advance(90)
        XCTAssertTrue(s.desk.confirmEndGap(s.tile,request:request))
        let axis=try s.novaAxis()
        XCTAssertTrue(axis.finished && axis.early)
        XCTAssertEqual(axis.plan.origin+axis.edge*GapPlan.horizon,begin+150*60)
        XCTAssertEqual(axis.position,midnight)
        XCTAssertEqual(axis.hours.chosen,GapHourRow.dates(from:begin)[1])
        XCTAssertTrue(axis.description.contains("23:00:00 – 00:00:00"),axis.description)
    }

    /// What an older version has started or paused keeps its time, its goal and its question after two hours.
    @MainActor func testASessionOfAnOlderVersionGoesOnUnchanged() throws {
        let s=Scenario()
        XCTAssertTrue(s.start(90))
        let run=try XCTUnwrap(s.tile.gapRun),id=s.tile.timer.runID
        // The same record as before, read again.
        s.tile.gapRun=try JSONDecoder().decode(GapRun.self,from:JSONEncoder().encode(run))
        s.advance(1800)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(7199)
        XCTAssertFalse(s.desk.needsGapReview(s.tile,at:s.now))
        s.advance(1)
        XCTAssertTrue(s.desk.needsGapReview(s.tile,at:s.now),"The band reaches farther, but somebody was away as long as before")
        XCTAssertEqual(s.left,3600)
        XCTAssertTrue(s.desk.reassessGap(s.tile,at:s.now))
        XCTAssertTrue(s.desk.resumeGap(s.tile,at:s.now))
        XCTAssertEqual(s.tile.timer.runID,id)
        XCTAssertEqual(s.tile.gapRun?.target,run.target)
        XCTAssertEqual(s.saved,1800,accuracy:0.01)
    }

    @MainActor func testMirroredCounterSharesTheAxisOfTheClockLabels() throws {
        let s=Scenario(),pomo=Tile(Record(kind:.pomodoro))
        s.register(pomo)
        pomo.options=["rounds":"4","focus":"48","rest":"5","long":"15"]
        XCTAssertTrue(pomo.toggleClockRun())
        let begin=s.now
        s.advance(12*60)
        let first=try XCTUnwrap(s.desk.gapBlocker(s.tile)),line=CounterTimeline(first,now:s.now)
        XCTAssertEqual(line.origin,begin)
        XCTAssertEqual(line.position(s.now),0.05,accuracy:0.0001)
        XCTAssertEqual(first.end(from:s.now),begin+48*60)
        // 48 focus, 5 break, 48 focus, 5 break, then the next focus fills the window.
        XCTAssertEqual(line.parts.prefix(4).map{$0.end.timeIntervalSince(begin)/60},[48,53,101,106])
        XCTAssertEqual(line.parts.prefix(4).map(\.rest),[false,true,false,true])
        XCTAssertEqual(line.parts.filter(\.current).count,1)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(line.part(at:begin+14399)).end,line.origin+CounterTimeline.horizon)
        XCTAssertTrue(line.continuesRight,"The next round lies behind the last hour")
        XCTAssertFalse(line.continuesLeft)
        XCTAssertEqual(GapHourRow.dates(from:line.origin)[1],begin+GapPlan.mark)
        // The labels stand still while the marker moves.
        s.advance(60)
        let later=try XCTUnwrap(s.desk.gapBlocker(s.tile))
        XCTAssertEqual(CounterTimeline(later,now:s.now).origin,line.origin)
        XCTAssertTrue(first.status.contains("Pomodoro"))
        XCTAssertTrue(first.status.contains("36"),first.status)
        XCTAssertEqual(GapCounterStrip.round(first).suffix(3),"1/4")
        XCTAssertTrue(GapCounterStrip.upcoming(first,now:begin+720).contains("5"))
        s.advance(36*60)
        XCTAssertTrue(try XCTUnwrap(s.desk.gapBlocker(s.tile)).status.contains("4"))
    }

    @MainActor func testMirroredLongAndOpenCountersStayOnTheAxis() throws {
        let s=Scenario(),dial=Tile(InkDesign.timer.draft(s.desk).record)
        s.register(dial)
        dial.timer.configure(minutes:240)
        dial.toggle()
        for minute in stride(from:0,to:240,by:7) {
            let counter=try XCTUnwrap(s.desk.gapBlocker(s.tile)),line=CounterTimeline(counter,now:s.now)
            XCTAssertTrue((0...0.76).contains(line.position(s.now)),"\(minute)")
            XCTAssertEqual(line.parts.count,1)
            XCTAssertEqual(line.continuesLeft,line.origin>s.now-counter.elapsed,"\(minute)")
            XCTAssertEqual(line.continuesRight,try XCTUnwrap(counter.end(from:s.now))>line.origin+CounterTimeline.horizon,"\(minute)")
            s.advance(7*60)
        }
        dial.reset()
        let watch=Tile(Record(kind:.stopwatch))
        s.register(watch)
        XCTAssertTrue(watch.toggleClockRun())
        s.advance(3*3600+95)
        watch.options["laps"]="32,10000"
        let counter=try XCTUnwrap(s.desk.gapBlocker(s.tile)),line=CounterTimeline(counter,now:s.now)
        XCTAssertNil(counter.end(from:s.now))
        XCTAssertTrue((0...0.76).contains(line.position(s.now)))
        XCTAssertEqual(line.parts.last?.end,s.now,"Nothing is announced for the future")
        XCTAssertTrue(line.continuesLeft)
        XCTAssertFalse(line.continuesRight)
        XCTAssertEqual(line.laps.count,1,"A lap before the visible window is left out")
    }

    @MainActor func testAnyCardCanPauseTheRunningCounterOnce() throws {
        let s=Scenario(),pomo=Tile(Record(kind:.pomodoro)),timer=Tile(PanelID.timer.record())
        s.register(pomo);s.register(timer)
        XCTAssertTrue(pomo.toggleClockRun())
        s.advance(600)
        let active=try XCTUnwrap(s.desk.runningCounter())
        timer.toggle()
        XCTAssertFalse(timer.timer.running)
        XCTAssertTrue(s.desk.pauseCounter(matching:active))
        XCTAssertFalse(s.desk.pauseCounter(matching:active))
        XCTAssertEqual(ClockRun(pomo.options).elapsed(s.now),600)
        timer.toggle()
        XCTAssertTrue(timer.timer.running)
        XCTAssertFalse(s.desk.pauseCounter(matching:active),"An old tap must not stop another counter")
        XCTAssertTrue(timer.timer.running)
        XCTAssertTrue(s.start() == false)
    }

    @MainActor func testEveryCounterPairBlocksStartAndResumeAndReleasesOnPause() throws {
        let s=Scenario(),desk=s.desk
        let cards=[s.tile,Tile(PanelID.timer.record()),Tile(InkDesign.timer.draft(desk).record),
                   Tile(InkDesign.study.draft(desk).record),Tile(Record(kind:.hourglass)),
                   Tile(Record(kind:.pomodoro)),Tile(Record(kind:.stopwatch))]
        for card in cards.dropFirst() {s.register(card)}
        func toggle(_ card:Tile) {
            if card === s.tile {
                if card.timer.running {_=desk.pauseGap(card)}
                else if card.timer.paused {_=desk.resumeGap(card,at:s.now)}
                else {_=s.start()}
            } else if card.kind.isTimer {card.toggle()}
            else {card.toggleClockRun()}
        }
        for _ in 0...1 {
            for card in cards {
                s.advance(1)
                toggle(card)
                XCTAssertEqual(desk.runningCounter()?.card,card.id)
                for blocked in cards where card !== blocked {
                    let before=blocked.record
                    toggle(blocked)
                    XCTAssertEqual(blocked.record,before)
                    XCTAssertEqual(desk.runningCounter()?.card,card.id)
                }
                s.advance(1)
                toggle(card)
                XCTAssertNil(desk.runningCounter())
            }
        }
    }

    @MainActor func testDialUsesActiveDurationAndStopwatchHasNoSyntheticGoal() throws {
        let s=Scenario(),dial=Tile(InkDesign.timer.draft(s.desk).record)
        s.register(dial)
        dial.timer.configure(minutes:90)
        dial.toggle()
        dial.timer.configure(minutes:5)
        s.advance(36*60)
        let current=try XCTUnwrap(s.desk.gapBlocker(s.tile))
        XCTAssertEqual(GapCounterStrip.clock(4933),"1:22:13")
        XCTAssertEqual(GapCounterStrip.clock(3599.4),"1:00:00")
        XCTAssertEqual(current.remaining,54*60)
        XCTAssertEqual(current.fraction,0.4)
        dial.reset()
        let watch=Tile(Record(kind:.stopwatch))
        s.register(watch)
        XCTAssertTrue(watch.toggleClockRun())
        s.advance(95)
        watch.options["laps"]="32,71"
        let running=try XCTUnwrap(s.desk.gapBlocker(s.tile))
        XCTAssertNil(running.fraction)
        XCTAssertNil(running.remaining)
        XCTAssertEqual(running.laps,[32,71])
        XCTAssertEqual(running.elapsed,95)
        XCTAssertFalse(s.desk.pauseFromGap(s.tile,matching:current))
        XCTAssertTrue(s.desk.pauseFromGap(s.tile,matching:running))
        XCTAssertEqual(watch.options["laps"],"32,71")
        ClockRun.reset(&watch.options)
        XCTAssertNil(s.desk.gapBlocker(s.tile))
        XCTAssertTrue(s.start())
    }

    @MainActor func testUndoOfAStopwatchResetNeverStartsASecondCounter() throws {
        let s=Scenario(),watch=Tile(Record(kind:.stopwatch)),pomo=Tile(Record(kind:.pomodoro))
        s.register(watch);s.register(pomo)
        XCTAssertTrue(watch.toggleClockRun())
        s.advance(60)
        watch.options["laps"]="20,45"
        let first=try XCTUnwrap(watch.resetClockRun())
        XCTAssertNil(s.desk.runningCounter())
        XCTAssertTrue(watch.restoreClockRun(first))
        XCTAssertEqual(s.desk.runningCounter()?.card,watch.id)
        XCTAssertEqual(watch.options["laps"],"20,45")
        let second=try XCTUnwrap(watch.resetClockRun())
        XCTAssertTrue(pomo.toggleClockRun())
        s.advance(5)
        XCTAssertTrue(watch.restoreClockRun(second))
        XCTAssertEqual(s.desk.runningCounter()?.card,pomo.id)
        XCTAssertFalse(ClockRun(watch.options).running)
        XCTAssertEqual(ClockRun(watch.options).elapsed(s.now),60)
        XCTAssertEqual(watch.options["laps"],"20,45")
    }

    @MainActor func testRestoreParallelCountersWithoutDiscardingProgressOrStartingAWinner() throws {
        let s=Scenario(),watch=Tile(Record(kind:.stopwatch)),timer=Tile(PanelID.timer.record())
        watch.options=["laps":"10,30","anchor":String(s.now.timeIntervalSince1970-32)]
        timer.timer.start(minutes:5,at:s.now-20)
        s.desk.loadArchive(.init(items:[timer.record,watch.record]))
        XCTAssertNil(s.desk.runningCounter())
        let copy=try XCTUnwrap(s.desk.item(timer.id)),clock=try XCTUnwrap(s.desk.item(watch.id))
        XCTAssertEqual(copy.timer.runID,timer.timer.runID)
        XCTAssertEqual(copy.timer.remaining(at:s.now),280)
        XCTAssertEqual(clock.options["laps"],"10,30")
        XCTAssertEqual(ClockRun(clock.options).offset,32)
        XCTAssertTrue(clock.toggleClockRun())
        copy.toggle()
        XCTAssertTrue(copy.timer.paused)
    }

    @MainActor func testSecondPrecisionAndLegacyPlanDefaults() throws {
        let s=Scenario(),p=Tile(Record(kind:.pomodoro))
        s.register(p)
        p.options=["rounds":"99","focusSeconds":"49","restSeconds":"12","longSeconds":"75"]
        XCTAssertEqual(p.pomodoroRounds,4)
        p.options["rounds"]="1"
        XCTAssertTrue(p.toggleClockRun())
        let previous=try XCTUnwrap(s.desk.gapBlocker(s.tile))
        s.advance(49)
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.remaining,75)
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.state,.onBreak)
        XCTAssertNil(s.desk.gapDestination(from:s.tile,matching:previous))
        XCTAssertFalse(s.desk.pauseFromGap(s.tile,matching:previous))
        s.advance(75)
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.remaining,49)
        XCTAssertEqual(s.desk.gapBlocker(s.tile)?.segment,0)
    }

    @MainActor func testNovaConflictAlsoBlocksShorterAndUnplannedResume() throws {
        let s=Scenario()
        s.busy(28)
        XCTAssertTrue(s.start())
        s.advance(600)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(120)
        let other=Tile(InkDesign.study.draft(s.desk).record)
        s.register(other)
        other.timer.start(minutes:5,at:s.now)
        let blocker=try XCTUnwrap(s.desk.gapBlocker(s.tile))
        XCTAssertTrue(s.desk.gapDestination(from:s.tile,matching:blocker) === other)
        XCTAssertEqual(s.plan.resume(s.left),.shorter(14))
        XCTAssertFalse(s.desk.resumeGap(s.tile,acceptingMinutes:14,at:s.now))
        XCTAssertFalse(s.desk.resumeGapWithoutPlan(s.tile))
        XCTAssertEqual(s.left,900)
        XCTAssertTrue(other.timer.running)
    }

    @MainActor func testB01B03OneTimerAcrossPauseAndResume() async throws {
        let s=Scenario(),card=s.tile
        s.busy(45)
        let frame=card.size,initial=s.plan
        XCTAssertTrue(s.start())
        let id=try XCTUnwrap(card.timer.runID)
        s.advance(600)
        s.update()
        let run=try XCTUnwrap(card.gapRun)
        XCTAssertEqual(s.saved/run.target,0.4,accuracy:0.0001)
        XCTAssertEqual(s.left,900)
        XCTAssertEqual(card.size,frame)
        XCTAssertEqual(card.inkDesign,.gap)
        XCTAssertFalse(s.desk.gapConflict(card))
        XCTAssertEqual(s.desk.gapPlan(for:card,at:s.now,origin:run.origin(at:s.now,fallback:s.now)).busy,initial.busy)
        XCTAssertTrue(s.desk.pauseGap(card))
        s.advance(120)
        XCTAssertEqual(s.left,900)
        XCTAssertTrue(s.desk.resumeGap(card,at:s.now))
        XCTAssertEqual(s.now+s.left,s.time.base+27*60)
        s.advance(900);s.update()
        XCTAssertEqual(card.timer.runID,id)
        XCTAssertEqual(s.saved,1500)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
        XCTAssertEqual(s.desk.focus.archive.sessions[id]?.spans.count,2)
    }

    @MainActor func testB02FiveMinuteThresholdAndExplicitShorterOffer() async throws {
        let s=Scenario()
        s.busy(7)
        XCTAssertTrue(s.plan.canStart(5))
        XCTAssertFalse(s.plan.canStart(4))
        s.advance(1)
        XCTAssertFalse(s.start(5))
        XCTAssertTrue(GapPlan(at:s.now,events:[]).canStart(150))
        XCTAssertFalse(GapPlan(at:s.now,events:[]).canStart(151))
        let a=Scenario()
        a.busy(28)
        XCTAssertTrue(a.start())
        a.advance(600)
        XCTAssertTrue(a.desk.pauseGap(a.tile))
        a.advance(120)
        XCTAssertEqual(a.plan.resume(a.left),.shorter(14))
        XCTAssertFalse(a.desk.resumeGap(a.tile,at:a.now))
        XCTAssertEqual(a.left,900)
        XCTAssertTrue(a.desk.resumeGap(a.tile,acceptingMinutes:14,at:a.now))
        XCTAssertEqual(a.left,840)
        XCTAssertEqual(a.tile.gapRun?.target,1440)
        a.advance(840);a.update()
        XCTAssertEqual(a.saved,1440)
        XCTAssertEqual(a.desk.focus.archive.completedCount,1)
    }

    /// The shorter time that was accepted counts, not the one from the start. A correction in the history
    /// gave the difference back, and the session ran past its end.
    @MainActor func testACorrectionKeepsTheShorterTimeThatWasAccepted() throws {
        let s=Scenario(),focus=s.desk.focus
        s.busy(28)
        XCTAssertTrue(s.start())
        let id=try XCTUnwrap(s.tile.timer.runID)
        s.advance(600)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(120)
        XCTAssertTrue(s.desk.resumeGap(s.tile,acceptingMinutes:14,at:s.now))
        XCTAssertEqual(s.tile.sessionTarget,1440)
        XCTAssertEqual(s.desk.widgetFeed(at:s.now).session?.total,1440,"The bar of the widget belongs to the same time")
        s.advance(300)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        XCTAssertTrue(focus.correct(id,label:InkDesign.gap.name,seconds:870))
        XCTAssertEqual(s.saved,870)
        XCTAssertEqual(s.left,570)
        s.advance(3600)
        XCTAssertEqual(focus.allowedSeconds(id),1439)
        XCTAssertFalse(focus.correct(id,label:InkDesign.gap.name,seconds:1440))
        XCTAssertTrue(focus.correct(id,label:InkDesign.gap.name,seconds:1439))
        XCTAssertEqual(s.left,1)
    }

    @MainActor func testB04LocalBusyEditRemoveUndoAndDSTAreExplicit() async throws {
        let s=Scenario(),zone=CampusClock.istanbul.timeZone
        var agenda=CampusAgenda()
        XCTAssertFalse(agenda.setBusy(from:s.now,to:s.now,zone:zone,editing:nil))
        XCTAssertTrue(agenda.setBusy(from:s.now+27*60,to:s.now+55*60,zone:zone,editing:nil))
        let original=try XCTUnwrap(agenda.localBusyTimes.first)
        XCTAssertEqual(GapPlan(at:s.now,events:agenda.saved).capacity,25)
        XCTAssertTrue(agenda.setBusy(from:s.now+18*60,to:s.now+55*60,zone:zone,editing:original))
        let current=try XCTUnwrap(agenda.localBusyTimes.first)
        XCTAssertFalse(agenda.removeBusy(original))
        XCTAssertTrue(agenda.removeBusy(current))
        XCTAssertTrue(agenda.undoBusyRemoval(current))
        XCTAssertFalse(agenda.undoBusyRemoval(current))
        XCTAssertEqual(agenda.saved,[current])
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Berlin"))
        let spring=try XCTUnwrap(calendar.date(from:.init(year:2026,month:3,day:29)))
        let fall=try XCTUnwrap(calendar.date(from:.init(year:2026,month:10,day:25)))
        XCTAssertTrue(GapManualTime(day:spring,minute:135,calendar:calendar).choices.isEmpty)
        let repeated=GapManualTime(day:fall,minute:135,calendar:calendar).choices
        XCTAssertEqual(repeated.count,2)
        if repeated.count==2 {XCTAssertEqual(repeated[1].timeIntervalSince(repeated[0]),3600)}
    }

    @MainActor func testB05UnavailableDoesNotImplyFreeTime() async {
        let s=Scenario()
        s.tile.options["campusAgenda"]="{"
        XCTAssertEqual(s.plan.source,.unavailable)
        XCTAssertFalse(s.start())
        XCTAssertEqual(s.tile.options["campusAgenda"],"{")
        XCTAssertTrue(CampusSession.isPartial(count:2000))
        for source in [GapPlan.Source.unavailable,.loading] {
            let plan=GapPlan(at:s.now,events:[],source:source)
            XCTAssertFalse(plan.canStart(25))
            XCTAssertEqual(plan.resume(120),.unavailable)
        }
        let timeless=CampusEvent(title:"Test",kind:.homework,start:s.now,end:s.now+86400,allDay:true)
        XCTAssertTrue(GapPlan(at:s.now,events:[timeless]).canStart(25))
        var occupied=timeless
        occupied.kind = .meeting
        XCTAssertFalse(GapPlan(at:s.now,events:[occupied]).canStart(5))
    }

    @MainActor func testB06MissingSourceDoesNotEndOrMoveTheSession() async throws {
        let s=Scenario(),bus=s.shuttle()
        XCTAssertEqual(s.plan.capacity,18)
        XCTAssertTrue(s.start(18))
        let run=try XCTUnwrap(s.tile.timer.runID)
        s.advance(420)
        s.desk.board.current.remove(bus.id)
        XCTAssertTrue(s.desk.refreshGapDeparture(s.tile,at:s.now))
        XCTAssertNil(s.tile.gapRun?.departure)
        XCTAssertNil(s.tile.gapDeparture)
        XCTAssertEqual(s.tile.timer.runID,run)
        XCTAssertTrue(s.tile.timer.running)
        XCTAssertEqual(s.left,660)
        s.advance(660);s.update()
        XCTAssertEqual(s.saved,1080)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
        XCTAssertEqual(s.tile.inkDesign,.gap)
    }

    @MainActor func testAChosenShuttleOutOfReachIsNamedAndNeverPlannedAround() async throws {
        let s=Scenario(),bus=s.shuttle()
        let ride=try XCTUnwrap(s.tile.gapDeparture?.departure)
        s.advance(23*60)
        XCTAssertNil(s.plan.missed)
        XCTAssertNotNil(s.plan.limits.departure)
        s.advance(60)
        XCTAssertEqual(s.plan.missed,ride)
        XCTAssertNil(s.plan.limits.departure)
        XCTAssertNil(s.plan.slot)
        XCTAssertFalse(s.start(5))
        s.tile.gapDeparture=GapDeparture(card:bus.id,plan:bus.campusPlan,at:s.now)
        XCTAssertEqual(s.tile.gapDeparture?.departure,CampusClock.date(2026,12,28,15,42))
        XCTAssertNil(s.plan.missed)
        XCTAssertTrue(s.start(5))
    }

    @MainActor func testAPausedSessionKeepsItsPlanWhenTheShuttleSlipsAway() async throws {
        let s=Scenario()
        _=s.shuttle()
        XCTAssertTrue(s.start(18))
        s.advance(300)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(19*60)
        XCTAssertNil(s.plan.missed)
        XCTAssertNotNil(s.plan.limits.departure)
        XCTAssertNotNil(s.tile.gapRun)
    }

    @MainActor func testRetimedBusAndCancellationDoNotSelectTheFollowingDeparture() async throws {
        for delta in [-15,15] {
            let s=Scenario(),bus=s.shuttle()
            let original=try XCTUnwrap(s.tile.gapDeparture)
            XCTAssertTrue(s.start(18))
            s.advance(300)
            bus.campusPlan.custom[0].byDay=[2:[871+delta,942]]
            XCTAssertTrue(s.desk.refreshGapDeparture(s.tile,at:s.now))
            XCTAssertEqual(s.tile.gapRun?.departure?.leave,original.leave+Double(delta*60))
            XCTAssertEqual(s.left,780)
            bus.campusPlan.custom[0].byDay=[2:[942]]
            XCTAssertTrue(s.desk.refreshGapDeparture(s.tile,at:s.now))
            XCTAssertNil(s.tile.gapRun?.departure)
            XCTAssertEqual(s.left,780)
        }
    }

    @MainActor func testB11B12EndDecisionFreezesNetTimeAndCannotCompleteTwice() async throws {
        for save in [false,true] {
            let s=Scenario()
            s.busy(27)
            XCTAssertTrue(s.start())
            s.advance(1380)
            let request=try XCTUnwrap(s.desk.beginEndingGap(s.tile))
            XCTAssertEqual(request.elapsed,1380)
            XCTAssertEqual(s.desk.beginEndingGap(s.tile),request)
            s.advance(180);s.update()
            XCTAssertFalse(s.tile.timer.ringing)
            XCTAssertEqual(s.left,120)
            if save {
                XCTAssertTrue(s.desk.confirmEndGap(s.tile,request:request))
                XCTAssertFalse(s.desk.confirmEndGap(s.tile,request:request))
                XCTAssertEqual(s.desk.focus.archive.completedCount,1)
            } else {
                XCTAssertFalse(s.desk.cancelEndGap(s.tile,request:request))
                XCTAssertTrue(s.tile.timer.paused)
                XCTAssertEqual(s.left,120)
                XCTAssertTrue(s.desk.needsGapReview(s.tile,at:s.now))
            }
            XCTAssertEqual(s.saved,1380)
        }
    }

    @MainActor func testB13ExactSecondsMatterEvenForShortTails() async throws {
        for wait in [180,181] {
            let s=Scenario()
            s.busy(30)
            XCTAssertTrue(s.start())
            s.advance(1380)
            let request=try XCTUnwrap(s.desk.beginEndingGap(s.tile))
            s.advance(Double(wait))
            XCTAssertEqual(s.desk.cancelEndGap(s.tile,request:request),wait==180)
            XCTAssertEqual(s.tile.timer.running,wait==180)
            XCTAssertEqual(s.left,120)
        }
        let s=Scenario()
        XCTAssertEqual(GapPlan(at:s.now,events:[],explicitEnd:s.now+199).resume(200),.unavailable)
        XCTAssertEqual(GapPlan(at:s.now,events:[],explicitEnd:s.now+200).resume(200),.all)
    }

    @MainActor func testB14FirstBoundaryWinsAndTheDepartureWinsATie() async {
        let s=Scenario()
        s.busy(27)
        let event=s.tile.campusAgenda.saved
        for offset in [1200,1500,1600] {
            let plan=GapPlan(at:s.now,events:event,departure:s.now+Double(offset))
            XCTAssertEqual(plan.limits.end,s.now+Double(min(offset,1500)))
            XCTAssertEqual(plan.limits.reasons,offset==1200 ? [.departure]:offset==1500 ? [.departure,.calendar]:[.calendar])
        }
        s.busy(18)
        let calendar=GapPlan(at:s.now,events:s.tile.campusAgenda.saved,departure:s.now+1500)
        XCTAssertEqual(calendar.limits.end,s.now+960)
        XCTAssertEqual(calendar.limits.reasons,[.calendar])
    }

    @MainActor func testB15LongPauseAcrossMidnightRequiresExplicitReassessment() async throws {
        let s=Scenario(CampusClock.date(2026,12,28,23,44))
        XCTAssertTrue(s.start())
        let run=try XCTUnwrap(s.tile.timer.runID)
        s.advance(600)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(8400)
        XCTAssertFalse(s.desk.resumeGap(s.tile,at:s.now))
        XCTAssertTrue(s.desk.reassessGap(s.tile,at:s.now))
        XCTAssertTrue(s.tile.timer.paused)
        XCTAssertTrue(s.desk.resumeGap(s.tile,at:s.now))
        s.advance(900);s.update()
        XCTAssertEqual(s.desk.focus.day(s.time.base).values.reduce(0,+),600)
        XCTAssertEqual(s.desk.focus.day(s.now).values.reduce(0,+),900)
        XCTAssertEqual(s.tile.timer.runID,run)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
    }

    @MainActor func testB16NaturalEndWinsARaceAndDuplicateStartDoesNotRestart() async throws {
        let s=Scenario()
        XCTAssertTrue(s.start())
        let id=s.tile.timer.runID
        XCTAssertFalse(s.start())
        s.advance(1500)
        XCTAssertNil(s.desk.beginEndingGap(s.tile))
        XCTAssertNil(s.desk.beginEndingGap(s.tile))
        XCTAssertEqual(s.saved,1500)
        XCTAssertEqual(s.tile.timer.runID,id)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
        s.tile.acknowledge()
        XCTAssertTrue(s.desk.resetGap(s.tile))
        XCTAssertEqual(s.tile.timer.phase,.ready)
        XCTAssertNil(s.tile.gapRun)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
    }
}

extension GapWindowTests {
    @MainActor func testK03FreeTitleChangeDoesNotInterruptAProtectedDeparture() async throws {
        let s=Scenario()
        _=s.shuttle()
        s.busy(27)
        s.tile.campusAgenda.saved.append(CampusEvent(source:"example",title:"Announcement",
            start:s.now,end:s.now+3600,available:true))
        let plan=s.plan
        XCTAssertEqual(plan.capacity,18)
        s.tile.campusAgenda.saved[1].title="Updated"
        XCTAssertEqual(s.plan.signature,plan.signature)
        XCTAssertTrue(s.desk.startGap(s.tile,minutes:18,at:s.now,expected:plan))
        let run=try XCTUnwrap(s.tile.timer.runID)
        s.advance(420)
        s.tile.campusAgenda.saved[1].title="New title"
        s.update()
        XCTAssertEqual(s.left,660)
        XCTAssertTrue(s.tile.timer.running)
        s.advance(660)
        s.update()
        XCTAssertEqual(s.desk.focus.archive.sessions[run]?.seconds,1080)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
    }
}

extension GapWindowTests {
    @MainActor func testB21ConfirmationDelayDoesNotAddTimeOrShiftTheResult() async throws {
        let s=Scenario()
        XCTAssertTrue(s.start())
        let id=try XCTUnwrap(s.tile.timer.runID)
        s.advance(4)
        let request=try XCTUnwrap(s.desk.beginEndingGap(s.tile))
        let stop=s.now
        s.advance(70)
        XCTAssertTrue(s.desk.confirmEndGap(s.tile,request:request))
        XCTAssertFalse(s.desk.confirmEndGap(s.tile,request:request))
        let row=try XCTUnwrap(s.desk.focus.archive.sessions[id])
        let result=try XCTUnwrap(GapOutcome(entry:row,run:s.tile.gapRun))
        XCTAssertEqual(result.seconds,4)
        XCTAssertEqual(result.ended,stop)
        XCTAssertEqual(result.selectedEnd,s.time.base+1500)
        XCTAssertEqual(result.title,orbitText("4 sn odak","4 sec focus"))
        XCTAssertEqual(result.goalLabel,orbitText("Hedef 25 dk","Goal 25 min"))
        XCTAssertEqual(GapOutcome(entry:row,run:nil)?.goalLabel,"")
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
        // A detached Desktop has not confirmed a write.
        XCTAssertFalse(s.desk.gapSaveSettled)
        XCTAssertEqual(s.tile.timer.runID,id)
        XCTAssertEqual(s.tile.inkDesign,.gap)
    }

    @MainActor func testB22ZeroAndFractionalSecondsInTheArchive() async throws {
        let samples:[(Double,String)]=[(0,""),(0.4,orbitText("<1 sn","<1 sec")),
            (1,orbitText("1 sn","1 sec")),(59.99,orbitText("59 sn","59 sec")),
            (60,orbitText("1 dk","1 min")),(61,orbitText("1 dk","1 min"))]
        for (elapsed,value) in samples {
            let s=Scenario()
            XCTAssertTrue(s.start())
            let id=try XCTUnwrap(s.tile.timer.runID)
            s.advance(elapsed)
            let request=try XCTUnwrap(s.desk.beginEndingGap(s.tile))
            let confirm=elapsed==0 ? orbitText("Bitir","End"):orbitText(value+" kaydet","Save "+value)
            XCTAssertEqual(GapOutcome.confirm(request.elapsed),confirm)
            XCTAssertTrue(s.desk.confirmEndGap(s.tile,request:request))
            let archive=s.desk.focus.archive
            XCTAssertTrue(archive.validForStorage)
            if elapsed==0 {
                XCTAssertNil(archive.sessions[id])
                XCTAssertEqual(archive.completedCount,0)
                XCTAssertNil(s.tile.timer.runID)
                XCTAssertNil(s.tile.gapRun)
                XCTAssertEqual(s.tile.timer.phase,.ready)
                continue
            }
            let restored=try JSONDecoder().decode(FocusArchive.self,from:JSONEncoder().encode(archive))
            let row=try XCTUnwrap(restored.sessions[id])
            let result=try XCTUnwrap(GapOutcome(entry:row,run:s.tile.gapRun))
            XCTAssertEqual(result.seconds,elapsed,accuracy:0.00001)
            XCTAssertEqual(result.title,value+orbitText(" odak"," focus"))
            if elapsed==61 {
                XCTAssertTrue(result.details(twelveHour:false).joined().contains(orbitText("1 dk 1 sn","1 min 1 sec")))
            }
        }
    }

    @MainActor func testB23OnlyNetIntervalsCountAndRoundOnce() async throws {
        let s=Scenario()
        XCTAssertTrue(s.start())
        s.advance(2.6)
        XCTAssertTrue(s.desk.pauseGap(s.tile))
        s.advance(65)
        XCTAssertTrue(s.desk.resumeGap(s.tile,at:s.now))
        s.advance(1.6)
        let request=try XCTUnwrap(s.desk.beginEndingGap(s.tile))
        XCTAssertTrue(s.desk.confirmEndGap(s.tile,request:request))
        let row=try XCTUnwrap(s.desk.focus.gapEntry(s.tile))
        let result=try XCTUnwrap(GapOutcome(entry:row,run:s.tile.gapRun))
        XCTAssertEqual(result.seconds,4.2,accuracy:0.00001)
        XCTAssertEqual(result.title,orbitText("4 sn odak","4 sec focus"))
        XCTAssertEqual(result.intervals.count,2)
        XCTAssertEqual(result.intervals.last?.start,result.intervals.first.map{$0.end+65})
        XCTAssertEqual(result.details(twelveHour:false).count,3)
        XCTAssertEqual(result.selectedEnd.timeIntervalSince(s.time.base),1565,accuracy:0.00001)
    }

    @MainActor func testB24NaturalCompletionAndAcceptedGoalAreDistinct() async throws {
        let s=Scenario()
        XCTAssertTrue(s.start())
        s.advance(1500)
        XCTAssertNil(s.desk.beginEndingGap(s.tile))
        let completed=try XCTUnwrap(s.desk.focus.gapEntry(s.tile))
        let natural=try XCTUnwrap(GapOutcome(entry:completed,run:s.tile.gapRun))
        XCTAssertEqual(natural.title,orbitText("25 dk tamamlandı","25 min complete"))
        XCTAssertFalse(natural.early)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)

        let a=Scenario()
        a.busy(28)
        XCTAssertTrue(a.start())
        a.advance(600)
        XCTAssertTrue(a.desk.pauseGap(a.tile))
        a.advance(120)
        XCTAssertTrue(a.desk.resumeGap(a.tile,acceptingMinutes:14,at:a.now))
        a.advance(4)
        let request=try XCTUnwrap(a.desk.beginEndingGap(a.tile))
        XCTAssertTrue(a.desk.confirmEndGap(a.tile,request:request))
        let row=try XCTUnwrap(a.desk.focus.gapEntry(a.tile))
        let shortened=try XCTUnwrap(GapOutcome(entry:row,run:a.tile.gapRun))
        XCTAssertEqual(shortened.goal,1440)
        XCTAssertEqual(shortened.title,orbitText("10 dk odak","10 min focus"))
        XCTAssertEqual(shortened.goalLabel,orbitText("Hedef 24 dk","Goal 24 min"))
    }

    @MainActor func testB25KeyboardRingIsOnlyForTheReadyHandle() {
        var view=OrbitGapRibbon(state:.ready,selection:0..<1500,now:0,phase:0.07)
        XCTAssertFalse(view.showsKeyboardFocus)
        view.focused=true
        XCTAssertTrue(view.showsKeyboardFocus)
        view.pressed=true
        XCTAssertFalse(view.showsKeyboardFocus)
        view.pressed=false
        view.state = .playing
        XCTAssertFalse(view.showsKeyboardFocus)
        XCTAssertEqual(OrbitGapRibbon.x(1500),29.16666667,accuracy:0.000001)
        XCTAssertEqual(OrbitGapRibbon.x(4),0.07777778,accuracy:0.000001)
        XCTAssertEqual(OrbitGapRibbon.offsets,[0,3600,7200,10800,14400])
    }
}
