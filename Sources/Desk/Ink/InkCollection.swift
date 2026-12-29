import SwiftUI

extension InkDesign {
    static let key="orbitInk"
    var panel:PanelID {
        switch self {
        case .overlap:return .clock
        case .shelf,.lens:return .files
        case .tasks:return .three
        case .today:return .friends
        case .upcoming:return .calendar
        case .timer,.study,.gap:return .timer
        case .battery:return .batteries
        case .rain:return .weather
        case .music:return .music
        case .cpu:return .cpu
        case .shuttle:return .shuttle
        case .limits:return .limits
        case .network:return .network
        }
    }
    var searchKey:String {
        let terms:[Self:String]=[.timer:"Sayaç Zamanlayıcı Timer",
            .overlap:"Ortak Saat Shared Hours Time Overlap world clock saat dilimi şehir meeting timezone ortak zaman dünya",
            .lens:"Metin Merceği Text Lens yazı görsel scan image PDF OCR text extract",
            .shelf:"Dosya İskelesi File Dock park raf shelf bağlantı link Quick Look Finder",
            .gap:"Boşluğum Focus Window serbest zaman free time takvim calendar odak ajanda agenda",.tasks:"Bugünün Üçü Today's Three",.study:"Ders Odak Study Focus",
            .upcoming:"Sıradaki ve Teslimler Upcoming & Deadlines",.today:"Bugünkü çalışma Study today",
            .rain:"Yağış tahmini Rain Forecast",.battery:"Pil Battery",.music:"Müzik Music Player",
            .network:"Ağ etkinliği Network Activity",.limits:"AI Limitleri AI Limits",
            .shuttle:"Kampüs servisi Campus Shuttle",.cpu:"CPU ve Bellek CPU & Memory"]
        return PanelID.normalized("Ink 01 "+(terms[self] ?? name)+" "+name+" "+rawValue)
    }
    static func resolve(_ panel:PanelID?,_ options:[String:String])->Self? {
        guard options[key]=="1",let panel else{return nil}
        if panel == .clock {return options["orbitMode"]=="overlap" ? .overlap:nil}
        if panel == .files && options["orbitLens"]=="1" {return .lens}
        if panel == .calendar && options["orbitMode"] != "upcoming" {return nil}
        if panel == .timer && options["orbitMode"]=="focus" && options["orbitGap"]=="1" {return .gap}
        if panel == .timer {return options["orbitMode"]=="focus" ? .study:.timer}
        return allCases.first{$0.panel == panel}
    }
    func draft(_ desk:Desktop)->Tile {
        let tile=desk.draft(panel)
        tile.options[Self.key]="1"
        if panel == .timer {tile.timer.configure(seconds:1500)}
        if self == .overlap {tile.options["orbitMode"]="overlap"}
        if self == .lens {tile.options["orbitLens"]="1"}
        if self == .gap {tile.options["orbitGap"]="1"}
        if self == .study || self == .gap {tile.setMode("focus");tile.configureStudy(work:1500,rest:300)}
        if self == .upcoming {tile.setMode("upcoming")}
        return tile
    }
}

extension Tile {
    var inkDesign:InkDesign? {InkDesign.resolve(panel,options)}
    var supportsInk:Bool {InkDesign.allCases.contains{$0.panel==panel}}
    var cardRadius:CGFloat {inkDesign == nil ? Metrics.radius(size):36}
}

enum CollectionSection:Int,Identifiable,CaseIterable {
    case work,discover,daily,system
    var id:Self {self}
    var title:String {
        switch self {
        case .discover:return orbitText("Yeni","New")
        case .work:return orbitText("Çalışma","Study")
        case .daily:return orbitText("Günlük","Everyday")
        case .system:return orbitText("Sistem","System")
        }
    }
    var cards:[InkDesign] {
        switch self {
        case .discover:return [.gap,.shelf,.lens,.overlap]
        case .work:return InkDesign.work
        case .daily:return [.timer,.rain,.music,.shuttle]
        case .system:return [.cpu,.network,.battery,.limits]
        }
    }
}

