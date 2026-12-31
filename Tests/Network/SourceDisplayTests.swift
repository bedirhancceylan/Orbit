import XCTest
import CoreGraphics
import ImageIO
@testable import Desk

final class SourceDisplayTests:XCTestCase {
    private let tr=OrbitFormat(choice:.turkish)
    private let en=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))

    func testRatesAreLocalAndKeepTheirEconomicDay() throws {
        let body=Data(#"<data><Cube time="2026-12-25"><Cube currency="USD" rate="4.0"/></Cube></data>"#.utf8)
        let rates=try Feed.parse(.currencies,input:"EUR",body)
        XCTAssertEqual(rates.sub,"2026-12-25")
        let typed=try XCTUnwrap(MoneyText.typed("2,50",tr))
        XCTAssertEqual(typed,MoneyText.typed("2.50",en))
        XCTAssertNil(MoneyText.typed("2,50",en))
        let value=NSDecimalNumber(decimal:typed).doubleValue
        XCTAssertEqual(rates.converted(value,from:"EUR",to:"USD"),10)
        XCTAssertEqual(rates.converted(10,from:"USD",to:"EUR"),2.5)
        XCTAssertNil(rates.converted(10,from:"JPY",to:"EUR"))
        XCTAssertNil(SourceFormatting.day("2026-02-29"))
    }

    func testMarketHolesAndAbsentCloseNeverCreateChangeOrDates() throws {
        let payload=Data(#"{"chart":{"result":[{"meta":{"symbol":"EX","currency":"USD","exchangeTimezoneName":"America/New_York"},"timestamp":[300,600,900,1200,1500],"indicators":{"quote":[{"close":[1,null,null,2,3]}]}}]}}"#.utf8)
        let result=try Feed.parse(.stocks,input:"EX",payload)
        XCTAssertNil(result.marketChange)
        XCTAssertEqual(result.marketTime,Date(timeIntervalSince1970:1500))
        XCTAssertEqual(result.marketZone?.identifier,"America/New_York")
        XCTAssertEqual(result.marketUnit,"USD")
        XCTAssertEqual(result.curveRuns,[[1],[2,3]])
        XCTAssertEqual(result.ticks.map(\.id),[0,3,4])
        XCTAssertThrowsError(try Feed.parse(.stocks,input:"OTHER",payload))
        let untimed=Data(#"{"chart":{"result":[{"meta":{"currency":"USD","chartPreviousClose":20},"indicators":{"quote":[{"close":[20,22]}]}}]}}"#.utf8)
        let raw=try Feed.parse(.stocks,input:"EX",untimed)
        XCTAssertNil(raw.marketTime)
        XCTAssertEqual(raw.curveRuns,[[20],[22]])
        XCTAssertEqual(try XCTUnwrap(raw.marketChange),10,accuracy:0.00001)
    }

    func testTwentyFourHoursMustBeContinuousAndDated() throws {
        func candles(_ samples:[Int]) throws -> Reading {
            let rows=samples.reversed().map { hour in [1800000000+3600*hour,1,1,1,10] }
            return try Feed.parse(.crypto,input:"EX-USD",JSONEncoder().encode(rows))
        }
        let full=try candles(Array(0...24))
        XCTAssertEqual(full.marketChange,0)
        XCTAssertEqual(full.marketUnit,"USD")
        XCTAssertEqual(full.comparisonTime,Date(timeIntervalSince1970:1800000000))
        XCTAssertEqual(full.marketTime?.timeIntervalSince(full.comparisonTime!),86400)
        let partial=try candles(Array(0...8)+Array(11...26))
        XCTAssertNil(partial.marketChange)
        XCTAssertNil(partial.comparisonTime)
        XCTAssertEqual(partial.curveRuns.count,2)
        XCTAssertFalse(partial.sub.contains("24"))
        XCTAssertNil(try candles(Array(0...23)).marketChange)
    }

    func testUnknownAQIAndMissingPollutantAreNotZero() throws {
        let body=Data(#"{"current":{"time":"2026-04-22T12:30","pm2_5":null,"pm10":0},"hourly":{}}"#.utf8)
        let air=try Feed.parse(.air,input:"0,0",body)
        XCTAssertEqual(air.headline,"–")
        XCTAssertEqual(air.observedHour,"12:30")
        XCTAssertTrue(air.rows[0].contains("–"))
        XCTAssertTrue(air.rows[1].contains("0 µg/m³"))
        XCTAssertEqual(air.display(en).sub,"European AQI")
        XCTAssertEqual(air.display(tr).sub,"Avrupa AQI")
    }

    func testPlantCoverageIsGroupedByProviderDay() throws {
        let body=Data(#"{"current":{},"hourly":{"time":["2026-04-22T23:00","2026-04-23T23:00","2026-04-24T01:00"],"grass_pollen":[null,0,12]}}"#.utf8)
        let reading=try Feed.parse(.pollen,input:"0,0",body)
        XCTAssertEqual(reading.plants.first?.amounts,[nil,0,12])
        XCTAssertEqual(reading.plantDays.count,3)
        XCTAssertTrue(reading.display(en).rows[0].hasPrefix("Grass"))
        XCTAssertTrue(reading.display(tr).rows[0].hasPrefix("Çimen"))
    }

    func testMatchStatesKeepPostponedScheduledAndConfirmedZeroScoreDistinct() throws {
        let teams:[String:Any]=["team1":["teamName":"Home"],"team2":["teamName":"Away"],"matchDateTimeUTC":"2026-04-22T23:00:00Z"]
        var postponed=teams,final=teams
        postponed["matchIsPostponed"]=true
        final["matchIsFinished"]=true
        final["matchResults"]=[["resultTypeID":2,"pointsTeam1":0,"pointsTeam2":0]]
        let reading=try Feed.parse(.football,input:"bl1",JSONSerialization.data(withJSONObject:[postponed,teams,final]))
        XCTAssertEqual(reading.matches[0].result(en),"Postponed")
        XCTAssertNotEqual(reading.matches[1].result(en),"0 - 0")
        XCTAssertNotNil(reading.matches[1].time)
        XCTAssertEqual(reading.matches[2].result(en),"0 - 0")
        XCTAssertThrowsError(try Feed.parse(.football,input:"bl1",Data("[]".utf8)))
    }

    /// Goals are typed in by people, so an earlier one can stand at the end.
    func testARunningScoreIsTheHighestAndNotTheLastEntry() throws {
        func score(_ goals:String) throws -> String? {
            let body=#"[{"team1":{"teamName":"A"},"team2":{"teamName":"B"},"matchIsFinished":false,"goals":[\#(goals)]}]"#
            return try Feed.parse(.football,input:"bl1",Data(body.utf8)).matches.first?.score
        }
        let first=#"{"scoreTeam1":1,"scoreTeam2":0}"#,second=#"{"scoreTeam1":1,"scoreTeam2":1}"#,third=#"{"scoreTeam1":2,"scoreTeam2":1}"#
        XCTAssertEqual(try score([first,second,third].joined(separator:",")),"2 - 1")
        XCTAssertEqual(try score([third,first,second].joined(separator:",")),"2 - 1")
        XCTAssertNil(try score(""))
    }
    func testRadarKeepsHolesInItsSixMostRecentSourceTimes() async throws {
        let context=try XCTUnwrap(CGContext(data:nil,width:256,height:256,bitsPerComponent:8,bytesPerRow:1024,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        context.clear(CGRect(x:0,y:0,width:256,height:256))
        let buffer=NSMutableData()
        let destination=try XCTUnwrap(CGImageDestinationCreateWithData(buffer,"public.png" as CFString,1,nil))
        CGImageDestinationAddImage(destination,try XCTUnwrap(context.makeImage()),nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let data=buffer as Data
        let frames=(1...7).map { i -> [String:Any] in ["time":1800000000+600*i,"path":"/v2/radar/00\(i)"] }
        let index=try JSONSerialization.data(withJSONObject:["radar":["past":frames]])
        let network=OrbitNetwork(send:{ request in
            let url=request.url
            if url.host=="api.rainviewer.com" {
                return .init(status:200,mime:"application/json",body:index)
            }
            guard url.host=="tilecache.rainviewer.com" else {throw OrbitNetworkError.malformed}
            if url.path.contains("/003/") || url.path.contains("/006/") {return .init(status:404)}
            return .init(status:200,mime:"image/png",body:data)
        })
        let result=try await Feed.fetch(.radar,input:"41, 29",network:network)
        XCTAssertEqual(result.images.count,4)
        XCTAssertEqual(result.radarSlots.map(\.available),[true,false,true,true,false,true])
        XCTAssertEqual(result.radarSlots.first?.time,Date(timeIntervalSince1970:1800001200))
        XCTAssertEqual(result.radarSlots.last?.time,Date(timeIntervalSince1970:1800004200))
    }
}
