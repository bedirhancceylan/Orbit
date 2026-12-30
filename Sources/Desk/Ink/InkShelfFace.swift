import SwiftUI

struct InkShelfFace:View {
    typealias C=InkColor
    let items:ShelfItems
    let index:Int
    var thumbnail:NSImage?
    var batch=false
    var receiving=false
    var demo=false
    var interactive=false
    @Environment(\.inkShowcaseActive) private var active
    var action:(ShelfAction)->Void = {_ in}
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover=false

    static var sample:Self {
        let file=orbitText("Zirve","Summit")
        return Self(items:ShelfItems(paths:["/Example/Atlas.pdf","/Example/"+file+".heic","/Example/Map.txt"],
                                     links:[]),index:1,demo:true)
    }
    private var current:URL? {items.urls.indices.contains(index) ? items.urls[index]:nil}
    private var file:Bool {current?.isFileURL==true}
    private var prompt:String {file ? orbitText("Önizle","Preview"):orbitText("Aç","Open")}
    private var raised:Bool { !reduced && (hover || receiving || batch || demo && active) }
    private var dragHint:String {
        batch ? orbitText("Tümünü sürükle","Drag all"):orbitText("Öğeyi sürükle","Drag item")
    }
    var body:some View {
        ZStack {
            C.black
            ShelfPocket(count:items.urls.count,file:current,thumbnail:thumbnail,sample:demo,raised:raised,
                        batch:batch,receiving:receiving)
            .animation(reduced ? nil:.spring(duration:0.39,bounce:0.22),value:raised)
            .animation(reduced ? nil:.smooth(duration:0.22),value:current)
            .animation(reduced ? nil:.smooth(duration:0.22),value:thumbnail)
            .frame(width:142,height:146).contentShape(Rectangle())
            .overlay {
                if interactive,let current {
                    ShelfDrag(urls:batch ? items.urls:[current]) {action(file ? .quickLook:.open)}
                        .widgetInput().help(dragHint)
                }
            }
            .onHover{hover=$0}.accessibilityHidden(true)
            .position(x:84,y:84)
            if receiving || current == nil {
                VStack(alignment:.leading,spacing:10) {
                    Text(receiving ? orbitText("Buraya bırak","Drop here"):orbitText("Dosya veya bağlantı bırak","Drop files or links"))
                        .font(.system(size:19,weight:.semibold)).tracking(-0.35)
                        .lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal:false,vertical:true)
                    if !receiving {
                        control(.add) {
                            Label(orbitText("Dosya ekle","Add files"),systemImage:"plus")
                                .font(.system(size:14,weight:.semibold)).foregroundStyle(C.black)
                                .padding(.horizontal,13).frame(height:33).background(C.blue,in:Capsule())
                        }
                    }
                }.frame(width:140,alignment:.leading).position(x:231,y:84)
            } else {
                HStack(spacing:0) {
                    Text("\(index+1) / \(items.urls.count)").monospacedDigit()
                        .font(.system(size:14,weight:.medium)).foregroundStyle(C.gray)
                        .lineLimit(1).minimumScaleFactor(0.72)
                    Spacer(minLength:0)
                    if items.urls.count>1 {
                        nav("chevron.left",orbitText("Önceki","Previous"),.previous)
                        nav("chevron.right",orbitText("Sonraki","Next"),.next)
                    }
                }.frame(width:141).position(x:231,y:39)
                VStack(alignment:.leading,spacing:3) {
                    Text(batch ? dragHint:items.title(at:index))
                        .font(.system(size:19,weight:.semibold)).tracking(-0.44)
                        .lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.8)
                        .id(batch ? "batch":items.title(at:index))
                    if !file && !batch {
                        Text(orbitText("Geçici bağlantı","Temporary link"))
                            .font(.system(size:12,weight:.medium)).foregroundStyle(C.gray)
                    }
                }.frame(width:140,alignment:.leading).position(x:231,y:78)
                HStack(spacing:5) {
                    control(batch ? .batch:file ? .quickLook:.open) {
                        HStack(spacing:5) {
                            Image(systemName:batch ? "checkmark":file ? "eye":"arrow.up.right")
                                .font(.system(size:13,weight:.semibold))
                            Text(batch ? orbitText("Bitti","Done"):prompt)
                                .font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.78)
                        }.foregroundStyle(C.black).frame(width:99,height:34).background(C.blue,in:Capsule())
                    }
                    if interactive {menu}
                    else {
                        Circle().fill(C.hex(0x242529)).frame(width:34,height:34).inkMenuIcon()
                    }
                }.position(x:230,y:122)
            }
        }.buttonStyle(InkPress()).foregroundStyle(C.white)
        .frame(width:320,height:168)
        .overlay(RoundedRectangle(cornerRadius:36,style:.continuous)
            .strokeBorder(C.blue.opacity(receiving ? 1:0),lineWidth:2.5).allowsHitTesting(false))
        .clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
        .animation(reduced ? nil:.smooth(duration:0.18),value:current)
        .animation(reduced ? nil:.smooth(duration:0.18),value:receiving)
        .allowsHitTesting(!demo).accessibilityHidden(demo)
    }
    @ViewBuilder private func control<Label:View>(_ command:ShelfAction,@ViewBuilder label:()->Label)->some View {
        if interactive {Button {action(command)} label:{label()}}
        else {label()}
    }
    private func nav(_ icon:String,_ name:String,_ direction:ShelfAction)->some View {
        control(direction) {
            Image(systemName:icon).font(.system(size:13,weight:.bold)).foregroundStyle(C.white)
                .frame(width:28,height:28).background(C.hex(0x242529),in:Circle())
                .frame(width:34,height:34).contentShape(Rectangle())
        }.accessibilityLabel(name).help(name)
    }
    private var menu:some View {
        Menu {
            Button(orbitText("Dosya ekle…","Add files…")) {action(.add)}
            if let current,ShelfMedia.isImage(current) {
                Button(orbitText("Palet","Palette")) {action(.palette)}
            }
            if items.urls.contains(where:ShelfPacket.supports) {
                Button(orbitText("PDF Paketi…","PDF Packet…")) {action(.packet)}
            }
            if items.urls.count>1 {
                Button(batch ? orbitText("Tek öğeyi sürükle","Drag one"):orbitText("Tümünü sürükle","Drag all")) {action(.batch)}
            }
            if file {
                Divider()
                Button(orbitText("Aç","Open")) {action(.open)}
                Button(orbitText("Finder’da göster","Show in Finder")) {action(.reveal)}
            }
            Divider()
            Button(orbitText("İskeleden kaldır","Remove from dock")) {action(.remove)}
        } label:{Color.clear.frame(width:34,height:34).contentShape(Circle())}
        .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:34,height:34)
        .background(C.hex(0x242529),in:Circle()).inkMenuIcon()
        .accessibilityLabel(orbitText("İskele seçenekleri","Dock options")).widgetInput()
    }
}

