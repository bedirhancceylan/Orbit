import XCTest
@testable import Desk

final class CountdownNameTests:XCTestCase {
    func testOnlyTheTurnOfTheYearIsCalledNewYear() throws {
        let parser=ISO8601DateFormatter()
        func model(_ target:String,_ now:String,name:String?=nil,zone:String="Europe/Istanbul",english:Bool=false)throws->PersonalDateModel {
            let date=try XCTUnwrap(parser.date(from:target)),moment=try XCTUnwrap(parser.date(from:now))
            var options=["pZone":zone,"pTarget":String(date.timeIntervalSince1970)]
            options["pHeading"]=name
            return PersonalDateModel(date:moment,preview:false,options:options,english:english)
        }
        let birthday=try model("2027-05-14T09:00:00Z","2027-05-10T09:00:00Z")
        XCTAssertEqual(birthday.heading,"Geri sayım")
        XCTAssertEqual(birthday.remaining,[4,0,0,0])
        XCTAssertEqual(try model("2027-05-14T09:00:00Z","2027-05-10T09:00:00Z",english:true).heading,"Countdown")
        // Past, then moved to the next year. The name and the zero stay honest.
        let past=try model("2027-05-14T09:00:00Z","2027-06-01T00:00:00Z",name:"Ada’nın doğum günü")
        XCTAssertEqual(past.remaining,[0,0,0,0])
        XCTAssertEqual(past.heading,"Ada’nın doğum günü")
        XCTAssertEqual(try model("2028-05-14T09:00:00Z","2027-06-01T09:00:00Z").remaining,[348,0,0,0])
        // Midnight in Istanbul, read again in New York and in Tokyo.
        for zone in ["Europe/Istanbul","America/New_York","Asia/Tokyo"] {
            XCTAssertEqual(try model("2026-12-31T21:00:00Z","2026-12-01T00:00:00Z",zone:zone).heading,"Yılbaşı",zone)
        }
        XCTAssertEqual(try model("2026-12-30T21:00:00Z","2026-12-01T00:00:00Z").heading,"Geri sayım")
    }
}
