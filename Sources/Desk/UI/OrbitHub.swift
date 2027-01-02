import SwiftUI

extension OrbitMark {
    static let icon = NSImage(size:CGSize(width:64,height:64),flipped:false) { _ in
        guard let c=NSGraphicsContext.current?.cgContext else{return false}
        c.saveGState(); c.scaleBy(x:1/16,y:1/16); draw(c,small:true); c.restoreGState()
        return true
    }
}

extension Desktop {
    func draft(_ id:PanelID, in group:OrbitTab = .all)->Tile {
        let t=Tile(id.record(style:defaultStyle,scale:defaultScale),preview:true,example:true)
        if group == .study || (group == .campus && id == .calendar) {
            if let (mode,_)=t.availableMode {t.setMode(mode)}
        }
        return t
    }
    func lookup(_ query:String,group:OrbitTab,prepared:CatalogQuery?=nil)->[PanelID] {
        let needle=PanelID.normalized(query.trimmingCharacters(in:.whitespacesAndNewlines))
        let search=prepared ?? CatalogQuery(query)
        let list=group.kinds
        guard !needle.isEmpty else{return group == .favorites ? list.filter{board.favorites.contains($0)} : list}
        return list.filter{ id in
            guard group != .favorites || board.favorites.contains(id) else{return false}
            if search.matches(.panel(id)) {return true}
            return id == .three && items.contains { $0.panel == .three && $0.subjectKey.contains(needle) }
        }
    }
}

struct OrbitProfileMenu:View {
    @ObservedObject var desk:Desktop
    @State private var editing=false
    var body:some View {
        Menu {
            ForEach(Array(desk.board.profiles.enumerated()),id:\.element.id){ i,p in
                Button {desk.selectProfile(p.id)} label:{
                    Label(p.title,systemImage:p.id==desk.board.active ? "checkmark":p.type.icon)
                }.keyboardShortcut(KeyEquivalent(Character(String((i+1)%10))),modifiers:.command)
            }
            Divider()
            Button(orbitText("Profili düzenle…","Edit profile…")){editing=true}
            Menu(orbitText("Profil ekle","Add profile")){
                ForEach(ProfileType.allCases,id:\.self){ type in
                    Button(type.title){
                        let p=OrbitProfile(type:type)
                        desk.board.profiles.append(p);desk.selectProfile(p.id)
                    }
                }
            }
        } label:{
            Label(desk.current.title,systemImage:desk.current.type.icon).lineLimit(1)
        }.frame(maxWidth:143).popover(isPresented:$editing){ProfileEditor(desk:desk)}
    }
}

private struct ProfileEditor:View {
    @ObservedObject var desk:Desktop
    @Environment(\.dismiss) private var dismiss
    @State private var name=""
    @State private var deleting=false
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Text(orbitText("Profili düzenle","Edit profile")).font(ShellStyle.section)
            TextField(desk.current.type.title,text:$name).textFieldStyle(.roundedBorder)
            Picker(orbitText("Ekran","Display"),selection:Binding(get:{desk.current.display ?? desk.preferredDisplay?.displayKey ?? 0},set:{key in
                if let screen=NSScreen.screens.first(where:{$0.displayKey==key}) {desk.changeDisplay(screen)}
            })){
                ForEach(NSScreen.screens,id:\.displayKey){screen in Text(screen.localizedName).tag(screen.displayKey)}
            }
            Picker(orbitText("Görünüm","Style"),selection:Binding(get:{desk.current.style},set:{value in desk.changeDefaults{desk.board.current.style=value}})){
                Text(orbitText("Genel","Default")).tag(Finish?.none)
                ForEach(Finish.surfaces,id:\.self){Text($0.surfaceName).tag(Optional($0))}
            }
            Picker(orbitText("Ölçek","Scale"),selection:Binding(get:{desk.current.scale},set:{value in desk.changeDefaults{desk.board.current.scale=value}})){
                Text(orbitText("Genel","Default")).tag(Double?.none)
                ForEach(Metrics.scales,id:\.self){Text(OrbitFormat.current.percent($0*100)).tag(Optional($0))}
            }
            Divider()
            HStack{
                Button(orbitText("Profili sil","Delete profile"),role:.destructive){deleting=true}.disabled(desk.board.profiles.count<2)
                Spacer()
                Button(orbitText("Bitti","Done")){
                    desk.board.current.name=String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(24));desk.save();dismiss()
                }.keyboardShortcut(.defaultAction).buttonStyle(ShellButton(.primary))
            }
        }.padding(CardLook.inset).frame(width:320).onAppear{name=desk.current.name}
        .confirmationDialog(orbitText("Profil silinsin mi? Widget’ların ve geçmişin korunur.","Delete profile? Widgets and history will be kept."),isPresented:$deleting){
            Button(orbitText("Profili sil","Delete profile"),role:.destructive){dismiss();desk.removeProfile(desk.board.active)}
        }
    }
}