/// The pocket and its paper edges stay in vector space, including at 2×
/// widget scale. Only the selected, local file can supply a real thumbnail.
private struct ShelfPocket:View {
    typealias C=InkColor
    let count:Int
    let file:URL?
    let thumbnail:NSImage?
    let sample:Bool
    let raised:Bool
    let batch:Bool
    let receiving:Bool
    private let plate=RoundedRectangle(cornerRadius:10,style:.continuous)
    private var ext:String {String((file?.pathExtension ?? "").uppercased().prefix(5))}
    var body:some View {
        ZStack {
            Ellipse().fill(C.blue.opacity(raised ? 0.25:0.13)).frame(width:110,height:84)
                .blur(radius:19).offset(y:7)
            back.position(x:71,y:91)
            if count>2 {
                sheet(C.hex(0xff9677),symbol:"text.alignleft")
                    .rotationEffect(.degrees(raised ? -25:-16)).offset(x:raised ? -24:-22,y:raised ? -12:-3)
            }
            if count>1 {
                sheet(C.hex(0xa1f9c5),symbol:"chart.bar.fill")
                    .rotationEffect(.degrees(raised ? 22:14)).offset(x:raised ? 24:22,y:raised ? -15:-6)
            }
            if let file {
                Group {
                    if sample {ShelfLandscape()}
                    else if let thumbnail {
                        Image(nsImage:thumbnail).resizable().scaledToFill().frame(width:74,height:80)
                    } else {
                        VStack(spacing:3) {
                            Image(systemName:file.isFileURL ? "doc.fill":"link").font(.system(size:24,weight:.semibold))
                            if file.isFileURL {Text(ext).font(.system(size:11,weight:.bold))}
                        }.offset(y:-9).foregroundStyle(C.hex(0x203a5c))
                    }
                }.frame(width:74,height:80)
                .background(.linearGradient(colors:[.white,C.hex(0xbad6ff)],startPoint:.top,endPoint:.bottom))
                .clipShape(plate).overlay(plate.strokeBorder(.white.opacity(0.7),lineWidth:2))
                .shadow(color:.black.opacity(0.33),radius:4,x:-2,y:0)
                .rotationEffect(.degrees(raised ? 1:-4)).offset(y:raised ? -22:-14)
            } else {
                Image(systemName:"arrow.down").font(.system(size:36,weight:.bold))
                    .foregroundStyle(C.blue).offset(y:raised ? -30:-37)
            }
            front.position(x:71,y:106)
            Image(systemName:batch ? "square.stack.3d.up.fill":receiving || count==0 ? "plus":"arrow.up.right")
                .font(.system(size:17,weight:.bold)).foregroundStyle(.white.opacity(0.9))
                .shadow(color:.blue.opacity(0.8),radius:1,y:1).position(x:71,y:109)
        }.frame(width:142,height:146)
    }
    private func sheet(_ color:Color,symbol:String)->some View {
        VStack(spacing:6) {
            Image(systemName:symbol).font(.system(size:16,weight:.semibold))
            ForEach(0..<3,id:\.self){i in Capsule().frame(width:i==2 ? 21:34,height:2.5)}
        }.foregroundStyle(.black.opacity(0.33)).frame(width:62,height:72)
            .background(.linearGradient(colors:[color.mix(with:.white,by:0.38),color],startPoint:.top,endPoint:.bottom),in:plate)
            .overlay(plate.strokeBorder(.white.opacity(0.4)))
            .shadow(color:.black.opacity(0.36),radius:3)
    }
    private var back:some View {
        RoundedRectangle(cornerRadius:14,style:.continuous)
            .fill(.linearGradient(colors:[C.hex(0x4abaff),C.hex(0x0b3173)],startPoint:.top,endPoint:.bottom))
            .overlay(RoundedRectangle(cornerRadius:14,style:.continuous).strokeBorder(C.blue))
            .frame(width:117,height:77)
    }
    private var front:some View {
        Canvas {ctx,_ in
            var p=Path()
            p.move(to:CGPoint(x:0,y:10))
            p.addQuadCurve(to:CGPoint(x:10,y:0),control:CGPoint(x:0,y:0))
            p.addLine(to:CGPoint(x:43,y:0))
            p.addCurve(to:CGPoint(x:62,y:8),control1:CGPoint(x:54,y:0),control2:CGPoint(x:51,y:8))
            p.addLine(to:CGPoint(x:114,y:8))
            p.addQuadCurve(to:CGPoint(x:124,y:18),control:CGPoint(x:124,y:8))
            p.addLine(to:CGPoint(x:121,y:48))
            p.addQuadCurve(to:CGPoint(x:108,y:60),control:CGPoint(x:119,y:60))
            p.addLine(to:CGPoint(x:16,y:60))
            p.addQuadCurve(to:CGPoint(x:3,y:48),control:CGPoint(x:5,y:60))
            p.closeSubpath()
            let d=InkDrawing(ctx:ctx,time:0)
            d.ctx.fill(p,with:d.gradient(3,61,[C.hex(0x83daff),C.hex(0x359dff),C.hex(0x1552c6)]))
            var rib=d.ctx
            rib.clip(to:p)
            let detail=InkDrawing(ctx:rib,time:0)
            for x in stride(from:0.0,to:125,by:3.1) {
                detail.line(x,1,x+2,60,.white.opacity(0.12),0.75)
                detail.line(x+1,1,x+3,60,C.black.opacity(0.06),0.75)
            }
            d.ctx.stroke(p,with:d.gradient(1,57,[.white.opacity(0.85),C.hex(0x69c6ff)]),lineWidth:1.15)
        }.frame(width:124,height:61)
    }
}

