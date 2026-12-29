import SwiftUI

extension InkDesign {
    static let key="orbitInk"
    var panel:PanelID {
        switch self {
        case .tasks:return .three
        case .today:return .friends
        case .upcoming:return .calendar
        case .timer,.study:return .timer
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
        let terms:[Self:String]=[.tasks:"Bugünün Üçü Today's Three",.study:"Ders Odak Study Focus",
            .upcoming:"Sıradaki ve Teslimler Upcoming & Deadlines",.today:"Bugünkü çalışma Study today",
            .rain:"Yağış tahmini Rain Forecast",.battery:"Pil Battery",.music:"Müzik Music Player",
            .network:"Ağ etkinliği Network Activity",.limits:"AI Limitleri AI Limits",
            .shuttle:"Kampüs servisi Campus Shuttle",.cpu:"CPU ve Bellek CPU & Memory"]
        return PanelID.normalized("Ink 01 "+(terms[self] ?? name)+" "+name+" "+rawValue)
    }
    static func resolve(_ panel:PanelID?,_ options:[String:String])->Self? {
        guard options[key]=="1",let panel else{return nil}
        if panel == .calendar && options["orbitMode"] != "upcoming" {return nil}
        if panel == .timer {return options["orbitMode"]=="focus" ? .study:.timer}
        return allCases.first{$0.panel == panel}
    }
    func draft(_ desk:Desktop)->Tile {
        let tile=desk.draft(panel)
        tile.options[Self.key]="1"
        if panel == .timer {tile.timer.configure(seconds:1500)}
        if self == .study {tile.setMode("focus");tile.configureStudy(work:1500,rest:300)}
        if self == .upcoming {tile.setMode("upcoming")}
        return tile
    }
}

extension Tile {
    var inkDesign:InkDesign? {InkDesign.resolve(panel,options)}
    var supportsInk:Bool {InkDesign.allCases.contains{$0.panel==panel}}
    var cardRadius:CGFloat {inkDesign == nil ? Metrics.radius(size):36}
}

struct InkCollection:View {
    @ObservedObject var desk:Desktop
    var width:CGFloat
    @Binding var selection:Int
    @State private var hover:InkDesign?
    @State private var confirm=false
    private var columns:Int {width<600 ? 1:2}
    private var edge:CGFloat {max(176,min(432,(width-22*CGFloat(columns-1))/CGFloat(columns)))}
    var body:some View {
        VStack(alignment:.leading,spacing:17) {
            HStack(alignment:.firstTextBaseline,spacing:8) {
                Text(orbitText("Seçki","Collection")).font(.system(size:35,weight:.bold)).tracking(-1.2)
                Spacer()
                Text(orbitText("12 kart · Örnek veriler","12 cards · Sample data")).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                Text(orbitText("Çalışma","Study")).font(.system(size:19,weight:.semibold))
                Spacer()
                Button {confirm=true} label:{
                    Label(orbitText("Dördünü ekle","Add all four"),systemImage:"plus")
                        .font(.system(size:13,weight:.semibold)).foregroundStyle(.white)
                        .padding(.horizontal,14).frame(height:34).background(Color.rgb(0x191b20),in:RoundedRectangle(cornerRadius:10))
                        .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(.white.opacity(0.22)))
                }.buttonStyle(.plain)
                    .disabled(!desk.writable || desk.arranging || desk.placement != nil)
                    .confirmationDialog(orbitText("Dört çalışma kartı bu profile eklensin mi?","Add four study cards to this profile?"),isPresented:$confirm){
                        Button(orbitText("Düzeni ekle","Add layout")){desk.addInkWork()}
                        Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
                    } message:{Text(orbitText("Mevcut kartların yerleri korunur. Yalnızca eksik kartlar eklenir.","Keeps existing positions and only adds missing cards."))}
            }
            section(InkDesign.work)
            Divider().padding(.vertical,8)
            Text(orbitText("Günlük ve sistem","Everyday and system")).font(.system(size:19,weight:.semibold))
            section(Array(InkDesign.allCases.dropFirst(InkDesign.work.count)))
        }.frame(width:CGFloat(columns)*edge+22*CGFloat(columns-1))
        .frame(maxWidth:.infinity).padding(.top,9)
    }
    private func section(_ designs:[InkDesign])->some View {
        LazyVGrid(columns:Array(repeating:GridItem(.fixed(edge),spacing:22),count:columns),spacing:18) {
            ForEach(designs) {kind in
                cell(kind,selected:InkDesign.allCases.firstIndex(of:kind)==selection || desk.editing?.inkDesign==kind).id(kind)
            }
        }
    }
    private func cell(_ kind:InkDesign,selected:Bool)->some View {
        let scale=edge/320, key="ink."+kind.rawValue
        let entry=CatalogEntry.ink(kind),favorite=entry.isFavorite(desk.board)
        return VStack(spacing:6) {
            CatalogButton(desk:desk,key:key,source:{kind.draft(desk)}) {
                InkPreview(design:kind,active:hover.map{$0==kind} ?? selected).allowsHitTesting(false)
                    .accessibilityHidden(true).scaleEffect(scale).frame(width:edge,height:168*scale)
                    .shadow(color:.black.opacity(0.10),radius:5,y:4)
                    .overlay(RoundedRectangle(cornerRadius:36*scale,style:.continuous)
                        .strokeBorder(selected ? Color.accentColor:Color.clear,lineWidth:3))
                    .contentShape(Rectangle())
            }.onHover{inside in if inside {hover=kind} else if hover==kind {hover=nil}}.accessibilityLabel(kind.name + orbitText(" önizlemesi"," preview"))
            HStack(spacing:5) {
                CatalogButton(desk:desk,key:key+".title",source:{kind.draft(desk)}) {
                    Text(kind.name).font(.system(size:14,weight:.semibold)).lineLimit(1)
                        .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }
                Button {entry.toggleFavorite(in:desk)} label:{
                    Image(systemName:favorite ? "star.fill":"star")
                        .foregroundStyle(favorite ? Color.orange:Color.secondary).frame(width:30,height:30)
                }.disabled(!desk.writable).help(orbitText("Favoriler","Favorites")).accessibilityLabel(orbitText("Favoriler","Favorites"))
                Button {desk.pin(kind.draft(desk))} label:{
                    Image(systemName:"plus").font(.system(size:14,weight:.semibold))
                        .frame(width:28,height:28).background(.primary.opacity(0.085),in:Circle())
                }.help(orbitText("Masaüstüne ekle","Add to desktop")).disabled(!desk.writable)
                    .accessibilityLabel(kind.name+orbitText(" masaüstüne ekle"," add to desktop"))
            }.padding(.horizontal,6)
        }.buttonStyle(.plain)
    }
}

struct InkPreview:View {
    let design:InkDesign
    let active:Bool
    @State private var visible=false
    var body:some View {
        InkMotion(state:design.sample,visible:visible && active,preview:true)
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
