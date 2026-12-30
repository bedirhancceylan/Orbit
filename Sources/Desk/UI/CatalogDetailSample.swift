import SwiftUI

/// Read-only fixtures. Built only by the single-card preview, never a placed tile.
struct CatalogDetailSample:View {
    let entry:CatalogEntry
    let kind:Kind
    let size:CGSize
    let radius:CGFloat
    static let wide:Set<Kind>=[.trash,.appTime,.speedTest,.breathe,.water,.password]
    static let square:Set<Kind>=[.reminders,.github,.pulls,.compare,.revenue,.calculator,
        .news,.git,.note,.reading,.clipboard,.dropZone,.folder,.apps,.home,.shortcut,.uptime,.terminal,.photos,.mirror,.web,.dropTools]
    static func supports(_ entry:CatalogEntry)->Bool {
        if case .panel(.friends)=entry {return true}
        guard case .tool(let kind)=entry else{return false}
        return wide.contains(kind) || square.contains(kind)
    }
    private let ink=Color.rgb(0x090b10), soft=Color.rgb(0xbbc2cf)
    private let mint=Color.rgb(0x7cf2c4),rose=Color.rgb(0xff839d),gold=Color.rgb(0xffd779)
    private var format:OrbitFormat {OrbitFormat.current}
    private func fixture(_ hour:Int,_ minute:Int)->Date {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        return cal.date(from:.init(year:2026,month:12,day:29,hour:hour,minute:minute)) ?? Date(timeIntervalSinceReferenceDate:0)
    }
    private func row(_ symbol:String,_ value:String,_ note:String,_ tint:Color)->some View {
        HStack(spacing:16) {
            Image(systemName:symbol).font(.system(size:23,weight:.medium)).foregroundStyle(tint)
                .frame(width:48,height:48).background(tint.opacity(0.1),in:RoundedRectangle(cornerRadius:15))
            VStack(alignment:.leading,spacing:5) {
                Text(value).font(.system(size:23,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.67)
                Text(note).font(.system(size:16,weight:.medium)).foregroundStyle(soft)
            }
            Spacer(minLength:0)
        }
    }
    private func title(_ icon:String,_ text:String,_ tint:Color)->some View {
        Label(text,systemImage:icon).font(.system(size:20,weight:.semibold)).foregroundStyle(tint)
    }
    private func metric(_ label:String,_ amount:String,_ tint:Color)->some View {
        HStack {
            Text(label).foregroundStyle(soft).font(.title3)
            Spacer()
            Text(amount).font(.system(size:35,weight:.bold)).foregroundStyle(tint)
        }
    }
    private func stack(_ names:[String],_ icons:[String])->some View {
        ForEach(names.indices,id:\.self) { index in
            Label(names[index],systemImage:icons[index])
                .font(.system(size:19,weight:.medium)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,17).frame(height:57)
                .background([rose,mint,Color.cyan][index].opacity(0.11),in:RoundedRectangle(cornerRadius:15))
        }
    }
    private func grid(_ names:[String],_ icons:[String],columns:Int)->some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:10),count:columns),spacing:18) {
            ForEach(names.indices,id:\.self) { index in
                let color=[mint,gold,Color.indigo,rose,Color.orange,Color.cyan][index]
                VStack(spacing:9) {
                    Image(systemName:icons[index]).font(.system(size:29,weight:.medium))
                        .foregroundStyle(color).frame(width:73,height:73)
                        .background(color.opacity(0.18),in:RoundedRectangle(cornerRadius:21))
                    Text(names[index]).font(.system(size:16,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    if kind == .apps { Circle().fill(index==0 ? mint:.clear).frame(width:6,height:6) }
                }
            }
        }
    }
    @ViewBuilder private var squareBody:some View {
        switch kind {
        case .news:
            title("newspaper",orbitText("Kampüs Bülteni","Campus Bulletin"),mint)
            Text(orbitText("Kış sergisi kapılarını açtı","Winter exhibit opens today"))
                .font(.system(size:31,weight:.bold,design:.serif)).fixedSize(horizontal:false,vertical:true)
            Spacer()
            Divider()
            Text(orbitText("Yeni dönem takvimi","New term calendar")).font(.title3.bold())
            Text(orbitText("Kütüphane saatleri","Library hours")).font(.title3).foregroundStyle(soft)
        case .git:
            title("arrow.triangle.branch","feature/atlas",mint)
            Spacer()
            metric("Staged","3",mint)
            metric("Untracked","2",soft)
            metric(orbitText("Çakışma","Conflict"),"1",rose)
        case .note:
            title("note.text",orbitText("Atölye notları","Studio notes"),gold)
            Divider()
            Text(orbitText("Sergi afişini bitir.","Finish the poster.")).font(.title2.bold())
            Text(orbitText("Baskı için iki renk seç.","Pick two colors for print.")).font(.title2)
            Spacer()
        case .reading:
            title("books.vertical",orbitText("Okuma listesi","Reading list"),soft)
            Spacer()
            row("sun.max.fill",orbitText("Gün ışığında renk","Color in daylight"),"example.org/light",mint)
            Divider()
            row("building.2.fill",orbitText("Kent çizimleri","City sketches"),"example.org/city",gold)
        case .clipboard:
            title("clipboard",orbitText("Pano geçmişi","Clipboard history"),mint)
            Spacer()
            stack([orbitText("Tasarım taslağı","Design draft"),"example.org",orbitText("Yarın ","Tomorrow ")+format.time(fixture(10,0),zone:.gmt)],
                  ["text.alignleft","link","calendar"])
        case .dropZone:
            title("tray",orbitText("Dosya rafı","File shelf"),soft)
            Spacer()
            stack([orbitText("Taslak.pdf","Draft.pdf"),orbitText("Deney.csv","Data.csv"),orbitText("Kıyı.jpg","Coast.jpg")],
                  ["doc.richtext","tablecells","photo"])
        case .folder:
            title("folder.fill",orbitText("Stüdyo","Studio"),.cyan)
            Spacer()
            stack([orbitText("Sunum.pdf","Slides.pdf"),"Atlas.png",orbitText("Notlar.txt","Notes.txt")],
                  ["doc.richtext","photo","doc.text"])
        case .apps:
            let names=[orbitText("Çizim","Sketch"),orbitText("Kamera","Camera"),orbitText("Ses","Audio")]
            grid(names,["pencil.and.outline","camera.fill","waveform"],columns:3)
        case .home:
            let names=[orbitText("Masa","Desk"),orbitText("Salon","Lounge"),orbitText("Gece","Night"),
                       orbitText("Perde","Curtain"),orbitText("Kahve","Coffee"),orbitText("Ev","Home")]
            grid(names,["lamp.desk.fill","sofa.fill","moon.fill","curtains.closed","cup.and.saucer.fill","house.fill"],columns:3)
        case .shortcut:
            let names=[orbitText("Odak","Focus"),orbitText("Akşam","Evening"),orbitText("Not al","Note"),orbitText("Sunum","Present")]
            grid(names,["scope","moon.stars","note.text","rectangle.on.rectangle"],columns:2)
            HStack(spacing:7) {
                Circle().fill(.white).frame(width:7,height:7)
                Circle().fill(soft.opacity(0.38)).frame(width:7,height:7)
            }.frame(maxWidth:.infinity)
        case .uptime:
            title("network","example.org",soft)
            Text("200 OK").font(.system(size:50,weight:.bold)).foregroundStyle(mint)
            Text(orbitText("Son kontrol","Last check")+" · "+format.time(fixture(14,5),zone:.gmt)).foregroundStyle(soft)
            Spacer()
            HStack(alignment:.bottom,spacing:4) {
                ForEach(0..<24,id:\.self) { n in
                    let missing=n==9 || n==10
                    Capsule().fill(missing ? .clear:(n==6 || n==14 ? rose:mint))
                        .frame(height:65)
                }
            }
        case .terminal:
            title("terminal","cal",mint)
            let jan=Date(timeIntervalSince1970:1798761600)
            Text(format.date(jan,zone:.gmt,template:"MMMM y")).font(.title2.bold())
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:7),spacing:6) {
                ForEach(format.english ? ["Su","Mo","Tu","We","Th","Fr","Sa"]:["Pa","Pt","Sa","Ça","Pe","Cu","Ct"],id:\.self) {Text($0).foregroundStyle(mint)}
                ForEach(0..<36,id:\.self) { i in Text(i<5 ? " ":String(i-4)) }
            }.font(.system(size:14,weight:.medium,design:.monospaced))
            Text(orbitText("Son çıktı","Last run")+" · "+format.time(fixture(14,5),zone:.gmt)).foregroundStyle(soft)
        case .reminders:
            title("calendar",format.date(fixture(0,0),zone:.gmt,template:"EEEE d MMMM"),gold)
            Spacer()
            row("circle",orbitText("Kitabı iade et","Return book"),format.time(fixture(16,0),zone:.gmt),gold)
            Divider()
            row("circle",orbitText("Çiçekleri sula","Water plants"),format.time(fixture(18,30),zone:.gmt),gold)
        case .github:
            title("book.closed","studio/atlas",mint)
            Label("main",systemImage:"arrow.triangle.branch").foregroundStyle(soft)
            Spacer()
            HStack(spacing:36) {
                Label("128",systemImage:"star.fill").foregroundStyle(gold)
                Label("16",systemImage:"arrow.triangle.branch").foregroundStyle(mint)
            }.font(.system(size:32,weight:.bold))
            Divider()
            row("circle.circle",orbitText("Harita kontrastı","Improve map contrast"),"#37",mint)
        case .pulls:
            title("arrow.triangle.pull","studio/atlas",mint)
            Spacer()
            row("arrow.triangle.pull",orbitText("Hafta görünümü","Week view"),"#48 · "+orbitText("Açık","Open"),mint)
            Divider()
            row("arrow.triangle.pull",orbitText("Saat dilimi","Time zone"),"#46 · "+orbitText("Taslak","Draft"),soft)
        case .compare:
            title("text.alignleft",orbitText("Satır 8","Line 8"),soft)
            Text(orbitText("1 fark","1 change")).font(.system(size:37,weight:.bold))
            Spacer()
            ForEach([12,16],id:\.self) { number in
                let color=number==12 ? rose:mint
                Text((number==12 ? "−":"+")+"  let size = \(number)")
                    .font(.system(size:22,weight:.semibold,design:.monospaced)).foregroundStyle(color)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(16)
                    .background(color.opacity(0.12),in:RoundedRectangle(cornerRadius:14))
            }
        case .revenue:
            title("calendar",format.date(fixture(0,0),zone:.gmt,template:"MMMM y"),soft)
            HStack(alignment:.firstTextBaseline) {
                Text("75").font(.system(size:64,weight:.bold))
                Text("TRY").font(.title2.bold())
                Spacer()
                Text("Net").foregroundStyle(soft)
            }
            Spacer()
            ForEach([100,25],id:\.self) { n in
                let color=n==100 ? mint:rose
                VStack(spacing:9) {
                    HStack {Text(n==100 ? orbitText("Brüt","Gross"):orbitText("İade","Refund"));Spacer();Text(n==100 ? "+100 TRY":"−25 TRY")}
                    GeometryReader { g in
                        Capsule().fill(color).frame(width:g.size.width*CGFloat(n)/100)
                    }.frame(height:9)
                }.font(.system(size:17,weight:.semibold)).foregroundStyle(color)
            }
        case .calculator:
            title("percent",orbitText("Yüzde ekle","Add a percentage"),gold)
            Spacer()
            Text("200 + 10%").font(.system(size:39,weight:.medium)).foregroundStyle(soft)
            Divider()
            HStack {
                Text("=").foregroundStyle(gold)
                Spacer()
                Text("220")
            }.font(.system(size:74,weight:.bold,design:.rounded))
        default:EmptyView()
        }
    }
    var body:some View {
        Group {
            if case .panel(.friends)=entry {
                CatalogStudyArt(entry:entry).frame(width:320,height:204).scaleEffect(size.width/320)
            } else if kind == .photos {
                CatalogToolArt(entry:entry).scaleEffect(size.height/168).offset(x:size.width*0.125)
                    .frame(width:size.width,height:size.height).clipped()
                    .overlay(alignment:.topTrailing) {
                        Text("3 / 12").font(.headline).padding(.horizontal,12).padding(.vertical,7)
                            .background(ink.opacity(0.7),in:Capsule()).padding(22)
                    }
            } else if kind == .mirror {
                VStack(spacing:20) {
                    CatalogToolArt(entry:entry).offset(x:-67)
                        .frame(width:136,height:155).clipped().scaleEffect(1.32).frame(height:213)
                    Label(orbitText("Kamera kapalı","Camera off"),systemImage:"video.slash")
                        .font(.title2.weight(.semibold)).foregroundStyle(soft)
                }
            } else if kind == .web {
                CatalogToolArt(entry:entry,detail:true)
            } else if kind == .dropTools {
                VStack(alignment:.leading,spacing:23) {
                    title("photo",orbitText("Boyutlandır","Resize image"),mint)
                    CatalogToolArt(entry:entry,detail:true).scaleEffect(1.06)
                    HStack {
                        Text("4:3")
                        Spacer()
                        Text(orbitText("Ölçek %50","Scale 50%"))
                    }.foregroundStyle(soft)
                }.frame(width:298)
            } else if Self.wide.contains(kind) {
                let scale=min(size.width/320,size.height/168)
                CatalogArtwork(entry:entry).scaleEffect(scale)
            } else {
                VStack(alignment:.leading,spacing:20) {squareBody}
                    .padding(30).frame(width:352,height:352)
                    .scaleEffect(min(size.width,size.height)/352)
            }
        }
        .frame(width:size.width,height:size.height)
        .environment(\.catalogPulse,0).environment(\.inkShowcaseActive,false)
        .environment(\.colorScheme,.dark).foregroundStyle(.white)
        .background(ink).clipShape(RoundedRectangle(cornerRadius:radius,style:.continuous))
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}
