import XCTest
@testable import Desk

final class SteadyReadingTests:XCTestCase {
    private func metrics(_ cpu:Double?,_ ram:Double?,_ gpu:Double?=nil)->[MeterReadings.Metric] {
        var rows=[MeterReadings.Metric(name:"CPU",number:cpu,detail:"")]
        if let gpu {rows.append(.init(name:"GPU",number:gpu,detail:""))}
        return rows+[.init(name:"RAM",number:ram,detail:""),.init(name:"Disk",number:0.42,detail:"")]
    }

    func testTwoNearlyEqualValuesDoNotChangePlaces() {
        var leader:String?
        var seen=[String?]()
        for (cpu,ram) in [(0.61,0.60),(0.60,0.61),(0.62,0.60),(0.59,0.61),(0.58,0.62)] {
            leader=SensorSystem.leader(metrics(cpu,ram),after:leader)
            seen.append(leader)
        }
        XCTAssertEqual(seen,["CPU","CPU","CPU","CPU","CPU"])
        XCTAssertEqual(SensorSystem.leader(metrics(0.30,0.61),after:leader),"RAM")
    }

    func testWithoutAGraphicsReadingTheOthersStay() {
        XCTAssertEqual(SensorSystem.leader(metrics(0.46,0.61,0.22),after:nil),"RAM")
        XCTAssertEqual(SensorSystem.leader(metrics(0.46,0.61),after:"RAM"),"RAM")
        XCTAssertEqual(SensorSystem.leader(metrics(0.46,0.61),after:"GPU"),"RAM")
        XCTAssertEqual(SensorSystem.leader(metrics(nil,0.05),after:nil),"Disk")
        XCTAssertNil(SensorSystem.leader([.init(name:"CPU",number:nil,detail:"")],after:"CPU"))
    }

    func testTwoAccessoriesOfOneModelKeepTheirPlaces() {
        func mouse(_ service:UInt64,_ level:Int?)->[String:Any] {
            var row:[String:Any]=["Product":"Magic Mouse","Transport":"Bluetooth","_service":service]
            if let level {row["BatteryPercent"]=level}
            return row
        }
        func rows(_ devices:[[String:Any]])->[Double?] {
            var data=MeterReadings()
            data.peripherals=SystemReadings.accessories([devices])
            data.power=[.init(name:"This Mac",level:0.8,symbol:"laptopcomputer")]+data.peripherals.compactMap { item in
                MeterSource.level(item.detail).map {.init(name:item.name,level:$0,symbol:item.icon)}
            }
            return MeterSource.rows(data).map(\.level)
        }
        XCTAssertEqual(rows([mouse(70,59),mouse(32,24)]),[0.8,0.24,0.59])
        XCTAssertEqual(rows([mouse(32,24),mouse(70,59)]),[0.8,0.24,0.59],"The order of the answer does not matter")
        XCTAssertEqual(rows([mouse(70,59),mouse(32,nil)]),[0.8,nil,0.59])
        XCTAssertEqual(rows([mouse(70,nil),mouse(32,24)]),[0.8,0.24,nil])
    }

    func testADeviceIsDrawnAsWhatItIs() {
        XCTAssertEqual(SystemReadings.glyph("Magic Mouse",[:]),"computermouse")
        XCTAssertEqual(SystemReadings.glyph("MX Master 3S",["PrimaryUsagePage":1,"PrimaryUsage":2]),"computermouse")
        XCTAssertEqual(SystemReadings.glyph("Wireless Controller",["PrimaryUsagePage":1,"PrimaryUsage":5]),"gamecontroller")
        XCTAssertEqual(SystemReadings.glyph("Magic Keyboard",["PrimaryUsagePage":1,"PrimaryUsage":2]),"keyboard")
        XCTAssertEqual(SystemReadings.glyph("K380",["PrimaryUsagePage":1,"PrimaryUsage":6]),"keyboard")
    }
}