struct OrbitHub:View {
    @ObservedObject var desk:Desktop
    @State private var search=""
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @FocusState private var typing:Bool
    private var style:ShellStyle {ShellStyle(scheme)}
    private var tiles:[Tile] {
        var used=Set<UUID>()
        let group=desk.current.placements.compactMap{desk.item($0.id)}
        let inProfiles=desk.board.pinned.isEmpty ? Set<UUID>() : Set(desk.board.profiles.flatMap{$0.placements.map(\.id)})
        let overflow=desk.items.filter{desk.board.pinned.contains($0.id) && !inProfiles.contains($0.id)}
        let list=desk.activeTimers+group.filter{desk.board.pinned.contains($0.id)}+desk.visibleItems+overflow
        let key=CatalogQuery(search,placed:true)
        return list.filter { t in used.insert(t.id).inserted && t.catalogMatches(key) }
    }
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                OrbitSymbol().frame(width:28,height:28)
                OrbitProfileMenu(desk:desk).buttonStyle(.borderless)
                HStack(spacing:8) {
                    Image(systemName:"magnifyingglass").foregroundStyle(style.muted)
                    TextField(orbitText("Ara","Search"),text:$search).textFieldStyle(.plain).focused($typing)
                        .onSubmit{if let id=desk.catalog(search,group:search.isEmpty ? .favorites:.all).first {desk.show(id.draft(in:desk))}}
                }.padding(.horizontal,12).frame(height:32).background(style.input,in:RoundedRectangle(cornerRadius:10,style:.continuous))
                    .overlay(RoundedRectangle(cornerRadius:10,style:.continuous).strokeBorder(typing ? style.accent:style.edge))
                Button {desk.toggleEditing()} label:{Image(systemName:"slider.horizontal.3")}.help(orbitText("Masaüstünü düzenle","Edit desktop"))
                Button {desk.show()} label:{Image(systemName:"plus")}.help(orbitText("Kataloğu aç","Open catalog"))
                Button {desk.openMenu()} label:{Image(systemName:"ellipsis")}.help(orbitText("Orbit menüsü","Orbit menu"))
            }.buttonStyle(ShellButton(.icon)).padding(.horizontal,16).frame(height:56)
            if let state=desk.releaseState, state.isOffer || state.busy {
                Button {desk.chooseRelease()} label: {
                    Label(state.title, systemImage:state.isOffer ? "arrow.down.circle.fill":"arrow.triangle.2.circlepath")
                        .frame(maxWidth:.infinity,alignment:.leading)
                }
                .buttonStyle(ShellButton(.quiet)).disabled(state.busy)
                .help(state.offer?.help ?? state.title)
                .padding(.horizontal,8).padding(.bottom,8)
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:16){
                    let choices=desk.catalog(search,group:search.isEmpty ? .favorites:.all)
                    if !choices.isEmpty {
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(spacing:8) {
                                ForEach(choices) {id in
                                    Button {desk.show(id.draft(in:desk))} label:{Label(id.name,systemImage:search.isEmpty ? "star.fill":id.kind.icon)}
                                }
                            }.buttonStyle(ShellButton())
                        }
                    }
                    let shown=tiles
                    if shown.isEmpty {
                        ContentUnavailableView(orbitText("Masaüstüne ekle","Add to desktop"),systemImage:"square.grid.2x2")
                        Button(orbitText("Kataloğu aç","Open catalog")){desk.show()}.buttonStyle(ShellButton(.primary)).frame(maxWidth:.infinity)
                    } else {
                        LazyVGrid(columns:[GridItem(.adaptive(minimum:320),spacing:12,alignment:.top)],alignment:.center,spacing:12){
                            ForEach(shown){ t in HubTile(desk:desk,tile:t) }
                        }
                        // A card that the search still finds, or that was pinned, goes to its new place.
                        .animation(CardLook.motion(.change,reduced:reduced),value:shown.map(\.id))
                    }
                    if !desk.isCovering {
                        Divider()
                        FocusSummary(store:desk.focus,open:desk.showFocusHistory)
                    }
                }.padding(16)
            }
        }.background(style.window).foregroundStyle(style.text).tint(style.accent)
        .clipShape(RoundedRectangle(cornerRadius:24,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:24,style:.continuous).strokeBorder(style.edge))
        .onChange(of:desk.searchRequest){_,_ in typing=true}
        .background(Button(""){typing=true}.keyboardShortcut("f").hidden())
    }
}
private struct HubTile: View {
    let desk:Desktop
    @ObservedObject var tile:Tile
    var body:some View {
        let fit=min(1,320/tile.size.width,238/tile.size.height)
        VStack(spacing:4){
            HStack(spacing:0) {
                Text(tile.shownTitle).font(ShellStyle.action).lineLimit(1)
                Spacer(minLength:8)
                Button{desk.togglePin(tile)}label:{Image(systemName:desk.board.pinned.contains(tile.id) ? "pin.fill":"pin")}
                    .help(desk.board.pinned.contains(tile.id) ? orbitText("Sabitlemeyi kaldır","Unpin from Hub"):orbitText("Hızlı erişime sabitle","Pin to Hub"))
                    .accessibilityLabel(desk.board.pinned.contains(tile.id) ? orbitText("Sabitlemeyi kaldır","Unpin from Hub"):orbitText("Hızlı erişime sabitle","Pin to Hub"))
                Button{desk.show(tile)}label:{Image(systemName:"slider.horizontal.3")}
                    .help(tile.covered ? Desktop.coveredNote:orbitText("Ayrıntılar","Details")).accessibilityLabel(orbitText("Ayrıntılar","Details"))
                    .disabled(tile.covered)
            }.padding(.leading,4).buttonStyle(ShellButton(.icon))
            Card(tile:tile,shadow:false).scaleEffect(fit)
                .frame(width:tile.size.width*fit,height:tile.size.height*fit)
                .background {
                    if tile.inkDesign == nil {OrbitBackdrop().clipShape(RoundedRectangle(cornerRadius:tile.cardRadius*fit,style:.continuous))}
                }
        }
    }
}
