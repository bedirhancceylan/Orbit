import SwiftUI
import MapKit

struct ForecastRadar: View {
    let model:RegionRain
    var place:ForecastPlace?
    @State private var selected:Int?
    /// The pointer rests on the card, and the film that it started still runs.
    @State private var looking=false
    @State private var film=false
    @State private var visible=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workStill) private var still
    private var item:Int { min(max(0,selected ?? model.captions.count-1),max(0,model.captions.count-1)) }
    private var live:Bool {place != nil}
    private var name:String {place?.displayName ?? model.place}
    private var caption:String { label(item) }
    private func label(_ index:Int) -> String {
        guard model.captions.indices.contains(index) else{return "–"}
        if model.dates.indices.contains(index) {
            let date=model.dates[index], format=OrbitFormat.current
            let day=Calendar.current.isDateInToday(date) ? "" : format.date(date,template:"d MMM")+" "
            return day+format.time(date)
        }
        if !live {
            let minutes=(index+1-model.captions.count)*10
            return minutes == 0 ? RadarExamples.newest : OrbitFormat.current.minutes(minutes)
        }
        return model.captions[index]
    }

    var body: some View {
        ZStack(alignment:.topLeading) {
            if let place {
                RadarMap(place:place)
                if model.frames.indices.contains(item), let image = NSImage(data:model.frames[item]) {
                    Image(nsImage:image).resizable().frame(width:252,height:252)
                }
                if let mask=model.mask,let limits=NSImage(data:mask) {
                    Image(nsImage:limits).resizable().frame(width:252,height:252).opacity(0.52)
                }
                if model.covered != true {
                    Text(model.covered == nil ? orbitText("Kapsama bilinmiyor","Coverage unknown") : orbitText("Merkez kapsama dışında","Center out of coverage"))
                        .font(.system(size:10.5,weight:.medium)).foregroundStyle(.yellow)
                        .padding(.horizontal,8).padding(.vertical,4)
                        .background(.black.opacity(0.64),in:Capsule())
                        .frame(width:252).offset(y:157)
                }
            } else {
                Image(decorative:RadarTerrain.land, scale:1).resizable().interpolation(.medium).frame(width:252,height:252)
                RadarRoads()
                Image(decorative:RadarTerrain.band, scale:1).resizable().interpolation(.medium)
                    .frame(width:328,height:328)
                    .position(x:126+Double(item-12)*3, y:126-Double(item-12)*2.5)
                    .animation(reduced ? nil : .easeInOut(duration:0.16),value:item)
            }
            HStack(spacing:6) {
                Image(systemName:"cloud.rain").font(.system(size:13,weight:.medium))
                Text(name).lineLimit(1).truncationMode(.tail)
                Text(caption).lineLimit(1).layoutPriority(1)
            }.font(.system(size:13,weight:.medium)).monospacedDigit()
                .padding(.horizontal,12).frame(height:29).frame(maxWidth:live ? 194 : 224)
                .background(.black.opacity(0.52), in:Capsule()).fixedSize(horizontal:true,vertical:false)
                .offset(x:10,y:10)
            // The brightest rain leaves white words a contrast of 1.6 to 1. The plate makes it 8.9.
            HStack(spacing:3) {
                Circle().fill(Color.rgb(0x3686EB)).overlay(Circle().strokeBorder(.white,lineWidth:2)).frame(width:16,height:16)
                Text(name).font(.system(size:12,weight:.medium)).lineLimit(1)
                    .padding(.horizontal,5).frame(height:18).background(.black.opacity(0.64),in:Capsule())
            }.frame(width:live ? 130 : 134,alignment:.leading)
                .offset(x:live ? 118 : 112,y:live ? 117 : 157)
            let step = min(28,218 / CGFloat(max(1,model.captions.count)))
            HStack(spacing:0) {
                ForEach(model.captions.indices,id:\.self) { i in
                    ForecastSelection(preview:!live) {
                        film=false
                        selected = i
                    } label: {
                        Capsule().fill(.white.opacity(0.62)).frame(width:min(step-1,5),height:5)
                            .frame(width:step,height:26)
                            .contentShape(Rectangle())
                    }.buttonStyle(CardPress())
                        .accessibilityLabel("Radar · " + label(i))
                        .accessibilityAddTraits(item == i ? .isSelected : [])
                        .help(label(i))
                }
            }.overlay(alignment:.leading) {mark(step)}
                .padding(.horizontal,7).background(.black.opacity(0.56),in:Capsule())
                .frame(width:232).offset(x:10,y:190)
            Group {
                if live {Link("RainViewer · Apple Maps",destination:URL(string:"https://www.rainviewer.com/")!).tint(.white)}
                else {Text(orbitText("Örnek veri","Example data"))}
            }
            .font(.system(size:10,weight:.medium)).foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal,8).frame(height:20).background(.black.opacity(0.53),in:Capsule())
            .frame(width:232).offset(x:10,y:220)
        }.frame(width:252,height:252).clipped()
        .onChange(of:model.dates) {_,_ in
            film=false
            selected=nil
        }
        .background {if live {MeterVisibility(visible:$visible)}}
        .onChange(of:visible) {_,seen in if !seen {stop()}}
        .onHover {looking=$0}
        .task(id:looking) {await look()}
        .workHideSensitive {stop()}
    }
    /// The picture on the card, with the line of every chart. It travels along the last hours and may turn back.
    private func mark(_ step:CGFloat)->some View {
        Capsule().fill(InkColor.hex(CardLook.accent)).frame(width:min(step-1,13),height:8).overlay {NowMark().frame(height:18)}
            .frame(width:step).offset(x:step*CGFloat(item))
            .animation(CardLook.travel(reduced:reduced || still),value:item).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func stop() {
        if film {selected=nil}
        film=false
    }
    /// The last hours run as a film while somebody looks at them. A pointer that only passes by starts nothing, and a
    /// picture that was chosen stays. Afterwards the newest one is back.
    private func look() async {
        guard looking else {return stop()}
        let last=model.frames.count-1
        guard live,!reduced,!still,last>0,selected==nil || selected==last else {return}
        do {
            try await Task.sleep(for:.milliseconds(400))
            // A quick click may have chosen a picture by now.
            guard visible,selected==nil || selected==last else {return}
            film=true
            while true {
                for index in 0...last {
                    guard film else {return}
                    selected=index
                    try await Task.sleep(for:.milliseconds(index==last ? 1500:500))
                }
            }
        } catch {}
    }
}

