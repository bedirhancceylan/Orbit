import Foundation
import ImageIO
import MapKit

/// A small rolling memory cache. Frame identifiers can be timestamps or
/// opaque hex strings. Their order always comes from the provider's clock.
actor ForecastRadarSource {
    struct Frame: Equatable {
        let date:Date
        let url:URL
    }
    private var images:[URL:Data]=[:]
    private var mask:(url:URL,bytes:Data,time:Date)?
    private var generation=UUID()

    static func tileURL(path:String,place:ForecastPlace,coverage:Bool=false) throws -> URL {
        guard place.isValid,abs(place.latitude)<=84.9 else{throw SourceProblem.coords}
        if coverage {
            guard path=="/v2/coverage/0" else{throw OrbitNetworkError.malformed}
        } else {
            guard path.hasPrefix("/v2/radar/") else{throw OrbitNetworkError.malformed}
            let frame=path.dropFirst("/v2/radar/".count)
            guard (1...64).contains(frame.utf8.count),frame.allSatisfy({$0.isASCII && $0.isHexDigit}) else {
                throw OrbitNetworkError.malformed
            }
        }
        let style=coverage ? "0/0_0" : "2/1_1"
        let center=String(format:"%.6f/%.6f",locale:Locale(identifier:"en_US_POSIX"),place.latitude,place.longitude)
        guard let url=URL(string:"https://tilecache.rainviewer.com\(path)/256/7/\(center)/\(style).png") else {
            throw OrbitNetworkError.malformed
        }
        return url
    }

    static func frames(_ bytes:Data,at point:ForecastPlace) throws -> [Frame] {
        typealias JSONObject = [String:Any]
        guard let doc=try OrbitPayload.json(bytes) as? JSONObject,
              let past=(doc["radar"] as? JSONObject)?["past"] as? [JSONObject],past.count<=200 else {
            throw OrbitNetworkError.malformed
        }
        var unique=[TimeInterval:Frame]()
        for item in past {
            guard let epoch=OrbitPayload.number(item["time"],in:1...9_999_999_999),
                  let path=item["path"] as? String,
                  let url=try? tileURL(path:path,place:point) else{continue}
            unique[epoch]=Frame(date:Date(timeIntervalSince1970:epoch),url:url)
        }
        guard !unique.isEmpty else{throw SourceProblem.missing}
        return Array(unique.values.sorted{$0.date<$1.date}.suffix(13))
    }

    static func hasCoverage(_ bytes:Data) -> Bool? {
        guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,nil),
              let center=image.cropping(to:CGRect(x:128,y:128,width:1,height:1)) else{return nil}
        var rgba=[UInt8](repeating:0,count:4)
        return rgba.withUnsafeMutableBytes { buffer -> Bool? in
            guard let context=CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                                        space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
            context.draw(center,in:CGRect(x:0,y:0,width:1,height:1))
            return buffer[3] < 128
        }
    }

    static func mapRect(_ point:ForecastPlace) -> MKMapRect {
        let center=MKMapPoint(CLLocationCoordinate2D(latitude:point.latitude,longitude:point.longitude))
        // One 256px slippy tile centred on a coordinate at zoom 7.
        let side=MKMapRect.world.width/128
        return .init(x:center.x-side/2,y:center.y-side/2,width:side,height:side)
    }

    func read(_ address:String,network:OrbitNetwork) async throws -> RegionRain {
        guard let point=ForecastPlace.parse(address),abs(point.latitude)<=84.9 else{throw SourceProblem.coords}
        let this=UUID()
        generation=this
        let index=try await network.data(Feed.address(.radar,input:address),as:.json)
        let entries=try Self.frames(index,at:point)
        guard let latest=entries.last else{throw SourceProblem.missing}
        let first=try Self.tileURL(path:"/v2/coverage/0",place:point,coverage:true)
        try Task.checkCancellation()
        var available=[URL:Data]()
        for item in entries {available[item.url]=images[item.url]}
        // Require the newest tile. Missing historical files should not
        // suppress the latest valid observation.
        if available[latest.url] == nil {available[latest.url]=try await network.data(latest.url,as:.radarPNG)}
        try Task.checkCancellation()
        if mask?.url != first || Date().timeIntervalSince(mask?.time ?? .distantPast) > 21_600 {
            let coverage = try? await network.data(first,as:.radarPNG)
            try Task.checkCancellation()
            if this==generation,let coverage {mask=(first,coverage,.now)}
        }
        let missing=entries.reversed().filter{available[$0.url]==nil}
        // At most three active historical requests. A full cycle usually only
        // fetches the index and one new tile after the first load.
        for start in stride(from:0,to:missing.count,by:3) {
            try Task.checkCancellation()
            await withTaskGroup(of:(URL,Data?).self) { group in
                for item in missing[start..<min(start+3,missing.count)] {
                    group.addTask {(item.url,try? await network.data(item.url,as:.radarPNG))}
                }
                for await (url,data) in group { available[url]=data }
            }
        }
        try Task.checkCancellation()
        guard generation==this else{throw CancellationError()}
        images=available
        let valid=entries.filter{available[$0.url] != nil}
        let coverage=mask?.url==first ? mask?.bytes : nil
        let labels=valid.map{$0.date.formatted(date:.omitted,time:.shortened)}
        return RegionRain(place:address,captions:labels,frames:valid.compactMap{available[$0.url]},
                          dates:valid.map(\.date),mask:coverage,covered:coverage.flatMap(Self.hasCoverage))
    }
}
