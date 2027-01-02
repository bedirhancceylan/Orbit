import XCTest
@testable import Desk

final class NightDatesTests: XCTestCase {
    private func model(_ stamp: String, zone: String = "UTC", english: Bool = false,
                       options: [String:String] = [:]) throws -> PersonalDateModel {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: stamp))
        return PersonalDateModel(date: date, preview: false,
                                 options: options.merging(["pZone": zone]) { _, value in value },
                                 english: english)
    }

    func testTurkishGallerySampleAndMondayFirstColumns() {
        let date = PersonalDateModel(date: .distantPast, preview: true, options: [:], english: false)
        XCTAssertEqual(date.weekDay, "Pazartesi")
        XCTAssertEqual(date.shortDate, "28 Ara")
        XCTAssertEqual(date.title, "Aralık 2026")
        XCTAssertEqual(date.targetDay, "1 Oca 2027")
        XCTAssertEqual(date.heading, "Yılbaşı")
        XCTAssertEqual(date.columns, ["Pzt","Sal","Çar","Per","Cum","Cmt","Paz"])
        XCTAssertEqual(date.percentage, "%39")
        XCTAssertEqual(date.dayLeft, "14 sa 40 dk kaldı")
        XCTAssertEqual(date.todayInMonth, 28)
        XCTAssertNotEqual(date.sun, date.progress)
    }

    func testEnglishGallerySampleAndMondayFirstColumns() {
        let date = PersonalDateModel(date: .distantFuture, preview: true, options: [:], english: true)
        XCTAssertEqual(date.weekDay, "Monday")
        XCTAssertEqual(date.shortDate, "Dec 28")
        XCTAssertEqual(date.title, "December 2026")
        XCTAssertEqual(date.targetDay, "Jan 1, 2027")
        XCTAssertEqual(date.heading, "New Year")
        XCTAssertEqual(date.columns, ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"])
        XCTAssertEqual(date.percentage, "39%")
        XCTAssertEqual(date.dayLeft, "14 h 40 min left")
    }

    func testNoonAndMidnightInSameZone() throws {
        for english in [true, false] {
            let noon = try model("2026-12-31T09:00:00Z", zone: "Europe/Istanbul",
                                 english: english, options: ["12h":"1"])
            XCTAssertEqual(noon.digital, "12:00")
            XCTAssertEqual(noon.meridiem, english ? "PM" : "ÖS")
            XCTAssertEqual(noon.elapsedDay, english ? "50% of the day has passed" : "Günün %50’si geçti")
            XCTAssertEqual(noon.percentage, english ? "50%" : "%50")
            XCTAssertEqual(noon.dayLeft, english ? "12 h 0 min left" : "12 sa 0 dk kaldı")
            let last = try model("2026-12-31T20:59:00Z", zone: "Europe/Istanbul", english: english)
            XCTAssertEqual(last.day, 31)
            XCTAssertEqual(last.percentage, english ? "99%" : "%99")
            XCTAssertEqual(last.dayLeft, english ? "0 h 1 min left" : "0 sa 1 dk kaldı")
            let midnight = try model("2026-12-31T21:00:00Z", zone: "Europe/Istanbul",
                                     english: english, options: ["12h":"1"])
            XCTAssertEqual(midnight.digital, "12:00")
            XCTAssertEqual(midnight.meridiem, english ? "AM" : "ÖÖ")
            XCTAssertEqual(midnight.day, 1)
            XCTAssertEqual(midnight.percentage, english ? "0%" : "%0")
            XCTAssertEqual(midnight.dayLeft, english ? "24 h 0 min left" : "24 sa 0 dk kaldı")
        }
    }

    func testOrdinaryDayAndExactMidpointAcrossDaylightSaving() throws {
        let early = try model("2026-12-30T06:00:00Z")
        let late = try model("2026-12-30T18:00:00Z")
        XCTAssertEqual(early.elapsedDay, "Günün %25’i geçti")
        XCTAssertEqual(early.remainingText, "18 saat kaldı")
        XCTAssertEqual(late.elapsedDay, "Günün %75’i geçti")
        XCTAssertEqual(late.remainingText, "6 saat kaldı")
        let spring = try model("2026-03-08T16:30:00Z", zone: "America/New_York")
        let fall = try model("2026-11-01T16:30:00Z", zone: "America/New_York")
        for day in [spring, fall] {
            XCTAssertEqual(day.progress, 0.5, accuracy: 0.00001)
            XCTAssertEqual(day.elapsedDay, "Günün %50’si geçti")
        }
    }

    func testDaylightSavingDoesNotAssumeTwentyFourHours() throws {
        let spring = try model("2026-03-08T16:00:00Z", zone: "America/New_York")
        XCTAssertEqual(spring.midnight.duration, 23*3600)
        XCTAssertEqual(spring.progress, 11.0/23, accuracy: 0.00001)
        XCTAssertEqual(spring.percentage, "%48")
        XCTAssertEqual(spring.dayLeft, "12 sa 0 dk kaldı")
        let fall = try model("2026-11-01T17:00:00Z", zone: "America/New_York")
        XCTAssertEqual(fall.midnight.duration, 25*3600)
        XCTAssertEqual(fall.progress, 13.0/25, accuracy: 0.00001)
        XCTAssertEqual(fall.percentage, "%52")
        XCTAssertEqual(fall.dayLeft, "12 sa 0 dk kaldı")
    }

    func testPreviewNeverFallsBackToWallClockWithOptions() {
        let date = PersonalDateModel(date: .distantFuture, preview: true,
                                     options: ["pZone":"Europe/Istanbul","12h":"1"], english: false)
        XCTAssertEqual(date.date, PersonalSamples.now)
        XCTAssertEqual(date.digital, "12:20")
        XCTAssertEqual(date.meridiem, "ÖS")
        XCTAssertEqual(date.percentage, "%51")
        XCTAssertEqual(date.arcSymbol, "clock.fill")
    }

    func testCalendarHasValidFirstAndLastDaysAcrossSixRows() throws {
        let august = try model("2026-08-17T09:00:00Z")
        XCTAssertEqual(august.firstColumn, 5)
        XCTAssertEqual(august.days, 31)
        XCTAssertEqual((august.days + august.firstColumn - 1)/7, 5)
        for day in 1...31 {
            let value = try XCTUnwrap(august.monthDay(day))
            XCTAssertEqual(august.calendar.component(.day, from: value), day)
            XCTAssertEqual(august.calendar.component(.month, from: value), 8)
        }
        XCTAssertNil(august.monthDay(0))
        XCTAssertNil(august.monthDay(32))
        let other = try model("2026-08-17T09:00:00Z",
                              options: ["pSelection":String(PersonalSamples.now.timeIntervalSince1970)])
        XCTAssertNil(other.todayInMonth)
        XCTAssertEqual(other.title, "Aralık 2026")
    }

    /// A look into another month ends with the day. The card is a calendar of today.
    func testAChosenDayCountsForOneDayAndKeepsItsNumberInEveryZone() throws {
        let morning = try model("2027-01-02T09:00:00Z", zone: "Europe/Istanbul")
        var options = ["pZone": "Europe/Istanbul"]
        func read(_ stamp: String, zone: String = "Europe/Istanbul") throws -> PersonalDateModel { try model(stamp, zone: zone, options: options.merging(["pZone": zone]) { $1 }) }
        let chosen = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-31T21:00:00Z"))
        PersonalMonthChoice.write(chosen, &options, today: morning.date, calendar: morning.calendar)
        XCTAssertEqual(options["pSelection"], "2027-01-01")
        XCTAssertEqual(try read("2027-01-02T20:59:00Z").selectedDay, 1)
        XCTAssertEqual(try read("2027-01-02T12:00:00Z", zone: "America/New_York").selectedDay, 1, "The instant would name the last day of December there")
        XCTAssertEqual(try read("2027-01-02T12:00:00Z", zone: "America/New_York").title, "Ocak 2027")
        let next = try read("2027-01-02T21:00:00Z")
        XCTAssertEqual(next.selectedDay, 3)
        XCTAssertEqual(next.todayInMonth, 3)
        // Another month for the rest of the day, and back.
        let summer = try XCTUnwrap(morning.calendar.date(byAdding: .month, value: 7, to: morning.date))
        PersonalMonthChoice.write(summer, &options, today: morning.date, calendar: morning.calendar)
        XCTAssertEqual(try read("2027-01-02T12:00:00Z").title, "Ağustos 2027")
        XCTAssertNil(try read("2027-01-02T12:00:00Z").todayInMonth)
        XCTAssertEqual(try read("2027-02-02T12:00:00Z").title, "Şubat 2027")
        PersonalMonthChoice.write(morning.date, &options, today: morning.date, calendar: morning.calendar)
        XCTAssertEqual(options, ["pZone": "Europe/Istanbul"], "Today is no choice, the card goes on with the next day")
    }

    func testAnOldChoiceCountsForTheDayOnWhichItIsFound() throws {
        let now = try model("2027-01-02T09:00:00Z", zone: "Europe/Istanbul")
        var options = ["pSelection": "1785531600.0"]
        func title(_ stamp: String) throws -> String { try model(stamp, zone: "Europe/Istanbul", options: options).title }
        XCTAssertEqual(try title("2027-01-02T09:00:00Z"), "Ağustos 2026")
        XCTAssertTrue(PersonalMonthChoice.renew(&options, today: now.date, calendar: now.calendar))
        XCTAssertEqual(options["pSelection"], "2026-08-01")
        XCTAssertFalse(PersonalMonthChoice.renew(&options, today: now.date, calendar: now.calendar))
        XCTAssertEqual(try title("2027-01-02T09:00:00Z"), "Ağustos 2026")
        XCTAssertEqual(try title("2027-01-03T09:00:00Z"), "Ocak 2027")
        for damaged in ["", "2026-13-40", "2026-8-1", "99999999999999999999-1-1", "nan", "a-b-c"] {
            var broken = ["pSelection": damaged]
            XCTAssertEqual(try model("2027-01-02T09:00:00Z", options: broken).selectedDay, 2, damaged)
            XCTAssertTrue(PersonalMonthChoice.renew(&broken, today: now.date, calendar: now.calendar))
            XCTAssertEqual(broken, [:], damaged)
        }
    }

    func testCountdownNamesAndPastTargets() throws {
        let target = String(PersonalSamples.target.timeIntervalSince1970)
        let reset = try model("2027-01-01T00:00:01Z", options: ["pTarget":target,"pHeading":"New Year"])
        XCTAssertEqual(reset.heading, "New Year")
        XCTAssertEqual(reset.remaining, [0,0,0,0])
        let custom = try model("2026-12-01T00:00:00Z", options: ["pTarget":target,"pHeading":"Launch"])
        XCTAssertEqual(custom.heading, "Launch")
        XCTAssertEqual(custom.remaining, [31,0,0,0])
    }
}
