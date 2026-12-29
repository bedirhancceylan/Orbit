import AppKit
import SwiftUI

struct OrbitBackdrop:View {
    var mode=0
    var body:some View {
        Canvas { ctx,size in
            let w=size.width,h=size.height
            let sets=[[0x111332,0x3a359a,0xa34de6,0x407fff],[0x111738,0x194194,0x397bf4,0x46d6d5],
                      [0x271431,0x6b275d,0xed6a79,0xfbba75],[0x111933,0x233462,0x5570c7,0x9c77eb],
                      [0x151632,0x2b306e,0x8d67ed,0xe096dd],[0x06223b,0x15537c,0x3da0a6,0x5285f2]]
            let c=sets[mode%sets.count].map(Color.rgb)
            let all=Path(CGRect(origin:.zero,size:size))
            ctx.fill(all,with:.linearGradient(Gradient(colors:[c[0],c[1]]),startPoint:CGPoint(x:0,y:h*0.4),endPoint:CGPoint(x:w,y:h)))
            let center=CGPoint(x:w*0.76,y:h*0.75)
            ctx.fill(all,with:.radialGradient(Gradient(colors:[c[3],c[2].opacity(0.63),c[2].opacity(0)]),center:center,startRadius:0,endRadius:max(w*0.56,h*0.88)))
            for i in 0..<Int(w/5) {
                let x=CGFloat((i*163+77)%467)/467*w,y=CGFloat((i*i*113+59)%389)/389*h*0.84
                let d=CGFloat(i%6==0 ? 1.7:0.95)
                ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:d,height:d)),with:.color(.white.opacity(i%4==0 ? 0.7:0.32)))
            }
            for i in 0...3 {
                let t=CGFloat(i)
                var p=Path()
                p.move(to:CGPoint(x:-1,y:h*(0.82-t*0.09)))
                p.addCurve(to:CGPoint(x:w+1,y:h*(0.16+t*0.27)),control1:CGPoint(x:w*0.35,y:h*(1.11-t*0.14)),control2:CGPoint(x:w*(0.61+t*0.05),y:h*(0.05+t*0.45)))
                p.addLine(to:CGPoint(x:w+1,y:h+1));p.addLine(to:CGPoint(x:-1,y:h+1))
                ctx.fill(p,with:.linearGradient(Gradient(colors:[c[0].opacity(0.5),c[1].opacity(0.55),c[i%2+2].opacity(0.76)]),startPoint:CGPoint(x:w*0.16,y:h),endPoint:CGPoint(x:w,y:h*0.36)))
                ctx.stroke(p,with:.color(.white.opacity(0.17)),lineWidth:0.8)
            }
        }.accessibilityHidden(true)
    }
}

