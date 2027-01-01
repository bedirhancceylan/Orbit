import XCTest
@testable import Desk

/// Cities that are no names of the time zone database. The Windows tests
/// compare the list itself with the one over there.
final class ClockTownTests:XCTestCase {
    private var before=OrbitLanguage.snapshot
    override func setUp() {before=OrbitLanguage.snapshot}
    override func tearDown() {OrbitLanguage.snapshot=before}

    func testEveryCityHasAZoneThatEarlierVersionsKnow() {
        let lines=stride(from:1,to:ClockTowns.table.count,by:2).flatMap{ClockTowns.table[$0].split(separator:"|")}
        XCTAssertEqual(ClockTowns.table.count%2,0)
        XCTAssertEqual(ClockTowns.all.count,lines.count,"a zone is unknown here")
        XCTAssertGreaterThanOrEqual(lines.count,150)
        XCTAssertEqual(Set(ClockTowns.all.map(\.english)).count,lines.count)
        for town in ClockTowns.all {
            // An earlier version reads this name alone. If it did not know it, it would show another city.
            XCTAssertTrue(OverlapCity.identifiers.contains(town.zone),town.zone)
        }
    }

    func testEachNameFindsItsCityOnceAndFirst() {
        for english in [false,true] {
            OrbitLanguage.english=english
            let everything=OverlapCity.matches("",excluding:"")
            XCTAssertEqual(everything.first,"Europe/Istanbul")
            XCTAssertEqual(Set(everything).count,everything.count)
            let zones=Set(everything.filter{ClockTowns.town($0)==nil}.map(OverlapCity.label))
            for town in ClockTowns.all {
                XCTAssertFalse(zones.contains(town.name),"listed twice \(town.name)")
                XCTAssertEqual(OverlapCity.label(town.place),english ? town.english:town.turkish)
                let line=ClockTowns.table[ClockTowns.table.firstIndex(of:town.zone)!+1].split(separator:"|")
                    .first{$0.split(separator:"=").contains(Substring(town.english))}!
                for name in line.split(separator:"=") {
                    let found=OverlapCity.matches(" "+name.lowercased(),excluding:"")
                    XCTAssertEqual(found.first,town.place,"\(name) finds \(found)")
                    XCTAssertEqual(found.filter{$0==town.place}.count,1)
                }
            }
            XCTAssertEqual(OverlapCity.matches("istanbul",excluding:"").first,"Europe/Istanbul")
            XCTAssertFalse(OverlapCity.matches("istanbul",excluding:"").contains("Europe/Istanbul#Ankara"))
            XCTAssertEqual(OverlapCity.matches("Londra",excluding:"").first,"Europe/London")
            XCTAssertEqual(OverlapCity.matches("london",excluding:"").first,"Europe/London")
            XCTAssertEqual(OverlapCity.matches("ankaragücü",excluding:""),[])
        }
    }

    func testARemovedCityComesBackToItsPlace() {
        let before=["Europe/Istanbul","Europe/Istanbul#Ankara","Asia/Tokyo","Europe/London"]
        var options=[String:String]()
        ClockTowns.setRows(before,&options)
        let saved=options
        ClockTowns.setRows(before.filter{$0 != "Europe/Istanbul#Ankara"},&options)
        XCTAssertNotEqual(options,saved)
        ClockTowns.setRows(ClockZones.restoring("Europe/Istanbul#Ankara",at:1,in:ClockTowns.rows(options))!,&options)
        XCTAssertEqual(options,saved)
        // The only city, and one whose neighbours have gone.
        XCTAssertEqual(ClockZones.restoring("Asia/Tokyo",at:0,in:[]),["Asia/Tokyo"])
        XCTAssertEqual(ClockZones.restoring("Asia/Tokyo",at:3,in:["Europe/Paris"]),["Europe/Paris","Asia/Tokyo"])
        XCTAssertNil(ClockZones.restoring("Asia/Tokyo",at:0,in:["Asia/Tokyo"]))
        XCTAssertNil(ClockZones.restoring("Asia/Tokyo",at:0,in:(0..<12).map(String.init)))
    }

