import SwiftUI
import CoreGraphics

struct ShelfSwatch:Identifiable,Equatable {
    let rgb:Int
    let weight:Double
    var id:Int {rgb}
    var hex:String {String(format:"#%06X",rgb)}
    var color:Color {InkColor.hex(rgb)}
    var legibleInk:Color {
        let v=ShelfPalette.linearRGB(rgb)
        return v.x*0.2126+v.y*0.7152+v.z*0.0722>0.18 ? InkColor.black:.white
    }
}

/// An alpha-weighted, deterministic palette in perceptual Oklab space.
/// Each representative comes from a populated colour bin. A monochrome
/// image produces a single swatch rather than four invented colours.
enum ShelfPalette {
    private typealias Vec=SIMD3<Double>
    private struct Sample {
        let rgb:Int
        let lab:Vec
        let weight:Double
    }
    private struct Bin {
        var sum=Vec.zero,weight=0.0
        mutating func add(_ v:Vec,weight:Double) {
            sum+=v*weight
            self.weight+=weight
        }
        var mean:Vec {sum/max(1,weight)}
    }
    static func linearRGB(_ rgb:Int)->SIMD3<Double> {
        func linear(_ c:Int)->Double {
            let v=Double(c&255)/255
            return v<=0.04045 ? v/12.92:pow((v+0.055)/1.055,2.4)
        }
        return Vec(linear(rgb>>16),linear(rgb>>8),linear(rgb))
    }
    private static func oklab(_ rgb:Int)->Vec {
        let v=linearRGB(rgb)
        let l=cbrt(0.41222147*v.x+0.53633254*v.y+0.05144599*v.z)
        let m=cbrt(0.21190350*v.x+0.68069955*v.y+0.10739696*v.z)
        let s=cbrt(0.08830246*v.x+0.28171884*v.y+0.62997870*v.z)
        return Vec(0.21045426*l+0.79361779*m-0.00407205*s,
                   1.97799850*l-2.42859221*m+0.45059371*s,
                   0.02590404*l+0.78277177*m-0.80867577*s)
    }
    private static func distance(_ x:Vec,_ y:Vec)->Double {
        let d=x-y
        return d.x*d.x+d.y*d.y+d.z*d.z
    }
    static func extract(_ url:URL)throws->[ShelfSwatch] {
        guard ShelfMedia.isImage(url) else{throw ShelfMedia.Issue.unsupported}
        let data=try ShelfMedia.read(url)
        try Task.checkCancellation()
        return try colors(in:ShelfMedia.image(data,maxSide:128))
    }
    static func colors(in image:CGImage)throws->[ShelfSwatch] {
        let width=image.width,height=image.height
        guard (1...128).contains(width),(1...128).contains(height),
              let space=CGColorSpace(name:CGColorSpace.sRGB) else{throw ShelfMedia.Issue.size}
        var rgba=[UInt8](repeating:0,count:width*height*4)
        try rgba.withUnsafeMutableBytes {buffer in
            guard let ctx=CGContext(data:buffer.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue) else{throw ShelfMedia.Issue.invalid}
            ctx.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
        }
        var histogram=[Int:Bin]()
        for i in stride(from:0,to:rgba.count,by:4) {
            let alpha=Int(rgba[i+3])
            guard alpha>=51 else{continue}
            func channel(_ j:Int)->Int {min(255,(Int(rgba[i+j])*255+alpha/2)/alpha)}
            let r=channel(0),g=channel(1),b=channel(2)
            let key=(r>>3)<<10 | (g>>3)<<5 | (b>>3)
            histogram[key,default:Bin()].add(Vec(Double(r),Double(g),Double(b)),weight:Double(alpha))
        }
        guard !histogram.isEmpty else{throw ShelfMedia.Issue.invalid}
        var samples=[Sample]()
        samples.reserveCapacity(histogram.count)
        for bin in histogram.values {
            let c=bin.mean
            let red=Int(c.x.rounded())<<16
            let green=Int(c.y.rounded())<<8
            let rgb=red | green | Int(c.z.rounded())
            samples.append(Sample(rgb:rgb,lab:oklab(rgb),weight:bin.weight))
        }
        samples.sort {a,b in
            if a.weight==b.weight {return a.rgb<b.rgb}
            return a.weight>b.weight
        }
        return try cluster(samples)
    }
    private static func cluster(_ samples:[Sample])throws->[ShelfSwatch] {
        guard let first=samples.first else{return []}
        var centers=[first.lab]
        while centers.count<5 {
            var best=0.0,next:Vec?
            for sample in samples {
                let separation=centers.reduce(Double.infinity){min($0,distance($1,sample.lab))}
                guard separation>0.0016 else{continue}
                let score=separation*sqrt(sample.weight)
                if score>best {best=score;next=sample.lab}
            }
            guard let next else{break}
            centers.append(next)
        }
        var members=[Int](repeating:-1,count:samples.count)
        var bins=[Bin]()
        for _ in 0..<8 {
            try Task.checkCancellation()
            bins=Array(repeating:Bin(),count:centers.count)
            var changed=false
            for (i,sample) in samples.enumerated() {
                var best=Double.infinity,index=0
                for j in centers.indices {
                    let d=distance(centers[j],sample.lab)
                    if d<best {best=d;index=j}
                }
                if members[i] != index {members[i]=index;changed=true}
                bins[index].add(sample.lab,weight:sample.weight)
            }
            if !changed {break}
            for j in centers.indices where bins[j].weight>0 {centers[j]=bins[j].mean}
        }
        let total=bins.reduce(0){$0+$1.weight}
        var colors=[ShelfSwatch]()
        for j in centers.indices where bins[j].weight>0 {
            var closest=Double.infinity,rgb=0
            for i in samples.indices where members[i]==j {
                let d=distance(samples[i].lab,centers[j])
                if d<closest {closest=d;rgb=samples[i].rgb}
            }
            colors.append(ShelfSwatch(rgb:rgb,weight:bins[j].weight/total))
        }
        return colors.sorted{$0.weight==$1.weight ? $0.rgb<$1.rgb:$0.weight>$1.weight}
    }
}