struct Library:View {
    @ObservedObject var desk:Desktop
    @State private var index = -1
    @State private var expanded=false
    @FocusState private var searching:Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var ink:Bool {desk.inkCollection && desk.tab == .all && desk.query.isEmpty}
    private var choices:[CatalogEntry] {desk.displayedCatalog(desk.query,group:desk.tab,expanded:expanded)}
    private var placedResults:[Tile] {
        let key=PanelID.normalized(desk.query.trimmingCharacters(in:.whitespacesAndNewlines))
        return desk.items.filter { $0.catalogMatches(key) }
    }
    private func count(_ tab:OrbitTab)->Int {
        switch tab {
        case .favorites:return desk.catalog("",group:.favorites).count
        case .desktop:return desk.current.placements.count
        default:return desk.displayedCatalog("",group:tab,expanded:tab==desk.tab && expanded).count
        }
    }
    var body:some View {
        GeometryReader{proxy in
            let narrow=proxy.size.width<984
            let mini=proxy.size.width<770
            HStack(spacing:0){
                if !mini {side;Divider()}
                VStack(spacing:0){
                    toolbar(mini)
                    if let note=desk.failure ?? desk.message {banner(note)}
                    browser(width:proxy.size.width-(mini ? 0:175)-(!narrow && desk.editing != nil ? 385:0)-44)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                if !narrow,let tile=desk.editing {
                    Divider()
                    Inspector(desk:desk,tile:tile).frame(width:384).id(tile.id)
                        .background(.regularMaterial).transition(.move(edge:.trailing).combined(with:.opacity))
                }
            }
            .background(scheme == .dark ? Color.rgb(0x13141d):Color.rgb(0xf7f8fc))
            .sheet(isPresented:Binding(get:{narrow && desk.editing != nil},set:{v in if !v && narrow {desk.editing=nil}})) {
                if let tile=desk.editing {Inspector(desk:desk,tile:tile).id(tile.id).frame(width:410,height:min(684,proxy.size.height-48))}
            }
            .sheet(isPresented:$desk.settingsVisible){OrbitSettings(desk:desk)}
            .sheet(isPresented:$desk.socialVisible){CommunitySheet(desk:desk,model:desk.social)}
            .sheet(isPresented:$desk.connectionsVisible){ConnectionCenter(desk:desk)}
            .animation(reduce ? nil:.easeOut(duration:0.16),value:desk.editing != nil)
        }
        .overlay {
            if let id=desk.opening {
                OrbitOpening {desk.dismissOpening(id)}.id(id)
            }
        }
        .ignoresSafeArea()
        .background(Button(""){searching=true}.keyboardShortcut("f").hidden())
        .onChange(of:desk.searchRequest){_,_ in if !desk.hubIsVisible {searching=true}}
        .onChange(of:desk.query){_,_ in index = -1}
        .onChange(of:desk.tab){_,_ in index = -1;desk.editing=nil;expanded=false}
        .onChange(of:desk.inkCollection){_,_ in index = -1;desk.editing=nil}
        .onExitCommand {
            if desk.editing != nil {desk.editing=nil}
            else if searching || !desk.query.isEmpty {searching=false;desk.query=""}
            else {desk.closeLibrary()}
        }
    }
    private var side:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:7){
                Image(nsImage:OrbitMark.icon).resizable().frame(width:38,height:38)
                Text("Orbit").font(.system(size:23,weight:.bold,design:.rounded))
            }.padding(.leading,5).padding(.top,32).padding(.bottom,4)
            ScrollView(showsIndicators:false) {
                VStack(alignment:.leading,spacing:2) {
                    Button {desk.inkCollection=true;desk.tab = .all;desk.query=""} label:{
                        HStack(spacing:8){
                            Image(systemName:"square.grid.2x2.fill").frame(width:19)
                            Text(orbitText("Seçki","Collection")).font(.system(size:13,weight:.semibold))
                            Spacer()
                            Text("Ink 01").font(.system(size:11,weight:.medium)).opacity(0.75)
                        }.padding(.horizontal,8).frame(height:32).contentShape(Rectangle())
                        .foregroundStyle(ink ? Color.white:Color.primary)
                        .background(ink ? Color.rgb(0x191b20):Color.clear,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain)
                    ForEach(ink ? [OrbitTab.all,.favorites,.desktop]:OrbitTab.allCases){t in
                        if t == .study {
                            Text(orbitText("Kategoriler","Categories")).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.leading,11).padding(.top,12).padding(.bottom,5)
                        }
                        Button {desk.inkCollection=false;desk.tab=t;desk.query=""} label:{
                            HStack(spacing:8){
                                Image(systemName:t.info.1).font(.system(size:14)).frame(width:19)
                                    .foregroundStyle(!ink && desk.tab==t ? .white:scheme == .dark ? Color.periwinkle:Color.indigo)
                                Text(t.info.0).font(.system(size:13,weight:!ink && desk.tab==t ? .semibold:.regular)).lineLimit(1).minimumScaleFactor(0.86)
                                Spacer(minLength:0)
                                Text(String(count(t))).monospacedDigit()
                                    .font(.system(size:11,weight:.medium)).opacity(!ink && desk.tab == t ? 0.92:0.60)
                            }.padding(.horizontal,8).frame(height:30).contentShape(Rectangle())
                             .foregroundStyle(!ink && desk.tab==t ? Color.white:Color.primary)
                             .background(!ink && desk.tab==t ? Color.rgb(0x6261e4):Color.clear,in:RoundedRectangle(cornerRadius:10,style:.continuous))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Divider()
            Button {desk.showFocusHistory()} label:{Label(orbitText("Günlük çalışma","Study history"),systemImage:"chart.bar.xaxis")}.buttonStyle(.plain).padding(.leading,10).padding(.bottom,4)
            Button {desk.showCommunity()} label:{Label(orbitText("Arkadaşlar","Friends"),systemImage:"person.2.fill")}.buttonStyle(.plain).padding(.leading,10).padding(.bottom,4)
            Button {desk.connectionsVisible=true} label:{Label(orbitText("Bağlantılar","Connections"),systemImage:"antenna.radiowaves.left.and.right")}.buttonStyle(.plain).padding(.leading,10).padding(.bottom,4)
            Button {desk.settingsVisible=true} label:{Label(orbitText("Ayarlar","Settings"),systemImage:"gearshape")}.buttonStyle(.plain).padding(.leading,10).padding(.bottom,9)
        }.padding(11).frame(width:174).background(scheme == .dark ? Color.rgb(0x1d1e2b):Color.rgb(0xeceef7))
    }
    private func toolbar(_ mini:Bool)->some View {
        HStack(spacing:12){
            if mini {
                Picker("",selection:Binding(get:{ink ? "ink":desk.tab.rawValue},set:{value in
                    desk.inkCollection=value=="ink";desk.tab=OrbitTab(rawValue:value) ?? .all;desk.query=""
                })) {
                    Text("Ink 01").tag("ink")
                    ForEach(OrbitTab.allCases){t in Text(t.info.0).tag(t.rawValue)}
                }.labelsHidden().frame(width:116)
            }
            HStack(spacing:7){
                Image(systemName:"magnifyingglass")
                TextField(mini ? orbitText("Ara","Search"):orbitText("Widget ara","Search widgets"),text:$desk.query).textFieldStyle(.plain)
                    .focused($searching).onSubmit{pick()}
                    .onKeyPress(keys:[.downArrow,.upArrow]){key in
                        adjust(key.key == .upArrow ? -1:1);return .handled
                    }
                if desk.query.isEmpty { Text("⌘F").font(.caption).foregroundStyle(.secondary) }
                else {Button{desk.query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
            }.padding(.horizontal,11).frame(height:32).frame(minWidth:122,maxWidth:304)
             .background(.primary.opacity(0.06),in:Capsule()).overlay(Capsule().strokeBorder(searching ? Color.accentColor:.primary.opacity(0.07)))
            Spacer(minLength:0)
            OrbitProfileMenu(desk:desk)
            if !mini {IconProtectionButton(model:desk.iconProtection,desk:desk)}
            Button {desk.toggleEditing()} label:{
                if mini {Image(systemName:"rectangle.dashed")}
                else {Label(orbitText("Toplu seç","Select widgets"),systemImage:"rectangle.dashed")}
            }.help(orbitText("Masaüstünü düzenle","Edit desktop"))
            Menu {
                Button(desk.preferences.hidden ? orbitText("Tümünü göster","Show all"):orbitText("Tümünü gizle","Hide all")){desk.toggleVisibility()}
                Button(orbitText("Son düzeni geri al","Undo layout")){desk.undoLayout()}.disabled(desk.board.undo==nil)
                Divider()
                Button("Orbit Hub"){desk.toggleHub()}
                Button(orbitText("Günlük çalışma","Study history")){desk.showFocusHistory()}
                Button(orbitText("Hesap ve arkadaşlar…","Account and friends…")){desk.showCommunity()}
                Button(orbitText("Bağlantılar…","Connections…")){desk.connectionsVisible=true}
                Button(orbitText("Menü çubuğuna küçült","Minimize to menu bar")){desk.window?.performMiniaturize(nil)}
                Button(orbitText("Ayarlar…","Settings…")){desk.settingsVisible=true}
                Button(orbitText("Yardım","Help")){desk.help()}
            } label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }.padding(.horizontal,21).padding(.top,mini ? 32:13).padding(.bottom,12)
    }
    private func banner(_ text:String)->some View {
        HStack {
            Image(systemName:"exclamationmark.circle").foregroundStyle(.orange)
            Text(text).font(.callout)
            Spacer()
            if desk.failure != nil {
                Button(orbitText("Yeniden dene","Retry")){if desk.isReadOnly {desk.restore()} else {desk.save()}}
                Button(orbitText("Yedeği incele","Inspect backup")){
                    do {desk.loadArchive(try desk.file.inspectBackup(),readingOnly:true);desk.failure="Doğrulanmış yedek · Salt okunur"}
                    catch {desk.failure="Doğrulanmış yedek bulunamadı."}
                }.disabled(!desk.isReadOnly)
            } else { Button {desk.message=nil} label:{Image(systemName:"xmark")} }
        }.padding(9).background(.orange.opacity(0.1)).padding(.horizontal,16)
    }
    private func browser(width:CGFloat)->some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:17) {
                    if ink {
                        InkCollection(desk:desk,width:width,selection:$index)
                    } else {
                    heading
                    if desk.tab == .desktop {
                        placed
                    } else {
                        let found=choices
                        if found.isEmpty {empty}
                        LazyVGrid(columns:[GridItem(.adaptive(minimum:234),spacing:15)],spacing:21){
                            ForEach(Array(found.enumerated()),id:\.element){i,id in
                                Showcase(desk:desk,entry:id,style:desk.defaultStyle,group:desk.tab,
                                         selected:index==i || id.matches(desk.editing),favorite:id.isFavorite(desk.board),
                                         star:{id.toggleFavorite(in:desk)},add:{desk.pin(id.draft(in:desk,group:desk.tab))}).id(id)
                            }
                        }.id(desk.tab.rawValue+desk.defaultStyle.rawValue)
                        if desk.query.isEmpty && ![OrbitTab.all,.favorites,.desktop].contains(desk.tab) &&
                            (expanded || found.count<desk.tab.catalogCount) {
                            Button(expanded ? orbitText("Daha az göster","Show fewer"):orbitText("Diğerlerini göster","Show more")){
                                expanded.toggle()
                                index = -1
                            }.buttonStyle(.link).frame(maxWidth:.infinity)
                        }
                    }
                    }
                }.padding(.horizontal,22).padding(.bottom,24)
            }.onChange(of:index){_,i in if ink,InkDesign.allCases.indices.contains(i) {proxy.scrollTo(InkDesign.allCases[i],anchor:.center)}
                else if choices.indices.contains(i){proxy.scrollTo(choices[i],anchor:.center)}}
        }.id(ink ? "ink":desk.tab.rawValue)
    }
    private var empty:some View {
        ContentUnavailableView(desk.tab == .favorites && desk.query.isEmpty ? orbitText("Yıldızla favorilerine ekle","Star a widget to add it here"):orbitText("Eşleşme yok","No matches"),systemImage:desk.tab == .favorites ? "star":"magnifyingglass")
    }
    private var heading:some View {
        HStack(alignment:.firstTextBaseline){
            Text(desk.tab == .all ? orbitText("Widget kataloğu","Widget catalog"):desk.tab.info.0).font(.system(size:21,weight:.bold,design:.rounded))
            Spacer()
            if desk.tab == .all && desk.query.isEmpty {
                Menu(orbitText("Klasik düzen","Classic layout")) {
                    Button(orbitText("Beş kartı ekle","Add five cards")) {
                        desk.addExamples()
                        if !desk.firstRun {desk.tab = .desktop}
                    }.disabled(!desk.writable || desk.arranging)
                    Divider()
                    ForEach(ProfileType.personal.starters.map(\.0),id:\.self) {id in
                        Button(id.name) {desk.editing=desk.draft(id)}
                    }
                }.fixedSize()
            }
            if desk.tab != .desktop {
                Button {desk.connectionsVisible=true} label:{
                    Label(orbitText("Bağlantılar","Connections"),systemImage:"antenna.radiowaves.left.and.right")
                }.buttonStyle(.bordered).controlSize(.small)
            }
        }.padding(.top,6)
    }
    private var placed:some View {
        let ids=Set(desk.current.placements.map(\.id))
        let results=placedResults
        return VStack(alignment:.leading,spacing:9){
            if results.isEmpty {empty}
            ForEach([true,false],id:\.self){visible in
                let rows=results.filter{ids.contains($0.id)==visible}
                if !rows.isEmpty {
                    Text(visible ? desk.current.title:orbitText("Diğer kayıtlar","Other instances")).font(.subheadline.bold()).foregroundStyle(.secondary)
                    ForEach(rows){ t in
                        HStack {
                            CatalogButton(desk:desk,key:"placed."+t.id.uuidString,source:{t}) {
                                HStack{
                                    Image(systemName:t.kind.icon).frame(width:28).foregroundStyle(Color.accentColor)
                                    Text(t.modeTitle).lineLimit(1)
                                    Spacer()
                                    SourceStatus(tile:t).foregroundStyle(.secondary).font(.caption)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if !visible {Button(orbitText("Sabitle","Pin")){desk.pin(t)}}
                            else {Button {desk.togglePin(t)}label:{Image(systemName:desk.board.pinned.contains(t.id) ? "pin.fill":"pin")}.help("Orbit Hub")}
                            Button {desk.editing=t}label:{Image(systemName:"chevron.right")}.accessibilityLabel(orbitText("Düzenle","Edit"))
                        }.padding(10).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:11))
                    }
                }
            }
        }
    }
    private func adjust(_ delta:Int){
        let count=ink ? InkDesign.allCases.count:choices.count
        guard count>0 else{return}
        index=min(count-1,max(0,index+delta))
    }
    private func pick(){
        if ink {desk.editing=InkDesign.allCases[max(0,min(index,InkDesign.allCases.count-1))].draft(desk);return}
        let list=choices
        if desk.tab == .desktop {
            if let t=placedResults.first {desk.editing=t}
        } else if !list.isEmpty {desk.editing=list[min(max(0,index),list.count-1)].draft(in:desk,group:desk.tab)}
    }
}