    func testWorldClockKeepsNamesBesideZonesThatStandAlone() {
        OrbitLanguage.english=false
        var options=["style":"3"]
        ClockTowns.setRows(["Europe/Istanbul","Asia/Tokyo"],&options)
        XCTAssertEqual(options,["style":"3","zones":"Europe/Istanbul,Asia/Tokyo"],"without a town nothing new is saved")
        var rows=ClockTowns.rows(options)
        for next in ["Europe/Istanbul#Ankara","Europe/Berlin#Munich","Europe/Istanbul#Izmir"] {
            rows=ClockZones.updating(rows,with:next,replacing:nil)!
        }
        XCTAssertNil(ClockZones.updating(rows,with:"Europe/Berlin#Munich",replacing:nil))
        ClockTowns.setRows(rows,&options)
        XCTAssertEqual(ClockTowns.rows(options),["Europe/Istanbul","Asia/Tokyo","Europe/Istanbul#Ankara","Europe/Berlin#Munich","Europe/Istanbul#Izmir"])
        XCTAssertEqual(ClockTowns.rows(options).map(OverlapCity.label),["İstanbul","Tokyo","Ankara","Münih","İzmir"])
        OrbitLanguage.english=true
        XCTAssertEqual(ClockTowns.rows(options).map(OverlapCity.label),["Istanbul","Tokyo","Ankara","Munich","Izmir"])
        // All that an earlier version reads. Each clock is there, under the name of its zone.
        let earlier=ClockZones.names(options["zones"])
        XCTAssertEqual(earlier,["Europe/Istanbul","Asia/Tokyo","Europe/Berlin"])
        XCTAssertTrue(earlier.allSatisfy{TimeZone(identifier:$0) != nil})
        // It takes Tokyo away and adds London without knowing the names.
        options["zones"]="Europe/Istanbul,Europe/Berlin,Europe/London"
        XCTAssertEqual(ClockTowns.rows(options),["Europe/Istanbul","Europe/Istanbul#Ankara","Europe/Berlin#Munich","Europe/Istanbul#Izmir","Europe/London"])
        ClockTowns.setRows(["Europe/London"],&options)
        XCTAssertEqual(options,["style":"3","zones":"Europe/London"])
    }

    func testEarlierLayoutsReadAsBefore() {
        for raw in [nil,"","Europe/Istanbul","Asia/Kathmandu,invalid,Europe/Istanbul,invalid","Asia/Calcutta,US/Pacific"] as [String?] {
            var options=[String:String]()
            options["zones"]=raw
            XCTAssertEqual(ClockTowns.rows(options),ClockZones.names(raw))
        }
        XCTAssertEqual(ClockTowns.rows([:],preview:true),ClockZones.names(nil,preview:true))
        // Nobody knows these names, or they belong to another zone.
        XCTAssertEqual(ClockTowns.rows(["zones":"Asia/Tokyo","cities":"Europe/Berlin#Munich"]),["Asia/Tokyo"])
        XCTAssertEqual(ClockTowns.rows(["zones":"Asia/Tokyo,bad","cities":"Asia/Tokyo#Atlantis,bad"]),["Asia/Tokyo","bad"])
        XCTAssertEqual(ClockTowns.day(["pZone":"Asia/Tokyo","pCity":"Munich"]),"Asia/Tokyo")
        XCTAssertNil(ClockTowns.day(["pCity":"Munich"]))
        XCTAssertEqual(ClockTowns.day(["pZone":""]),"")
        let pair=OverlapPair(["overlap.a":"Asia/Tokyo","overlap.a.city":"Munich","overlap.b":"Europe/Berlin"])
        XCTAssertEqual([pair.left.id,pair.right.id],["Asia/Tokyo","Europe/Berlin"])
        XCTAssertEqual(pair.updating([:]).keys.filter{$0.hasSuffix("city")},[],"without a town nothing new is saved")
    }