struct ShelfPaletteLoader:View {
    let url:URL
    let close:()->Void
    @State private var swatches=[ShelfSwatch]()
    @State private var error:String?
    var body:some View {
        ZStack {
            InkColor.black
            if swatches.isEmpty {
                VStack(spacing:13) {
                    if let error {
                        Text(error).font(.system(size:16,weight:.medium))
                        Button(orbitText("İskeleye dön","Back to dock"),action:close).foregroundStyle(InkColor.blue)
                    } else {ProgressView().controlSize(.small)}
                }.buttonStyle(.plain).foregroundStyle(InkColor.white).frame(width:270)
            } else {
                ShelfPaletteFace(name:url.lastPathComponent,colors:swatches,close:close,copy:{workCopy($0)})
            }
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
        .task(id:url) {
            swatches=[];error=nil
            let job=Task.detached(priority:.userInitiated){try ShelfPalette.extract(url)}
            do {
                let colors=try await withTaskCancellationHandler(operation:{try await job.value},onCancel:{job.cancel()})
                if !Task.isCancelled {swatches=colors}
            } catch {
                if !Task.isCancelled {self.error=error.localizedDescription}
            }
        }
    }
}

struct ShelfPaletteFace:View {
    typealias C=InkColor
    let name:String
    let colors:[ShelfSwatch]
    let close:()->Void
    let copy:(String)->Void
    @State private var selected:Int?
    @State private var copied:String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var current:ShelfSwatch? {colors.first(where:{$0.id==selected}) ?? colors.first}
    private func copyColor(_ color:ShelfSwatch) {
        selected=color.id
        copy(color.hex)
        copied=color.hex
    }
    var body:some View {
        ZStack {
            C.black
            HStack(spacing:7) {
                Button(action:close) {
                    Image(systemName:"chevron.left").font(.system(size:14,weight:.bold))
                        .frame(width:28,height:28).background(.white.opacity(0.11),in:Circle())
                }.accessibilityLabel(orbitText("İskeleye dön","Back to dock"))
                Text(name).font(.system(size:15,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength:2)
                Image(systemName:"paintpalette.fill").foregroundStyle((current?.color ?? C.white).mix(with:.white,by:0.35))
                    .font(.system(size:18)).accessibilityHidden(true)
            }.frame(width:275).position(x:160,y:30)
            HStack(spacing:5) {
                ForEach(colors) {color in
                    swatch(color,active:color==current)
                }
            }.frame(width:276,height:70).position(x:160,y:83)
            if let current {
                HStack(spacing:8) {
                    Text(current.hex).font(.system(size:16,weight:.semibold,design:.monospaced))
                    Text(String(format:"%.0f%%",100*current.weight)).monospacedDigit()
                        .font(.system(size:13,weight:.medium)).foregroundStyle(C.gray)
                    Spacer(minLength:3)
                    Button {copyColor(current)} label:{
                        HStack(spacing:4) {
                            Image(systemName:copied==current.hex ? "checkmark":"doc.on.doc")
                            Text(copied==current.hex ? orbitText("Kopyalandı","Copied"):orbitText("Kopyala","Copy"))
                        }.font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width:107,height:28).background(.white.opacity(0.11),in:Capsule())
                    }
                }.frame(width:268).position(x:160,y:136)
            }
        }.foregroundStyle(C.white).buttonStyle(InkPress())
            .frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
            .animation(reduced ? nil:.spring(duration:0.26,bounce:0.12),value:selected)
            .task(id:copied) {
                guard copied != nil else{return}
                do {try await Task.sleep(for:.seconds(1.4))} catch{return}
                copied=nil
            }
    }
    private func swatch(_ color:ShelfSwatch,active:Bool)->some View {
        Button {copyColor(color)} label:{
            RoundedRectangle(cornerRadius:13,style:.continuous).fill(color.color)
                .overlay(RoundedRectangle(cornerRadius:13,style:.continuous)
                    .strokeBorder(.white.opacity(active ? 0.45:0.15),lineWidth:1))
                .overlay(alignment:.bottom){
                    if active {
                        Image(systemName:copied==color.hex ? "checkmark":"circle.fill")
                            .font(.system(size:copied==color.hex ? 12:6,weight:.bold))
                            .foregroundStyle(color.legibleInk).frame(height:23)
                    }
                }
                .frame(height:active ? 65:53).frame(height:70)
                .contentShape(Rectangle())
        }.onHover {over in if over {selected=color.id}}
        .accessibilityLabel(orbitText("\(color.hex) kopyala","Copy \(color.hex)"))
        .accessibilityValue(String(format:"%.0f%%",100*color.weight))
        .help(color.hex)
    }
}