/// A snapshot is requested only for a connected, non-preview radar with
/// actual measurements. A new radar frame never initiates a map request.
private struct RadarMap:View {
    let place:ForecastPlace
    @State private var background:NSImage?
    @State private var loader:MKMapSnapshotter?
    @State private var failed=false
    var body:some View {
        ZStack {
            Color.rgb(0x253848)
            if let background {
                Image(nsImage:background).resizable().frame(width:252,height:252)
            } else {
                VStack {
                    Spacer()
                    if failed {Text(orbitText("Harita yüklenemedi","Map unavailable")).font(.caption)}
                    else {ProgressView().controlSize(.small)}
                    Spacer().frame(height:53)
                }
            }
        }.frame(width:252,height:252)
            .onAppear {load()}
            .onChange(of:place.coordinates){_,_ in load()}
            .onDisappear{loader?.cancel();loader=nil}
            .allowsHitTesting(false)
    }
    private func load() {
        loader?.cancel();background=nil;failed=false
        let config=MKStandardMapConfiguration(elevationStyle:.flat,emphasisStyle:.muted)
        config.pointOfInterestFilter = .excludingAll
        let opts=MKMapSnapshotter.Options()
        opts.preferredConfiguration=config
        opts.appearance=NSAppearance(named:.darkAqua)
        opts.size=NSSize(width:252,height:252)
        opts.mapRect=ForecastRadarSource.mapRect(place)
        let request=MKMapSnapshotter(options:opts)
        loader=request
        request.start { [weak request] snapshot, _ in
            guard let request,loader===request else{return}
            loader=nil
            background=snapshot?.image
            failed=background==nil
        }
    }
}


