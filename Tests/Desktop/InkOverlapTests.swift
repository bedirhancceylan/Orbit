import XCTest
@testable import Desk

final class InkOverlapTests: XCTestCase {
    private func utc(_ stamp: String) -> Date {
        ISO8601DateFormatter().date(from: stamp + "Z")!
    }
    private func pair(_ a: String, _ b: String, _ times: [Int] = [540,1080,540,1080]) -> OverlapPair {
        OverlapPair(["overlap.a":a, "overlap.b":b, "overlap.a.from":String(times[0]),
                     "overlap.a.until":String(times[1]), "overlap.b.from":String(times[2]),
                     "overlap.b.until":String(times[3])])
    }

    func testScheduleValidationAndOvernightShifts() throws {
        XCTAssertNil(OverlapHours(30,30))
        XCTAssertNil(OverlapHours(-1,120))
        XCTAssertNil(OverlapHours(100,1440))
        for bad in ["", "24:00", "9:2", "09:60", "3:00:00", "-1:15", "١:٠٠"] {
            XCTAssertNil(OverlapHours.parse(bad))
        }
        XCTAssertEqual(OverlapHours.parse("9:30"),570)
        let night = try XCTUnwrap(OverlapHours(1320,360))
        XCTAssertTrue(night.active(1320))
        XCTAssertTrue(night.active(0))
        XCTAssertFalse(night.active(360))
        let dates = pair("Europe/London", "UTC", [1320,360,1260,300])
        let day = OverlapDay(pair: dates, at: utc("2026-12-29T12:00:00"))
        XCTAssertEqual(day.slots,[0..<300,1320..<1440])
        XCTAssertEqual(day.total,420)
        XCTAssertEqual(day.suggestion(after:day.instant(1)), day.instant(1320))
        XCTAssertEqual(day.suggestion(after:day.instant(1320)), day.instant(0))
        XCTAssertEqual(day.selected(-0.1), day.bounds.start)
        XCTAssertEqual(day.selected(1.2), day.bounds.end-60)
        XCTAssertEqual(day.selected(.nan), day.bounds.start)
        XCTAssertFalse(day.contains(day.bounds.end))
    }

    func testDateBoundaryFractionalOffsetsAndClipboardText() {
        let instant = utc("2026-12-31T10:30:00")
        let cities = pair("Pacific/Kiritimati","Pacific/Pago_Pago")
        XCTAssertEqual(cities.left.time(instant),"00:30")
        XCTAssertEqual(cities.right.time(instant),"23:30")
        XCTAssertEqual(cities.relativeDay(instant),-2)
        let copied = cities.copied(instant)
        XCTAssertTrue(copied.contains("2027") && copied.contains("2026"))
        XCTAssertTrue(copied.contains("UTC+14:00") && copied.contains("UTC−11:00"))
        let other = pair("Asia/Kathmandu","Asia/Kolkata")
        XCTAssertEqual(other.left.time(instant),"16:15")
        XCTAssertEqual(other.right.time(instant),"16:00")
        XCTAssertEqual(OverlapDay(pair:other,at:instant).total,525)
    }

    func testSpringGapAndRepeatedHourInEitherCity() {
        let spring = utc("2026-03-08T12:00:00")
        let autumn = utc("2026-11-01T12:00:00")
        let cities = pair("America/New_York","UTC",[60,240,0,1439])
        let shorter = OverlapDay(pair:cities,at:spring)
        let longer = OverlapDay(pair:cities,at:autumn)
        XCTAssertEqual(shorter.minutes.count,1380)
        XCTAssertEqual(shorter.total,120)
        XCTAssertEqual(longer.minutes.count,1500)
        XCTAssertEqual(longer.total,240)
        XCTAssertEqual(cities.left.time(shorter.instant(119)),"01:59")
        XCTAssertEqual(cities.left.time(shorter.instant(120)),"03:00")
        XCTAssertEqual(cities.left.time(longer.instant(90)),"01:30")
        XCTAssertEqual(cities.left.time(longer.instant(150)),"01:30")
        XCTAssertNotEqual(cities.copied(longer.instant(90)),cities.copied(longer.instant(150)))
        let reversed = pair("UTC","America/New_York",[0,1439,60,240])
        XCTAssertEqual(OverlapDay(pair:reversed,at:spring).total,120)
        XCTAssertEqual(OverlapDay(pair:reversed,at:autumn).total,240)
    }

    func testHalfHourDSTAndNoSharedWindow() {
        let zones = pair("Australia/Lord_Howe","UTC")
        XCTAssertEqual(OverlapDay(pair:zones,at:utc("2026-04-05T01:00:00")).minutes.count,1470)
        XCTAssertEqual(OverlapDay(pair:zones,at:utc("2026-10-04T01:00:00")).minutes.count,1410)
        let empty = OverlapDay(pair:pair("Europe/London","UTC",[540,600,600,660]),at:utc("2026-12-01T00:00:00"))
        XCTAssertNil(empty.suggestion(after:empty.bounds.start))
        XCTAssertEqual(empty.total,0)
    }