// Original, fictional cover used exclusively by the catalogue.
private struct ShelfLandscape:View {
    typealias C=InkColor
    var body:some View {
        Canvas {ctx,size in
            let d=InkDrawing(ctx:ctx,time:0)
            d.fill(.init(origin:.zero,size:size),0,d.gradient(0,52,[C.hex(0x8869e3),C.hex(0xff91a1),C.hex(0xffbd70)]))
            d.dot(46,29,13,C.hex(0xffefb0))
            for step in 0...4 {
                d.line(29,31+Double(step)*2,63,31+Double(step)*2,C.hex(0xffb573),0.6)
            }
            let shades=[0xbc5987,0x843c78,0x4f306f,0x2d2151]
            for i in 0..<4 {
                let n=Double(i)
                var points:[(Double,Double)]=[(0,80)]
                for x in stride(from:0.0,through:76,by:2) {
                    let ridge=sin(x*0.088+1.4*n)*6+cos(x*0.17+n)*3
                    points.append((x,36+5*n+ridge+d.random(x+n)*3))
                }
                points.append((76,80))
                d.polygon(points,.color(C.hex(shades[i])))
            }
            d.dot(17,16,1,.white.opacity(0.96));d.dot(26,21,0.7,.white.opacity(0.7))
        }
    }
}

extension EnvironmentValues {
    @Entry var inkShowcaseActive=false
}

struct InkPress:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration)->some View {
        configuration.label.opacity(configuration.isPressed ? 0.76:1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.94:1)
            .animation(reduced ? nil:.snappy(duration:0.15),value:configuration.isPressed)
    }
}
