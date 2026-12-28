import XCTest
import Foundation
import ImageIO
import MapKit
@testable import Desk

private actor ForecastProbe:ForecastProviding {
    var attempts:[String]=[]
    func read(_ id:PanelID,at coordinates:String) async throws -> ForecastResult {
        attempts.append(coordinates)
        return .air(AtmosphereReading(index:19,descriptors:["9","18","–","4"],history:[],ultraviolet:"–",pollen:["–","–","–"]))
    }
}

private actor ForecastRadarProbe {
    var urls=[URL]()
    let image:Data
    init(image:Data){self.image=image}
    func read(_ request:OrbitNetwork.Request) throws -> OrbitNetwork.Reply {
        urls.append(request.url)
        if request.url.host=="api.rainviewer.com" {
            return .init(status:200,mime:"application/json",body:Data(#"{"radar":{"past":[{"time":1798448400,"path":"/v2/radar/001abcabcde1"},{"time":1798449000,"path":"/v2/radar/1798449000"}]}}"#.utf8))
        }
        return .init(status:200,mime:"image/png",body:image)
    }
}

final class ForecastLiveTests:XCTestCase {
    @MainActor func testOldCoordinatesAreNotConsentAndPreviewWaitsForPlacement() async throws {
        var record=PanelID.weather.record()
        record.options["forecastLocation"]="48.14, 11.58"
        let legacy=Tile(record)
        XCTAssertNil(legacy.forecastPlace)
        let service=ForecastProbe()
        legacy.forecasts.provider=service
        legacy.forecasts.appear(.weather,place:legacy.forecastPlace)
        XCTAssertNil(legacy.forecasts.request)
        legacy.forecasts.disappear()
        let preview=Tile(record,preview:true)
        preview.connectForecast(name:"Tuzla",latitude:40.8167,longitude:29.3)
        XCTAssertNil(preview.forecasts.request)
        let installed=Tile(preview.record)
        XCTAssertEqual(installed.forecastPlace?.name,"Tuzla")
        XCTAssertEqual(installed.forecastPlace?.coordinates,"40.8167, 29.3")
        XCTAssertNil(installed.forecasts.request)
        installed.disconnectForecast()
        XCTAssertNil(installed.forecastPlace)
        XCTAssertNil(installed.options["forecastLocation"])
    }

    @MainActor func testVisibleViewsSharePollingAndDisconnectClearsState() async throws {
        let tile=Tile(PanelID.air.record())
        let service=ForecastProbe()
        let session=tile.forecasts
        session.provider=service
        tile.connectForecast(name:"İstanbul",latitude:41,longitude:29)
        XCTAssertNil(session.request)
        session.appear(.air,place:tile.forecastPlace)
        session.appear(.air,place:tile.forecastPlace)
        await session.request?.value
        session.resume()
        let initial=await service.attempts
        XCTAssertEqual(initial,["41.0, 29.0"])
        guard case .air(let reading)=session.value else{return XCTFail("No measured values")}
        XCTAssertEqual(reading.index,19)
        session.disappear()
        XCTAssertEqual(session.listeners,1)
        tile.connectForecast(name:"İzmir",latitude:38.4,longitude:27.14)
        XCTAssertNil(session.value)
        await session.request?.value
        XCTAssertEqual(session.location,"38.4, 27.14")
        session.disappear()
        XCTAssertNil(session.request)
        XCTAssertEqual(session.listeners,0)
        session.appear(.air,place:tile.forecastPlace)
        let attempts=await service.attempts
        XCTAssertEqual(attempts.count,2)
        tile.disconnectForecast()
        session.resume()
        XCTAssertNil(session.value)
        XCTAssertNil(session.updated)
        XCTAssertNil(session.request)
        XCTAssertEqual(session.location,"")
        session.disappear()
    }

    func testCoordinatesAndRequests() throws {
        XCTAssertNil(ForecastPlace.parse("91, 29"))
        XCTAssertNil(ForecastPlace.parse("NaN, 29"))
        XCTAssertNil(ForecastPlace.parse("1, 2, 3"))
        XCTAssertNil(ForecastPlace.parse("1, -181"))
        XCTAssertTrue(ForecastPlace.presets.allSatisfy(\.isValid))
        let point=try XCTUnwrap(ForecastPlace.parse("41, 29",name:"İstanbul"))
        let url=try ForecastRadarSource.tileURL(path:"/v2/radar/06d3aabb12ef",place:point)
        XCTAssertEqual(url.absoluteString,"https://tilecache.rainviewer.com/v2/radar/06d3aabb12ef/256/7/41.000000/29.000000/2/1_1.png")
        XCTAssertThrowsError(try ForecastRadarSource.tileURL(path:"/v2/radar/../other",place:point))
        XCTAssertThrowsError(try ForecastRadarSource.tileURL(path:"//elsewhere.com/a",place:point))
        let box=ForecastRadarSource.mapRect(point)
        XCTAssertEqual(box.width,MKMapRect.world.width/128,accuracy:1e-6)
        let coordinate=MKMapPoint(x:box.midX,y:box.midY).coordinate
        XCTAssertEqual(coordinate.latitude,point.latitude,accuracy:1e-6)
        XCTAssertEqual(coordinate.longitude,point.longitude,accuracy:1e-6)
    }

    func testRadarIndexRejectsInvalidFramesAndSortsByTime() throws {
        let json=Data(#"{"radar":{"past":[{"time":200,"path":"/v2/radar/aa4ccc43dd11"},{"time":100,"path":"/v2/radar/100"},{"time":200,"path":"/v2/radar/aa4ccc43dd11"},{"time":300,"path":"/v2/radar/trick?query"},{"time":true,"path":"/v2/radar/12"}]}}"#.utf8)
        let frames=try ForecastRadarSource.frames(json,at:ForecastPlace.presets[0])
        XCTAssertEqual(frames.map{$0.date.timeIntervalSince1970},[100,200])
        XCTAssertThrowsError(try ForecastRadarSource.frames(Data(#"{"radar":{"past":[]}}"#.utf8),at:ForecastPlace.presets[0]))
    }

    func testCoverageAndRollingRadarCache() async throws {
        func png(_ alpha:Double) throws->Data {
            let c=try XCTUnwrap(CGContext(data:nil,width:256,height:256,bitsPerComponent:8,bytesPerRow:1024,
                                           space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            c.setFillColor(red:0,green:0,blue:0,alpha:alpha)
            c.fill(.init(x:0,y:0,width:256,height:256))
            let output=NSMutableData()
            let dst=try XCTUnwrap(CGImageDestinationCreateWithData(output,"public.png" as CFString,1,nil))
            CGImageDestinationAddImage(dst,try XCTUnwrap(c.makeImage()),nil)
            XCTAssertTrue(CGImageDestinationFinalize(dst))
            return output as Data
        }
        let blank=try png(0)
        XCTAssertEqual(ForecastRadarSource.hasCoverage(blank),true)
        XCTAssertEqual(ForecastRadarSource.hasCoverage(try png(1)),false)
        let provider=ForecastRadarProbe(image:blank)
        let network=OrbitNetwork(send:{try await provider.read($0)})
        let source=ForecastRadarSource()
        let result=try await source.read("41, 29",network:network)
        XCTAssertEqual(result.dates.count,2)
        XCTAssertEqual(result.frames.count,2)
        XCTAssertEqual(result.covered,true)
        _ = try await source.read("41, 29",network:network)
        let urls=await provider.urls
        XCTAssertEqual(urls.filter{$0.host=="api.rainviewer.com"}.count,2)
        XCTAssertEqual(urls.filter{$0.host=="tilecache.rainviewer.com"}.count,3)
    }
}
