import XCTest
@testable import Desk

final class ClockCoverageTests:XCTestCase {
    private func english(_ hour:Int,_ step:Int)->String {
        let hours=["TWELVE","ONE","TWO","THREE","FOUR","FIVE","SIX","SEVEN","EIGHT","NINE","TEN","ELEVEN"]
        let minute=min(step,12-step)
        let quantity=["","FIVE MINUTES","TEN MINUTES","QUARTER","TWENTY MINUTES","TWENTY FIVE MINUTES","HALF"][minute]
        if step==0 {return "IT IS "+hours[hour%12]+" O’CLOCK"}
        if step<=6 {return "IT IS "+quantity+" PAST "+hours[hour%12]}
        return "IT IS "+quantity+" TO "+hours[(hour+1)%12]
    }
    private func turkish(_ hour:Int,_ step:Int)->String {
        let base=["ON İKİ","BİR","İKİ","ÜÇ","DÖRT","BEŞ","ALTI","YEDİ","SEKİZ","DOKUZ","ON","ON BİR"]
        let h=hour%12
        if step==0 {return "SAAT "+base[h]}
        if step==6 {return h==0 ? "SAAT YARIM":"SAAT "+base[h]+" BUÇUK"}
        let minutes=["","BEŞ","ON","ÇEYREK","YİRMİ","YİRMİ BEŞ"][min(step,12-step)]
        if step<6 {
            let hours=["ON İKİYİ","BİRİ","İKİYİ","ÜÇÜ","DÖRDÜ","BEŞİ","ALTIYI","YEDİYİ","SEKİZİ","DOKUZU","ONU","ON BİRİ"]
            return hours[h]+" "+minutes+" GEÇİYOR"
        }
        let next=["BİRE","İKİYE","ÜÇE","DÖRDE","BEŞE","ALTIYA","YEDİYE","SEKİZE","DOKUZA","ONA","ON BİRE","ON İKİYE"]
        return next[h]+" "+minutes+" VAR"
    }
    @MainActor func testEveryCivilMinuteInBothLanguages() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let midnight=try XCTUnwrap(cal.date(from:.init(year:2026,month:12,day:29)))
        let tile=Tile(Record(kind:.clock),preview:true)
        let clock=ClockTile(tile:tile)
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish,region:Locale(identifier:"en_US"))
            for minute in 0..<1440 {
                let at=midnight+Double(minute)*60
                let h=minute/60,m=minute%60
                let words=WordReading(at:at,english:english,calendar:cal)
                XCTAssertEqual(words.remainder,m%5)
                XCTAssertEqual(words.phrase,english ? self.english(h,m/5):turkish(h,m/5))
                let local=english
                    ? String(format:"%d:%02d",(h+11)%12+1,m)+(h<12 ? " AM":" PM")
                    : String(format:"%02d:%02d",h,m)
                XCTAssertEqual(clock.time(at,zone:cal.timeZone),local)
                let day=ClockDayReading(date:at,calendar:cal)
                XCTAssertEqual(day.time,local)
                XCTAssertEqual(day.remaining,1440-minute)
                XCTAssertEqual(day.fraction,Double(minute)/1440,accuracy:1e-10)
                XCTAssertLessThan(day.roundedPercent,100)
            }
        }
    }

    func testInvalidSkyCityNeverInheritsCoordinates() throws {
        let original=["city":"Londra","title":"hello"]
        XCTAssertEqual(ClockPlace.resolve(original)?.zone.identifier,"Europe/London")
        XCTAssertNil(ClockPlace.resolve(["city":"unknown place"]))
        XCTAssertNil(ClockPlace.resolve(["city":"İstanbul","skyZone":"invalid","skyCoordinates":"41.01, 28.98"]))
        XCTAssertNil(ClockPlace.resolve(["city":"Londra","skyZone":"Europe/London","skyCoordinates":"199, 16"]))
        XCTAssertNil(ClockPlace.resolve(["skyZone":"Europe/London"]))
        let match=PlaceMatch(place:.init(name:"Tokyo",latitude:35.68,longitude:139.69),region:"Tokyo",zone:"Asia/Tokyo")
        let updated=try XCTUnwrap(ClockPlace.selecting(match,in:original))
        let location=try XCTUnwrap(ClockPlace.resolve(updated))
        XCTAssertEqual(location.lat,35.68)
        XCTAssertEqual(location.lon,139.69)
        XCTAssertEqual(location.zone.identifier,"Asia/Tokyo")
        XCTAssertEqual(updated["title"],"hello")
        XCTAssertEqual(original["city"],"Londra")
        let bad=PlaceMatch(place:.init(name:"Tokyo",latitude:.nan,longitude:139.69),region:"Tokyo",zone:"Asia/Tokyo")
        XCTAssertNil(ClockPlace.selecting(bad,in:original))
    }
    func testMotionFreezesWithoutCatchup() {
        let start=Date(timeIntervalSince1970:10_000)
        var motion=ClockStarMotion()
        let idle=motion.time(start)
        motion.setRunning(true,at:start)
        XCTAssertEqual(motion.time(start+1),idle+1)
        motion.setRunning(false,at:start+2)
        XCTAssertNil(motion.anchor)
        XCTAssertEqual(motion.time(start+20_000),idle+2)
        motion.setRunning(true,at:start+20_000)
        XCTAssertEqual(motion.time(start+20_001),idle+3)
    }
    func testBreakReminderMergesAndDoesNotReplayOnWake() throws {
        var queried=0
        func runningBreak()->Bool {queried+=1;return true}
        func cue(_ previous:Int?,_ elapsed:Int,_ active:Bool=true)->ClockBreakCue? {
            ClockBreakCue(previous:previous,elapsed:elapsed,eyes:60,stand:120,active:active,
                          soundEnabled:true,studyBreak:runningBreak())
        }
        XCTAssertNil(cue(nil,60))
        XCTAssertNil(cue(5,60))
        XCTAssertNil(cue(59,60,false))
        XCTAssertNil(cue(60,60))
        XCTAssertNil(cue(60,61))
        XCTAssertEqual(queried,0)
        let joined=try XCTUnwrap(cue(119,120))
        XCTAssertEqual(joined.reminder,.both)
        XCTAssertFalse(joined.sound)
        XCTAssertEqual(queried,1)
        let single=try XCTUnwrap(ClockBreakCue(previous:59,elapsed:60,eyes:60,stand:120,
                                             active:true,soundEnabled:true,studyBreak:false))
        XCTAssertEqual(single.reminder,.eye)
        XCTAssertTrue(single.sound)
        let quiet=try XCTUnwrap(ClockBreakCue(previous:89,elapsed:90,eyes:60,stand:90,
                                            active:true,soundEnabled:false,studyBreak:false))
        XCTAssertEqual(quiet.reminder,.stand)
        XCTAssertFalse(quiet.sound)
    }
    /// Runs the seconds of a session as the card does, with a sleep in between.
    private func session(_ options:inout [String:String],eyes:Int,stand:Int,seconds:ClosedRange<Int>,sleep:Range<Int>=0..<0,
                         answer:(Int,ClockBreakReminder,inout [String:String])->Bool)->[String] {
        var last:Int?,shown:ClockBreakReminder?,log=[String]()
        for second in seconds {
            if sleep.contains(second) {last=nil;continue}
            if let cue=ClockBreakCue(previous:last,elapsed:second,eyes:eyes,stand:stand,active:true,from:ClockBreakStart(options),snooze:ClockSnooze(options),
                                     shown:shown,soundEnabled:true,studyBreak:false) {
                shown=cue.reminder
                log.append("\(second) \(cue.reminder)"+(cue.sound ? "":" silent"))
            }
            last=second
            if let open=shown,answer(second,open,&options) {shown=nil}
        }
        return log
    }
    func testASnoozeReallyWaitsFiveMinutes() {
        var options=["eyes":"20"]
        // Put off after 10 seconds, taken when it comes back.
        let log=session(&options,eyes:1200,stand:3000,seconds:1...2800) {second,reminder,options in
            if second==1210 {ClockSnooze.postpone(reminder,at:second,&options);return true}
            if second==1520 {ClockBreakStart.take(reminder,at:second,&options);return true}
            return false
        }
        XCTAssertEqual(log,["1200 eye","1510 eye","2720 eye"],"The next 20 minutes start with the break")
        XCTAssertEqual(options,["eyes":"20","eyeFrom":"1520"])
        // An interval below five minutes must not end the wait early.
        let short=session(&options,eyes:60,stand:7200,seconds:1...400) {second,reminder,options in
            if second==60 {ClockSnooze.postpone(reminder,at:second,&options);return true}
            return false
        }
        XCTAssertEqual(short,["60 eye","360 eye"])
    }
    func testTheNextIntervalStartsWhenTheBreakWasTaken() {
        // Three minutes until somebody answers. Then it is twenty minutes to the next one, not seventeen.
        var options=[String:String]()
        let log=session(&options,eyes:1200,stand:3000,seconds:1...4400) {second,reminder,options in
            guard second%60==0,second>1200 else{return false}
            if [1380,3060].contains(second) {ClockBreakStart.take(reminder,at:second,&options);return true}
            return false
        }
        // The eyes come at 1200 and again 1200 after the answer. Nobody answers, so standing up joins them.
        XCTAssertEqual(log,["1200 eye","2580 eye","3000 both","4260 eye"])
        XCTAssertEqual(ClockBreakStart(options),ClockBreakStart(["eyeFrom":"3060","standFrom":"3060"]))
        // One kind does not move the other.
        options=[:]
        ClockBreakStart.take(.eye,at:1380,&options)
        let from=ClockBreakStart(options)
        XCTAssertEqual(ClockBreakWait(elapsed:1380,period:1200,from:from.eye,back:nil).left,1200)
        XCTAssertEqual(ClockBreakWait(elapsed:1380,period:3000,from:from.stand,back:nil).left,1620)
        // The same second cannot bring it a second time.
        XCTAssertNil(ClockBreakCue(previous:1379,elapsed:1380,eyes:1200,stand:3000,active:true,from:from,soundEnabled:true,studyBreak:false))
        // The card can still show the second before, and a clock that is set right by some seconds brings no second call.
        XCTAssertEqual(ClockBreakWait(elapsed:1379,period:1200,from:1380,back:nil).left,1200)
        XCTAssertNil(ClockBreakCue(previous:2399,elapsed:2400,eyes:1200,stand:3600,active:true,from:ClockBreakStart(["eyeFrom":"2403"]),
                                   soundEnabled:true,studyBreak:false))
        // A clock that was set back counts from the start, and nonsense is no beginning.
        XCTAssertEqual(ClockBreakWait(elapsed:60,period:1200,from:9000,back:nil).left,1140)
        XCTAssertEqual(ClockBreakStart(["eyeFrom":"nan","standFrom":"-4"]),ClockBreakStart())
    }
    func testAReminderCanBePutOffAgainAndAgain() {
        var options=[String:String]()
        let log=session(&options,eyes:1200,stand:7200,seconds:1...3500) {second,reminder,options in
            if second<2200 {ClockSnooze.postpone(reminder,at:second,&options);return true}
            ClockBreakStart.take(reminder,at:second,&options)
            return true
        }
        XCTAssertEqual(log,["1200 eye","1500 eye","1800 eye","2100 eye","2400 eye"])
        XCTAssertEqual(options,["eyeFrom":"2400"])
        // While it waits the card says how long.
        XCTAssertEqual(ClockBreakWait(elapsed:1640,period:1200,back:1800).left,160)
    }
    func testASnoozeSurvivesSleepAndComesOnceWithoutASound() {
        var options=[String:String]()
        let log=session(&options,eyes:1200,stand:3000,seconds:1...2300,sleep:1300..<2000) {second,reminder,options in
            if second==1200 {ClockSnooze.postpone(reminder,at:second,&options);return true}
            if second==2030 {ClockBreakStart.take(reminder,at:second,&options);return true}
            return false
        }
        XCTAssertEqual(log,["1200 eye","2000 eye silent"])
        // The regular boundary of a sleep is still not made up for.
        options=[:]
        XCTAssertEqual(session(&options,eyes:1200,stand:3000,seconds:1...1500,sleep:1100..<1300) {_,_,_ in false},[])
    }
    func testTwoBreaksAreKeptApartAndJoined() {
        // Both at once and put off together.
        var options=[String:String]()
        let joined=session(&options,eyes:600,stand:600,seconds:1...950) {second,reminder,options in
            if second==600 {ClockSnooze.postpone(reminder,at:second,&options);return true}
            return false
        }
        XCTAssertEqual(joined,["600 both","900 both"])
        // The other one comes due during the wait and is taken. The first still returns.
        options=[:]
        let apart=session(&options,eyes:1200,stand:1300,seconds:1...1600) {second,reminder,options in
            if second==1200 {ClockSnooze.postpone(reminder,at:second,&options);return true}
            if second==1310 {ClockBreakStart.take(reminder,at:second,&options);return true}
            return false
        }
        XCTAssertEqual(apart,["1200 eye","1300 stand","1500 eye"])
        // Nobody answers the first. The second joins it instead of being lost.
        options=[:]
        XCTAssertEqual(session(&options,eyes:1200,stand:1300,seconds:1...1600) {_,_,_ in false},["1200 eye","1300 both"])
    }
    func testASnoozeRestoresPausesAndResetsWithTheSession() {
        let start=Date(timeIntervalSince1970:1_800_000_000)
        var options=[String:String]()
        ClockRun(options).toggle(start,options:&options)
        ClockSnooze.postpone(.both,at:1200,&options)
        // The app starts again after the moment has passed.
        let late=ClockBreakCue(previous:nil,elapsed:ClockRun(options).seconds(start+1600),eyes:1200,stand:3000,active:true,
                               snooze:ClockSnooze(options),soundEnabled:true,studyBreak:false)
        XCTAssertEqual(late?.reminder,.both)
        XCTAssertEqual(late?.sound,false)
        // A paused session waits too.
        ClockRun(options).toggle(start+1260,options:&options)
        XCTAssertEqual(ClockBreakWait(elapsed:ClockRun(options).seconds(start+9000),period:1200,back:ClockSnooze(options).eye).left,240)
        // A clock that was set back must not hold the reminder for hours.
        XCTAssertTrue(ClockSnooze.due(1500,at:3))
        XCTAssertFalse(ClockSnooze.due(1500,at:1200))
        // The beginning of an interval belongs to the session like the rest of it.
        ClockBreakStart.take(.stand,at:1250,&options)
        XCTAssertEqual(options["standFrom"],"1250")
        XCTAssertNil(options["standSnooze"])
        ClockRun.reset(&options)
        XCTAssertEqual(options,[:])
        XCTAssertEqual(ClockSnooze(["eyeSnooze":"nan","standSnooze":"-4"]),ClockSnooze())
    }
    func testTheBreakThatComesFirstLeadsTheCard() {
        func wait(_ elapsed:Int,_ period:Int,_ back:Int?=nil)->ClockBreakWait {ClockBreakWait(elapsed:elapsed,period:period*60,back:back)}
        XCTAssertTrue(ClockBreakWait.eyeLeads(wait(0,20),wait(0,50)))
        XCTAssertFalse(ClockBreakWait.eyeLeads(wait(2700,20),wait(2700,50)),"15 minutes against 5")
        XCTAssertTrue(ClockBreakWait.eyeLeads(wait(0,50),wait(0,50)),"Both together")
        XCTAssertTrue(ClockBreakWait.eyeLeads(wait(2700,20,2760),wait(2700,50)),"What was put off comes before")
    }

    func testABreakRowSaysHowLongTheWaitReallyIs() {
        let plain=ClockBreakWait(elapsed:300,period:1200,back:nil)
        XCTAssertEqual(plain.left,900)
        XCTAssertEqual(plain.fraction,0.25)
        XCTAssertFalse(plain.snoozed)
        let snoozed=ClockBreakWait(elapsed:1275,period:1200,back:1500)
        XCTAssertEqual(snoozed.left,225)
        XCTAssertEqual(snoozed.fraction,0.25)
        XCTAssertTrue(snoozed.snoozed)
        XCTAssertEqual(ClockBreakWait(elapsed:1700,period:1200,back:1500).left,0)
    }
}
