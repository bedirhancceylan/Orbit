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
    struct Preview {
        let image:CGImage
        let colors:[ShelfSwatch]
    }
    static func preview(_ url:URL)throws->Preview {
        guard ShelfMedia.isImage(url) else{throw ShelfMedia.Issue.unsupported}
        let data=try ShelfMedia.read(url)
        try Task.checkCancellation()
        let colors=try colors(in:ShelfMedia.image(data,maxSide:128))
        try Task.checkCancellation()
        return try Preview(image:ShelfMedia.image(data,maxSide:548),colors:colors)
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

struct ShelfPaletteChoice {
    private(set) var selected:Int?
    private(set) var copied:String?

    func current(_ colors:[ShelfSwatch])->ShelfSwatch? {
        colors.first{$0.id==selected} ?? colors.first
    }
    mutating func select(_ swatch:ShelfSwatch) {
        selected=swatch.id
        copied=nil
    }
    mutating func copy(_ colors:[ShelfSwatch],using write:(String)->Bool) {
        guard let swatch=current(colors) else{return}
        copied=write(swatch.hex) ? swatch.hex:nil
    }
    mutating func clearFeedback() {copied=nil}
}

struct ShelfPaletteLoader:View {
    let url:URL
    let close:()->Void
    @State private var preview:ShelfPalette.Preview?
    @State private var problem:ShelfMedia.Issue?
    @State private var attempt=0
    var body:some View {
        ZStack {
            InkColor.black
            if let preview {
                ShelfPaletteFace(name:url.lastPathComponent,colors:preview.colors,image:preview.image,close:close) {hex in
                    let paste=NSPasteboard.general
                    paste.clearContents()
                    return paste.setString(hex,forType:.string)
                }
            } else if let problem {
                VStack(spacing:13) {
                    Text(problem == .invalid ? orbitText("Renk bulunamadı","No colors found"):problem.localizedDescription)
                        .font(.system(size:16,weight:.medium))
                    HStack {
                        Button(orbitText("İskeleye dön","Back to dock"),action:close)
                        Button(orbitText("Tekrar dene","Try again")){attempt+=1}
                    }
                }.foregroundStyle(.white).environment(\.colorScheme,.dark)
            } else {ProgressView().controlSize(.small).lateSign()}
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
        .task(id:attempt) {
            preview=nil;problem=nil
            let job=Task.detached(priority:.userInitiated){try ShelfPalette.preview(url)}
            do {
                let result=try await withTaskCancellationHandler(operation:{try await job.value},onCancel:{job.cancel()})
                if !Task.isCancelled {preview=result}
            } catch {
                if !Task.isCancelled {problem=error as? ShelfMedia.Issue ?? .invalid}
            }
        }
    }
}

struct ShelfPaletteFace:View {
    typealias C=InkColor
    let name:String
    let colors:[ShelfSwatch]
    let image:CGImage
    let close:()->Void
    let copy:(String)->Bool
    @State private var choice=ShelfPaletteChoice()
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var current:ShelfSwatch? {choice.current(colors)}

    var body:some View {
        ZStack {
            C.black
            HStack(spacing:7) {
                Button(action:close) {
                    Image(systemName:"chevron.left").font(.system(size:13,weight:.bold))
                        .frame(width:26,height:26).background(.white.opacity(0.11),in:Circle())
                }.accessibilityLabel(orbitText("İskeleye dön","Back to dock"))
                Text(orbitText("Palet","Palette")).font(.system(size:15,weight:.semibold))
                Spacer(minLength:2)
                Text(name).font(.system(size:12)).foregroundStyle(C.gray)
                    .lineLimit(1).truncationMode(.middle).help(name)
            }.frame(width:268).position(x:160,y:23)
            Image(decorative:image,scale:2).resizable().scaledToFill()
                .frame(width:274,height:49).clipShape(RoundedRectangle(cornerRadius:9))
                .position(x:160,y:64).accessibilityHidden(true)
            HStack(spacing:5) {
                ForEach(colors) {color in
                    swatch(color,active:color==current)
                }
            }.frame(width:274,height:26).position(x:160,y:106)
            if let current {
                HStack(spacing:8) {
                    Text(current.hex).font(.system(size:15,weight:.semibold,design:.monospaced))
                    Text(OrbitFormat.current.percent(100*current.weight)).monospacedDigit()
                        .font(.system(size:12,weight:.medium)).foregroundStyle(C.gray)
                    Spacer(minLength:2)
                    Button {choice.copy(colors,using:copy)} label:{
                        HStack(spacing:4) {
                            Image(systemName:choice.copied==current.hex ? "checkmark":"doc.on.doc")
                            Text(choice.copied==current.hex ? orbitText("Kopyalandı","Copied"):orbitText("HEX kopyala","Copy HEX"))
                        }.font(.system(size:13,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width:118,height:28).background(.white.opacity(0.11),in:Capsule())
                    }
                }.frame(width:268).position(x:160,y:140)
            }
        }.foregroundStyle(C.white).buttonStyle(InkPress())
            .frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
            .animation(reduced ? nil:.spring(duration:0.26,bounce:0.12),value:choice.selected)
            .task(id:choice.copied) {
                guard choice.copied != nil else{return}
                do {try await Task.sleep(for:.seconds(1.4))} catch{return}
                choice.clearFeedback()
            }
    }
    private func swatch(_ color:ShelfSwatch,active:Bool)->some View {
        Button {choice.select(color)} label:{
            RoundedRectangle(cornerRadius:8,style:.continuous).fill(color.color)
                .overlay(RoundedRectangle(cornerRadius:8,style:.continuous)
                    .strokeBorder(.white.opacity(active ? 0.65:0.15),lineWidth:1))
                .overlay {
                    if active {
                        Image(systemName:"checkmark").font(.system(size:12,weight:.bold)).foregroundStyle(color.legibleInk)
                    }
                }
                .frame(height:26).contentShape(Rectangle())
        }.accessibilityLabel(color.hex).accessibilityAddTraits(active ? .isSelected:[])
            .accessibilityValue(OrbitFormat.current.percent(100*color.weight)).help(color.hex)
    }
}