private struct RadarRoads: View {
    var body: some View {
        Canvas { context, _ in
            var river = Path()
            river.move(to:.init(x:-3,y:85))
            river.addCurve(to:.init(x:87,y:64),control1:.init(x:21,y:81),control2:.init(x:38,y:43))
            river.addCurve(to:.init(x:132,y:47),control1:.init(x:110,y:72),control2:.init(x:115,y:53))
            river.addCurve(to:.init(x:211,y:18),control1:.init(x:167,y:40),control2:.init(x:178,y:16))
            river.addQuadCurve(to:.init(x:259,y:48),control:.init(x:231,y:18))
            context.stroke(river,with:.color(.rgb(0x364961)),lineWidth:1.8)
            var tributary = Path()
            tributary.move(to:.init(x:81,y:259))
            tributary.addCurve(to:.init(x:120,y:167),control1:.init(x:91,y:232),control2:.init(x:131,y:221))
            tributary.addCurve(to:.init(x:181,y:88),control1:.init(x:110,y:137),control2:.init(x:142,y:97))
            tributary.addQuadCurve(to:.init(x:224,y:27),control:.init(x:210,y:82))
            context.stroke(tributary,with:.color(.rgb(0x384F61)),lineWidth:1)
            let towns:[CGPoint] = [[49,85],[113,52],[227,86],[36,149],[197,122],[76,162],[121,166],[44,222],[215,199],[161,241]].map {
                CGPoint(x:$0[0],y:$0[1])
            }
            for (i,town) in towns.enumerated() {
                for k in 0...9 {
                    var road = Path()
                    road.move(to:town)
                    for j in 1...6 {
                        let radius = Double(j)*9
                        let angle = Double(i*43 + k*69)*0.01 + sin(Double(j*7+k))*0.13
                        road.addLine(to:.init(x:town.x+radius*sin(angle),y:town.y+radius*cos(angle)))
                    }
                    context.stroke(road,with:.color(.rgb(0xDDD4BF).opacity(k.isMultiple(of:3) ? 0.28 : 0.12)),lineWidth:k.isMultiple(of:3) ? 0.8 : 0.5)
                }
                let area = CGRect(x:town.x-10,y:town.y-8,width:20,height:16)
                context.stroke(Path(ellipseIn:area),with:.color(.white.opacity(0.23)),lineWidth:0.60)
                context.fill(Path(ellipseIn:CGRect(x:town.x-2,y:town.y-2,width:4,height:4)),with:.color(.white.opacity(0.69)))
            }
        }.frame(width:252,height:252).allowsHitTesting(false)
    }
}

/// Deterministic original texture, independent of the user's wallpaper or location.
/// Rendering the stable fields once keeps timeline scrubbing cheap.
enum RadarTerrain {
    static let land = bitmap(size:252,rain:false)
    static let band = bitmap(size:328,rain:true)

    static func noise(_ x:Double,_ y:Double,scale:Double) -> Double {
        let u = x/scale, v = y/scale
        let i = Int(floor(u)), j = Int(floor(v))
        let a = u-Double(i), b = v-Double(j)
        func vertex(_ x:Int,_ y:Int) -> Double {
            var code = (x &* 73856093) ^ (y &* 19349663)
            code = (code ^ (code >> 9)) &* 1664525
            return Double((code ^ (code >> 11)) & 0xFFFF) / 65535 - 0.5
        }
        let top = vertex(i,j)*(1-a) + vertex(i+1,j)*a
        let base = vertex(i,j+1)*(1-a) + vertex(i+1,j+1)*a
        return top*(1-b)+base*b
    }

    static func pixel(_ x:Double,_ y:Double,rain:Bool) -> (UInt8,UInt8,UInt8,UInt8) {
        let broad = noise(x,y,scale:32)
        let medium = noise(x,y,scale:11)
        let small = noise(x,y,scale:4)
        let fine = noise(x,y,scale:1.6)
        if !rain {
            let luminance = Int(112 + broad*27 + medium*29 + small*25 + fine*12)
            let contour = Int((medium + broad)*11).isMultiple(of:4) ? 5 : 0
            let city = sin(x*0.093+y*0.053) + cos(x*0.121-y*0.045)
            return (UInt8(luminance+contour),UInt8(luminance+6),UInt8(luminance-(city > 1.0 ? 5 : 21)),255)
        }
        let across = x+0.68*y + sin((y+13)*0.044)*6
        let edge = broad*23 + medium*14 + small*8 + fine*5
        let field = max(28-abs(across-223),20-abs(across-167),7-abs(across-106))
        let water = field+edge
        if water < -5 { return (0,0,0,0) }
        if water < 0 { return (35,147,156,210) }
        if water < 8 { return (46,205,215,243) }
        if water < 14 { return (16,231,210,250) }
        if water < 21 { return (0,191,146,252) }
        if water < 31 { return (0,153,66,254) }
        return (0,127,34,255)
    }

    private static func bitmap(size:Int,rain:Bool) -> CGImage {
        var bytes = [UInt8](repeating:0,count:size*size*4)
        let origin = Double(size-252)*0.5
        for y in 0..<size {
            for x in 0..<size {
                let (red,green,blue,opacity) = pixel(Double(x)-origin,Double(y)-origin,rain:rain)
                let n = 4*(y*size+x)
                bytes[n] = red; bytes[n+1] = green; bytes[n+2] = blue; bytes[n+3] = opacity
            }
        }
        let provider = CGDataProvider(data:Data(bytes) as CFData)!
        return CGImage(width:size,height:size,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:size*4,
                       space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.last.rawValue),
                       provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
    }
}