    /// The hours below the ribbon belong to the first city, also on a day of 23 or 25 hours.
    func testTheRibbonNamesEveryHourOnce() {
        let usual = OverlapDay(pair:pair("Europe/Istanbul","Europe/London"),at:utc("2026-12-29T12:00:00"))
        XCTAssertEqual(usual.marks(0..<1440,every:360),[0,360,720,1080])
        XCTAssertEqual(usual.marks(1000..<1120,every:30).map {usual.minutes[$0].a},[1020,1050,1080,1110])
        let longer = OverlapDay(pair:pair("America/New_York","UTC"),at:utc("2026-11-01T12:00:00"))
        XCTAssertEqual(longer.minutes.count,1500)
        XCTAssertEqual(longer.marks(0..<1500,every:360),[0,420,780,1140])
        XCTAssertEqual(longer.marks(0..<1500,every:60).count,24,"One o’clock comes twice and is named once")
        let shorter = OverlapDay(pair:pair("America/New_York","UTC"),at:utc("2026-03-08T12:00:00"))
        XCTAssertEqual(shorter.marks(0..<1380,every:360),[0,300,660,1020])
    }

    /// A date only stands at a city whose day is not the one between the arrows.
    @MainActor func testADateIsNotSaidTwice() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = false
        let cities = pair("Europe/Istanbul","Asia/Tokyo"), noon = utc("2026-12-29T09:00:00"), late = utc("2026-12-29T20:30:00")
        let shown = cities.left.dayName(noon)
        XCTAssertNil(cities.left.note(noon,noon,shown:shown))
        XCTAssertNil(cities.right.note(noon,noon+1800,shown:shown))
        XCTAssertEqual(cities.right.note(late,late,shown:shown),"30 Ara")
        XCTAssertEqual(cities.left.note(late,late+1800,shown:shown),"29 Ara–30 Ara")
    }

    /// Half past one comes twice in New York, and in Honolulu it is still the day before.
    @MainActor func testAnHourThatComesTwiceOnAnotherDaySaysBoth() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = false
        let cities = pair("Pacific/Honolulu","America/New_York"), first = utc("2026-11-01T05:30:00")
        func words(_ date:Date)->[String?] {
            let remarks = cities.right.remarks(date,shown:cities.left.dayName(date))
            return [remarks.day,remarks.offset]
        }
        XCTAssertEqual(words(first),["1 Kas","UTC−04:00"])
        XCTAssertEqual(words(first+3600),["1 Kas","UTC−05:00"])
        XCTAssertEqual(words(first+3*3600),["1 Kas",nil])
        // On the same day only the offset is left to say.
        let near = pair("America/Chicago","America/New_York").right
        XCTAssertEqual(near.remarks(first,shown:"1 Kas").offset,"UTC−04:00")
        XCTAssertNil(near.remarks(first,shown:"1 Kas").day)
    }

    func testNavigationSelectionReturnToNowAndSwap() {
        let instant = utc("2026-03-07T18:11:00")
        var cursor = OverlapCursor(pair:pair("America/New_York","Europe/London"),date:instant)
        cursor.advance(1)
        XCTAssertFalse(cursor.live)
        XCTAssertEqual(cursor.date,instant+23*3600)
        XCTAssertEqual(cursor.day.pair.left.time(cursor.date),"13:11")
        let selected = cursor.day.selected(0.5)
        cursor.select(selected)
        cursor.refresh(instant)
        XCTAssertEqual(cursor.date,selected)
        cursor.update(pair("Europe/London","America/New_York"))
        XCTAssertEqual(cursor.date,selected)
        XCTAssertEqual(cursor.day.minutes.count,1440)
        cursor.select(instant,live:true)
        cursor.refresh(instant+60)
        XCTAssertTrue(cursor.live)
        XCTAssertEqual(cursor.date,instant+60)
    }

    @MainActor func testCatalogClassicIsolationPersistenceAndSearch() throws {
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let regular = desk.draft(.clock)
        XCTAssertNil(regular.inkDesign)
        regular.options[InkDesign.key] = "1"
        XCTAssertNil(regular.inkDesign)
        let card = InkDesign.overlap.draft(desk)
        XCTAssertEqual(card.panel,.clock)
        XCTAssertEqual(card.inkDesign,.overlap)
        XCTAssertEqual(card.size,CGSize(width:320,height:168))
        XCTAssertEqual(card.options["orbitMode"],"overlap")
        let initial = card.options
        let p = pair("Asia/Tokyo","Australia/Sydney",[510,990,630,1170])
        card.options = p.updating(initial)
        let reopened = Tile(card.record)
        XCTAssertEqual(reopened.inkDesign,.overlap)
        XCTAssertEqual(OverlapPair(reopened.options),p)
        XCTAssertTrue(desk.catalog("ortak saat",group:.time).contains(.ink(.overlap)))
        XCTAssertTrue(desk.catalog("time overlap",group:.all).contains(.ink(.overlap)))
        XCTAssertTrue(OverlapCity.matches("istanbul",excluding:"UTC").contains("Europe/Istanbul"))
        XCTAssertFalse(OverlapCity.matches("",excluding:"Europe/Istanbul").contains("Europe/Istanbul"))
        XCTAssertEqual(OverlapPair(["overlap.a":"../bad","overlap.b":"Europe/Istanbul"]),OverlapPair())
        XCTAssertTrue(desk.items.isEmpty)
    }
}