struct InkCollection:View {
    @ObservedObject var desk:Desktop
    let width:CGFloat
    let designs:[InkDesign]
    let selection:CatalogEntry?
    private var columns:Int {width<550 || designs.count==1 ? 1:2}
    private var edge:CGFloat {min(320,floor((width-26*CGFloat(columns-1))/CGFloat(columns)))}
    var body:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.fixed(edge),spacing:26),count:columns),spacing:22) {
            ForEach(designs) {kind in
                cell(kind).id(CatalogEntry.ink(kind))
            }
        }.frame(maxWidth:.infinity)
    }
    private func cell(_ kind:InkDesign)->some View {
        let scale=edge/320,entry=CatalogEntry.ink(kind)
        let selected=entry==selection || entry.matches(desk.editing)
        return VStack(spacing:8) {
            CatalogButton(desk:desk,key:"thumbnail."+entry.dragKey,source:{kind.draft(desk)}) {
                InkPreview(design:kind,active:desk.editing==nil).allowsHitTesting(false)
                    .accessibilityHidden(true).scaleEffect(scale).frame(width:edge,height:168*scale)
                    .overlay(RoundedRectangle(cornerRadius:36*scale,style:.continuous)
                        .strokeBorder(selected ? Color.accentColor:Color.clear,lineWidth:3))
                    .contentShape(Rectangle())
            }.accessibilityLabel(kind.name + orbitText(" önizlemesi"," preview"))
            HStack(spacing:5) {
                CatalogButton(desk:desk,key:entry.dragKey+".title",source:{kind.draft(desk)}) {
                    Text(kind.name).font(.system(size:14,weight:.semibold)).lineLimit(1)
                        .minimumScaleFactor(0.92).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }
                CatalogActions(desk:desk,entry:entry,group:.all)
            }.padding(.horizontal,5)
        }.buttonStyle(.plain)
    }
}

struct CatalogActions:View {
    @ObservedObject var desk:Desktop
    let entry:CatalogEntry
    let group:OrbitTab
    var body:some View {
        let favorite=entry.isFavorite(desk.board)
        let star=favorite ? orbitText("Favorilerden çıkar","Remove from favorites"):orbitText("Favorilere ekle","Add to favorites")
        let add=orbitText("Masaüstüne ekle","Add to desktop")
        Button {entry.toggleFavorite(in:desk)} label:{
            Image(systemName:favorite ? "star.fill":"star")
                .foregroundStyle(favorite ? Color.orange:Color.secondary)
                .frame(width:30,height:30).contentShape(Rectangle())
        }.disabled(!desk.writable).help(star).accessibilityLabel(entry.name+", "+star)
        Button {desk.pin(entry.draft(in:desk,group:group))} label:{
            Image(systemName:"plus").font(.system(size:13,weight:.bold))
                .frame(width:28,height:28).background(.primary.opacity(0.08),in:Circle())
        }.help(add).disabled(!desk.writable || desk.arranging || desk.placement != nil)
            .accessibilityLabel(entry.name+", "+add)
    }
}

struct InkPreview:View {
    let design:InkDesign
    let active:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var visible=false
    var body:some View {
        InkMotion(state:design == .study ? .timer(left:1287,total:1500,running:true,caption:orbitText("Fizik","Physics"),study:true,rest:false,canSet:false):design.sample,
                  visible:visible && active,preview:true)
            .environment(\.inkShowcaseActive,visible && active && !reduced)
            .background(MeterVisibility(visible:$visible))
            .onDisappear {visible=false}
    }
}

extension Desktop {
    func planInkWork(in area:CGRect,avoiding obstacles:[CGRect],density:CGFloat=1)->[Tile]? {
        let existing=Set(current.placements.compactMap{item($0.id)?.inkDesign})
        var boxes=obstacles,plan=[Tile]()
        for (index,kind) in InkDesign.work.enumerated() where !existing.contains(kind) {
            let tile=Tile(kind.draft(self).record),size=tile.windowSize
            let preferred=CGPoint(x:area.minX+16+CGFloat(index%2)*(size.width+12),
                                  y:area.maxY-16-size.height-CGFloat(index/2)*(size.height+12))
            let slots=FreePlacement(in:area,size:size,avoiding:boxes,density:density)
            guard let point=slots.nearest(to:preferred) else{return nil}
            tile.origin=point
            boxes.append(CGRect(origin:point,size:size))
            plan.append(tile)
        }
        return plan
    }
    func addInkWork() {
        guard writable,!quitting,!arranging,placement==nil,let screen=preferredDisplay else{return}
        iconProtection.refresh()
        var obstacles=iconProtection.rects
        for tile in visibleItems {
            if let panel=panels[tile.id],panel.canFit {obstacles+=panel.footprints}
            else {obstacles.append(CGRect(origin:tile.origin,size:tile.windowSize))}
        }
        guard let plan=planInkWork(in:screen.visibleFrame,avoiding:obstacles,density:screen.backingScaleFactor) else {noRoom();return}
        guard !plan.isEmpty else {
            message=orbitText("Dört çalışma kartı zaten bu profilde.","This profile already contains all four study cards.")
            return
        }
        rememberLayout()
        if preferences.hidden {toggleVisibility()}
        for tile in plan {install(tile)}
        tick()
        flush()
        if failure==nil {message=orbitText("Çalışma düzeni eklendi.","Study layout added.")}
    }
}