    @MainActor func testDayProgressShowsTheChosenCity() throws {
        let now=Date(timeIntervalSince1970:1798500000)
        var options=["12h":"0"]
        ClockTowns.setDay("Asia/Shanghai#Beijing",&options)
        XCTAssertEqual(options,["12h":"0","pZone":"Asia/Shanghai","pCity":"Beijing"])
        let reading=ClockDayReading(date:now,zone:ClockTowns.day(options))
        XCTAssertEqual(reading.time,ClockDayReading(date:now,zone:"Asia/Shanghai").time)
        XCTAssertEqual(reading.calendar.timeZone.identifier,"Asia/Shanghai")
        OrbitLanguage.english=false
        XCTAssertEqual(reading.zoneName,"Pekin")
        OrbitLanguage.english=true
        XCTAssertEqual(reading.zoneName,"Beijing")
        // Also a city with the clock of this Mac keeps the name that somebody chose.
        let here=ClockTowns.all.first{$0.zone==TimeZone.autoupdatingCurrent.identifier}
        if let here {XCTAssertEqual(ClockDayReading(date:now,zone:here.place).zoneName,here.name)}
        ClockTowns.setDay("Asia/Tokyo",&options)
        XCTAssertEqual(options,["12h":"0","pZone":"Asia/Tokyo"])
        ClockTowns.setDay("",&options)
        XCTAssertEqual(options,["12h":"0"])
    }

    func testSharedTimeKeepsBothNamesAndNeverPairsOneClock() throws {
        var pair=OverlapPair()
        pair.left=try XCTUnwrap(OverlapCity("Europe/Istanbul#Ankara",hours:OverlapHours(510,1050)!))
        pair.right=try XCTUnwrap(OverlapCity("America/Los_Angeles#San Francisco"))
        let saved=pair.updating(["orbitMode":"overlap"])
        XCTAssertEqual(saved["overlap.a"],"Europe/Istanbul")
        XCTAssertEqual(saved["overlap.a.city"],"Ankara")
        XCTAssertEqual(saved["overlap.b"],"America/Los_Angeles")
        XCTAssertEqual(OverlapPair(saved),pair)
        XCTAssertEqual(OverlapPair(saved).right.title,"San Francisco")
        // An earlier version reads the same two clocks and hours.
        let plain=OverlapPair(saved.filter{!$0.key.hasSuffix(".city")})
        XCTAssertEqual([plain.left.id,plain.right.id],["Europe/Istanbul","America/Los_Angeles"])
        XCTAssertEqual(plain.left.hours,pair.left.hours)
        let now=Date(timeIntervalSince1970:1798500000)
        XCTAssertEqual(OverlapDay(pair:plain,at:now).slots,OverlapDay(pair:pair,at:now).slots)
        var swapped=pair
        swapped.left=pair.right
        swapped.right=pair.left
        XCTAssertEqual(OverlapPair(swapped.updating(saved)),swapped)
        swapped.left=try XCTUnwrap(OverlapCity("Asia/Tokyo"))
        XCTAssertNil(swapped.updating(saved)["overlap.a.city"])
        // It would replace the second of two cities with one clock, so they are never offered together.
        XCTAssertFalse(OverlapCity.matches("ankara",excluding:"Europe/Istanbul").contains("Europe/Istanbul#Ankara"))
        XCTAssertFalse(OverlapCity.matches("",excluding:"Europe/Istanbul#Ankara").contains{ClockTowns.zone($0)=="Europe/Istanbul"})
        XCTAssertEqual(OverlapPair(["overlap.a":"Europe/Istanbul","overlap.a.city":"Ankara","overlap.b":"Europe/Istanbul"]).right.id,"Europe/London")
    }
}