private struct Showcase:View {
    let desk:Desktop
    let entry:CatalogEntry
    let style:Finish
    let group:OrbitTab
    let selected:Bool
    let favorite:Bool
    let star:()->Void
    let add:()->Void
    @State private var hover=false
    @State private var mock:Tile?
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:17,style:.continuous)
        VStack(spacing:9) {
            CatalogButton(desk:desk,key:"thumbnail.\(entry.dragKey)",source:{entry.draft(in:desk,group:group)}){
                GeometryReader { geo in
                    let fit=min(1,(geo.size.width-24)/entry.size.width,159/entry.size.height)
                    ZStack {
                        if case .ink=entry {Color.secondary.opacity(0.06)} else {OrbitBackdrop(mode:entry.backdrop)}
                        Group {
                            switch entry {
                            case .ink(let design):InkPreview(design:design,active:hover || selected)
                            case .panel:if let mock {Card(tile:mock)}
                            case .tool(let kind):ToolThumbnail(kind:kind,style:style)
                            }
                        }
                        .scaleEffect(fit).frame(width:entry.size.width*fit,height:entry.size.height*fit)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    }.frame(width:geo.size.width,height:187).clipShape(shape)
                    .overlay(shape.strokeBorder(selected ? Color.accentColor:.white.opacity(hover ? 0.52:0.09),lineWidth:selected ? 3:1))
                }.frame(height:187).contentShape(shape)
            }.buttonStyle(.plain).onHover{hover=$0}.accessibilityLabel(entry.name)
            HStack(spacing:8){
                CatalogButton(desk:desk,key:"title.\(entry.dragKey)",source:{entry.draft(in:desk,group:group)}) {
                    VStack(alignment:.leading,spacing:2){
                        Text(mock?.modeTitle ?? entry.name).font(.headline).lineLimit(1)
                        Text(entry.subtitle(group)).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }
                Button(action:star){Image(systemName:favorite ? "star.fill":"star").foregroundStyle(favorite ? Color.orange:Color.secondary).frame(width:22,height:24)}.disabled(!desk.writable).help(orbitText("Favoriler","Favorites"))
                Button(action:add){Image(systemName:"plus").font(.system(size:13,weight:.semibold)).foregroundStyle(Color.accentColor).frame(width:27,height:27).background(.tint.opacity(0.13),in:Circle())}.help(orbitText("Masaüstüne ekle","Add to desktop"))
            }.buttonStyle(.plain).padding(.horizontal,4)
        }.onAppear{
            if case .panel(let panel)=entry,mock==nil {
                let t=Tile(panel.record(style:style),preview:true)
                if (group == .study || group == .campus && panel == .calendar),let option=t.availableMode {t.setMode(option.0)}
                mock=t
            }
        }
    }
}


