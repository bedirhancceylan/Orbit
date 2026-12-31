import XCTest
@testable import Desk

final class PersonalTests:XCTestCase {
    func testDecemberReference() {
        let model = PersonalDateModel(date:.distantFuture, preview:true, options:[:])
        XCTAssertEqual(model.title,"December 2026")
        XCTAssertEqual(model.digital,"09:20")
        XCTAssertEqual(model.clock.second,47)
        XCTAssertEqual(model.weekDay,"Monday")
        XCTAssertEqual(model.selectedDay,28)
        XCTAssertEqual(model.firstColumn,1)
        XCTAssertEqual(model.dayLeft,"14 h 40 min left")
        XCTAssertEqual(model.targetDay,"Jan 1, 2027")
        XCTAssertEqual(model.remaining,[3,14,39,13])
        XCTAssertNotEqual(model.progress,model.sun)
    }

    @MainActor func testDayAndClockCardsKeepTheChosenCity() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        for id in [PanelID.day, .clock] {
            let card = desk.draft(id)
            card.dayPlace.wrappedValue = "Asia/Shanghai#Beijing"
            XCTAssertEqual(card.options["pZone"], "Asia/Shanghai")
            let reopened = Tile(card.record)
            XCTAssertEqual(reopened.dayPlace.wrappedValue, "Asia/Shanghai#Beijing")
            let model = PersonalDateModel(date: PersonalSamples.target, preview: false, options: reopened.options)
            XCTAssertEqual(model.calendar.timeZone.identifier, "Asia/Shanghai")
            OrbitLanguage.english = false
            XCTAssertEqual(model.zoneLabel, "Pekin")
            OrbitLanguage.english = true
            XCTAssertEqual(model.zoneLabel, "Beijing")
            reopened.dayPlace.wrappedValue = ""
            XCTAssertNil(reopened.options["pZone"])
            XCTAssertNil(reopened.options["pCity"])
        }
    }

    func testClockDateRolloverAndEnd() {
        let current = PersonalSamples.target
        let model = PersonalDateModel(date:current, preview:false,options:["pZone":"America/New_York","12h":"1","pTarget":String(current.timeIntervalSince1970)])
        XCTAssertEqual(model.digital,"07:00")
        XCTAssertEqual(model.clock.hour,19)
        XCTAssertEqual(model.day,31)
        XCTAssertEqual(model.title,"December 2026")
        XCTAssertEqual(model.remaining,[0,0,0,0])
        let turkey = PersonalDateModel(date:current,preview:false,options:["pZone":"Europe/Istanbul"])
        XCTAssertEqual(turkey.day,1)
        XCTAssertEqual(turkey.title,"January 2027")
        XCTAssertEqual(turkey.digital,"03:00")
    }

    func testSixRowMonthAndDST() throws {
        let clock = ISO8601DateFormatter()
        let august = try XCTUnwrap(clock.date(from:"2026-08-17T09:00:00Z"))
        let model = PersonalDateModel(date:august,preview:false,options:["pZone":"UTC"])
        XCTAssertEqual(model.firstColumn,5)
        XCTAssertEqual(model.days,31)
        XCTAssertEqual((model.days+model.firstColumn-1)/7,5)
        let spring = try XCTUnwrap(clock.date(from:"2026-03-08T16:00:00Z"))
        let shorter = PersonalDateModel(date:spring,preview:false,options:["pZone":"America/New_York"])
        XCTAssertEqual(shorter.midnight.duration,23*3600)
        XCTAssertEqual(shorter.progress,11.0/23,accuracy:0.00001)
        XCTAssertEqual(shorter.dayLeft,"12 h 0 min left")
    }

    @MainActor func testFileAndVolumeState() throws {
        let one = Tile(PanelID.files.record(), preview:true)
        let two = Tile(PanelID.files.record(), preview:true)
        let location = URL(fileURLWithPath:"/no-io/fiction.pdf")
        let external = try XCTUnwrap(URL(string:"https://example.org/"))
        one.parkPersonal([location,location,external])
        XCTAssertEqual(one.personalPaths, [location.path])
        XCTAssertTrue(two.personalPaths.isEmpty)
        let persisted = Tile(one.record,preview:true)
        one.personalPaths = []
        XCTAssertEqual(persisted.personalPaths,[location.path])
        XCTAssertTrue(one.personalPaths.isEmpty)
        let a = Tile(PanelID.audio.record(), preview:true)
        let b = Tile(PanelID.audio.record(), preview:true)
        a.personalVolume.wrappedValue = 301
        XCTAssertEqual(a.personalVolume.wrappedValue,100)
        XCTAssertEqual(b.personalVolume.wrappedValue,62)
        a.personalVolume.wrappedValue = -12
        XCTAssertEqual(a.personalVolume.wrappedValue,0)
        XCTAssertFalse(PersonalClipboard.permitted(types:["org.nspasteboard.ConcealedType","public.utf8-plain-text"]))
        XCTAssertTrue(PersonalClipboard.permitted(types:["public.utf8-plain-text"]))
    }

    @MainActor func testQuotesAndBaseConversion() throws {
        let quotes = PersonalCurrency.conversions(PersonalSamples.rates, base:"USD")
        XCTAssertEqual(quotes.map(\.0),["EUR","GBP","CHF"])
        XCTAssertEqual(quotes[0].1,1/1.1389,accuracy:0.00001)
        let raw = Reading(headline:"1",sub:"EX  ·  USD  ·  -2,71%",symbol:"arrow.down.right",curve:[4,3,1])
        let snapshot = try XCTUnwrap(PersonalStock.reading(raw))
        XCTAssertEqual(snapshot.code,"EX")
        XCTAssertEqual(snapshot.price,1)
        XCTAssertEqual(snapshot.percent,-2.71,accuracy:0.0001)
        XCTAssertEqual(snapshot.samples.last ?? 0,0.09,accuracy:0.0001)
        XCTAssertTrue(snapshot.samples.allSatisfy { (0...1).contains($0) })
        XCTAssertNil(PersonalStock.reading(Reading(headline:"",sub:"",symbol:"")))
    }
}
