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
}