final class CatalogWindow:NSWindow {
    weak var owner:Desktop?
    var parkAfterFullScreen=false
    override func performMiniaturize(_ sender:Any?){
        guard let owner,owner.window === self else{super.performMiniaturize(sender);return}
        owner.parkCatalog(self)
    }
    override func miniaturize(_ sender:Any?){
        guard let owner,owner.window === self else{super.miniaturize(sender);return}
        owner.parkCatalog(self)
    }
    override func sendEvent(_ event:NSEvent) {
        if event.type == .keyDown,let owner,owner.opening != nil {
            owner.dismissOpening()
            if event.keyCode==53 || event.keyCode==49 || event.keyCode==36 {return}
        }
        super.sendEvent(event)
    }
    override func performKeyEquivalent(with event:NSEvent)->Bool {
        if event.type == .keyDown,event.charactersIgnoringModifiers=="m",
           event.modifierFlags.intersection([.command,.shift,.control,.option]) == .command,
           attachedSheet==nil {
            performMiniaturize(nil);return true
        }
        if event.type == .keyDown,event.modifierFlags.intersection([.command,.shift,.control,.option]) == .command,
           let owner,!owner.settingsVisible,!owner.connectionsVisible,!owner.socialVisible,attachedSheet == nil {
            if event.charactersIgnoringModifiers=="f" {owner.searchCatalog();return true}
            if let key=event.charactersIgnoringModifiers,let i=Int(key),i>0,owner.board.profiles.indices.contains(i-1) {
                owner.selectProfile(owner.board.profiles[i-1].id);return true
            }
        }
        return super.performKeyEquivalent(with:event)
    }
    override func cancelOperation(_ sender:Any?){
        guard let owner else{return}
        if owner.editing != nil {owner.editing=nil}
        else if !owner.query.isEmpty {owner.query="";makeFirstResponder(nil)}
        else {owner.closeLibrary()}
    }
}
