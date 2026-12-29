import AppKit
import SwiftUI

struct OrbitBackdrop:View {
    var mode=0
    var body:some View {
        LinearGradient(colors:[Color.rgb(0x242c38),Color.rgb(0x172127)],startPoint:.topLeading,endPoint:.bottomTrailing)
            .accessibilityHidden(true)
    }
}

struct Library:View {
    @ObservedObject var desk:Desktop
    @State var section=CollectionSection.work
    @State private var index = -1
    @State private var expanded=false
    @State private var confirm=false
    @FocusState private var searching:Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var query:String {desk.query.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var ink:Bool {desk.inkCollection && desk.tab == .all && query.isEmpty}
    private var directory:Bool {!ink && desk.tab == .all && query.isEmpty}
    private var categories:[OrbitTab] {OrbitTab.allCases.filter{![.all,.favorites,.desktop].contains($0)}}
    private var group:OrbitTab {query.isEmpty || desk.tab == .desktop ? desk.tab:.all}
    private var title:String {
        if !query.isEmpty && group != .desktop {return orbitText("Arama","Search")}
        return ink ? orbitText("Seçki","Collection"):desk.tab.info.0
    }
    private var placedResults:[Tile] {
        let key=PanelID.normalized(query)
        return desk.items.filter {$0.catalogMatches(key)}
    }
    private var choices:[CatalogEntry] {
        if ink {return section.cards.map(CatalogEntry.ink)}
        guard !directory && group != .desktop else{return []}
        let entries=desk.catalog(query,group:group)
        if group == .favorites || !query.isEmpty {return entries}
        return entries.recommended + (expanded ? entries.otherDesigns:[])
    }
    private func select(_ tab:OrbitTab,collection:Bool=false){
        desk.query="";desk.tab=tab;desk.inkCollection=collection
        expanded=false;index = -1;searching=false
    }
    var body:some View {
        GeometryReader{proxy in
            let mini=proxy.size.width<806
            let width=proxy.size.width-(mini ? 0:189)
            HStack(spacing:0){
                if !mini {side;Divider()}
                VStack(spacing:0){
                    toolbar(mini)
                    if let note=desk.failure ?? desk.message {banner(note)}
                    browser(width:min(width-44,666))
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            .background(scheme == .dark ? Color.rgb(0x181a1d):Color.rgb(0xfafbf9))
            .allowsHitTesting(desk.editing==nil)
            .accessibilityHidden(desk.editing != nil)
            .overlay {
                if let tile=desk.editing {
                    Color.black.opacity(0.24).onTapGesture {desk.editing=nil}
                    let size=tile.panel == .weather && tile.inkDesign==nil ? 526.0:422.0
                    Inspector(desk:desk,tile:tile).id(tile.id)
                        .frame(width:min(size,proxy.size.width-12),height:min(674,proxy.size.height-38))
                        .clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
                        .shadow(color:.black.opacity(0.14),radius:20,y:8)
                        .accessibilityAddTraits(.isModal)
                }
            }
            .sheet(isPresented:$desk.settingsVisible){OrbitSettings(desk:desk)}
            .sheet(isPresented:$desk.socialVisible){CommunitySheet(desk:desk,model:desk.social)}
            .sheet(isPresented:$desk.connectionsVisible){ConnectionCenter(desk:desk)}
        }
        .overlay {
            if let id=desk.opening {OrbitOpening {desk.dismissOpening(id)}.id(id)}
        }
        .ignoresSafeArea()
        .background(Button(""){searching=true}.keyboardShortcut("f").hidden())
        .onChange(of:desk.searchRequest){_,_ in if !desk.hubIsVisible {searching=true}}
        .onChange(of:desk.query){_,_ in index = -1}
        .onChange(of:section){_,_ in index = -1}
        .onChange(of:desk.tab){_,_ in index = -1;desk.editing=nil;expanded=false}
        .onChange(of:desk.inkCollection){_,_ in index = -1;desk.editing=nil}
        .onExitCommand {
            if desk.editing != nil {desk.editing=nil}
            else if searching || !desk.query.isEmpty {searching=false;desk.query=""}
            else {desk.closeLibrary()}
        }
    }
    private var side:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:6){
                OrbitSymbol().frame(width:38,height:38).accessibilityHidden(true)
                Text("Orbit").font(.system(size:23,weight:.bold,design:.rounded))
            }.padding(.leading,5).padding(.top,29).padding(.bottom,9)
            ScrollView(showsIndicators:false) {
                VStack(alignment:.leading,spacing:2) {
                    tabButton(.all,collection:true)
                    tabButton(.favorites)
                    tabButton(.desktop)
                    Divider().padding(.vertical,10).padding(.horizontal,8)
                    tabButton(.all)
                    ForEach(categories){t in tabButton(t)}
                }
            }
            Divider()
            Button {desk.settingsVisible=true} label:{
                Label(orbitText("Ayarlar","Settings"),systemImage:"gearshape")
                    .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).padding(.leading,10).padding(.vertical,6)
        }.padding(12).frame(width:188).background(scheme == .dark ? Color.rgb(0x212427):Color.rgb(0xeef1ee))
    }
    private func tabButton(_ tab:OrbitTab,collection:Bool=false)->some View {
        let selected=collection ? ink:(!ink && desk.tab==tab && (query.isEmpty || tab == .desktop))
        let name=collection ? orbitText("Seçki","Collection"):tab.info.0
        return Button {select(tab,collection:collection)} label:{
            HStack(spacing:9){
                Image(systemName:collection ? "square.grid.2x2.fill":tab.info.1)
                    .font(.system(size:14,weight:.medium)).frame(width:19)
                    .foregroundStyle(selected ? Color.rgb(scheme == .dark ? 0xbfee72:0x245747):Color.secondary)
                Text(name).font(.system(size:13,weight:selected || tab == .all ? .semibold:.regular))
                    .lineLimit(1).minimumScaleFactor(0.9)
                Spacer(minLength:0)
            }.padding(.horizontal,10).frame(height:30).contentShape(Rectangle())
            .background(selected ? Color.rgb(scheme == .dark ? 0x34423d:0xd9e7df):Color.clear,in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
    private func toolbar(_ mini:Bool)->some View {
        HStack(spacing:12){
            if mini {
                Menu {
                    Button(orbitText("Seçki","Collection")){select(.all,collection:true)}
                    ForEach(OrbitTab.allCases){t in Button(t.info.0){select(t)}}
                } label:{Image(systemName:"sidebar.left")}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(orbitText("Gezinme","Browse"))
            }
            HStack(spacing:7){
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField(orbitText("Kart ara","Find a card"),text:$desk.query).textFieldStyle(.plain)
                    .focused($searching).onSubmit{pick()}
                    .onKeyPress(keys:[.downArrow,.upArrow]){key in
                        adjust(key.key == .upArrow ? -1:1);return .handled
                    }
                if desk.query.isEmpty {Text("⌘F").font(.callout).foregroundStyle(.secondary)}
                else {Button{desk.query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel(orbitText("Temizle","Clear"))}
            }.padding(.horizontal,12).frame(height:34).frame(minWidth:115,maxWidth:300)
             .background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:11))
             .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(searching ? Color.accentColor:.primary.opacity(0.06)))
            Spacer(minLength:0)
            OrbitProfileMenu(desk:desk)
            Menu {
                Button(orbitText("Masaüstünü düzenle","Edit desktop")){desk.toggleEditing()}
                Button(desk.preferences.hidden ? orbitText("Kartları göster","Show cards"):orbitText("Kartları gizle","Hide cards")){desk.toggleVisibility()}
                Button(orbitText("Son düzeni geri al","Undo layout")){desk.undoLayout()}.disabled(desk.board.undo==nil)
                Menu(orbitText("Klasik düzen","Classic layout")){
                    Button(orbitText("Beş kartı ekle","Add five cards")){desk.addExamples()}
                }
                Divider()
                Button(orbitText("Hızlı erişim","Quick access")){desk.toggleHub()}
                Button(orbitText("Günlük çalışma","Study history")){desk.showFocusHistory()}
                Button(orbitText("Yakınlar ve hesap…","Close friends and account…")){desk.showCommunity()}
                Button(orbitText("Bağlantılar…","Connections…")){desk.connectionsVisible=true}
                Button(orbitText("Menü çubuğuna küçült","Minimize to menu bar")){desk.window?.performMiniaturize(nil)}
                Button(orbitText("Ayarlar…","Settings…")){desk.settingsVisible=true}
                Button(orbitText("Yardım","Help")){desk.help()}
            } label:{Image(systemName:"ellipsis.circle").font(.title3)}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(orbitText("Diğer işlemler","More actions"))
        }.padding(.horizontal,28).padding(.top,mini ? 30:20).padding(.bottom,mini ? 8:14)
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
        let list=choices
        let selection=list.indices.contains(index) ? list[index]:nil
        let designs=list.compactMap {entry -> InkDesign? in if case .ink(let d)=entry {return d};return nil}
        let classic=list.filter{if case .ink=$0 {return false};return true}
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:width<550 ? 10:21) {
                    HStack(alignment:.center) {
                        Text(title).font(.system(size:width<550 ? 24:29,weight:.bold)).tracking(-0.8)
                        Spacer()
                        if ink && section == .work {addWork}
                        if group == .desktop {
                            IconProtectionButton(model:desk.iconProtection,desk:desk)
                            Button(orbitText("Düzenle","Edit")){desk.toggleEditing()}
                        }
                    }.padding(.top,width<550 ? 0:9)
                    if ink {
                        Picker(orbitText("Seçki","Collection"),selection:$section) {
                            ForEach(CollectionSection.allCases){s in Text(s.title).tag(s)}
                        }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
                    }
                    if directory {categoryList}
                    else if group == .desktop {placed}
                    else {
                        if !designs.isEmpty {
                            InkCollection(desk:desk,width:width,designs:designs,selection:selection)
                        }
                        if !classic.isEmpty {rows(classic,selection:selection)}
                        if list.isEmpty && (group == .favorites || !query.isEmpty) {empty}
                        if !ink && group != .favorites && query.isEmpty && !desk.catalog("",group:group).otherDesigns.isEmpty {
                            Button {expanded.toggle()} label:{
                                Label(expanded ? orbitText("Daha az göster","Show less"):orbitText("Diğer görünümler","More designs"),
                                      systemImage:expanded ? "chevron.up":"chevron.down")
                            }.buttonStyle(.link).frame(maxWidth:.infinity)
                        }
                    }
                }.frame(width:width).frame(maxWidth:.infinity).padding(.bottom,24)
            }.onChange(of:index){_,i in
                if list.indices.contains(i) {proxy.scrollTo(list[i],anchor:.center)}
                else if group == .desktop && placedResults.indices.contains(i) {proxy.scrollTo(placedResults[i].id,anchor:.center)}
            }
        }.id(ink ? "ink"+String(section.rawValue):group.rawValue+query)
        .transition(.opacity)
        .animation(reduce ? nil:.easeOut(duration:0.14),value:section)
    }
    private var addWork:some View {
        Button {confirm=true} label:{
            Label(orbitText("Dördünü ekle","Add all four"),systemImage:"plus")
                .font(.system(size:13,weight:.semibold))
                .padding(.horizontal,14).frame(height:33)
                .foregroundStyle(scheme == .dark ? Color.black:Color.white)
                .background(scheme == .dark ? Color.rgb(0xc6f389):Color.rgb(0x233d35),in:Capsule())
        }.buttonStyle(.plain)
        .disabled(!desk.writable || desk.arranging || desk.placement != nil)
        .confirmationDialog(orbitText("Çalışma kartları bu profile eklensin mi?","Add study cards to this profile?"),isPresented:$confirm){
            Button(orbitText("Düzeni ekle","Add layout")){desk.addInkWork()}
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
        } message:{Text(orbitText("Mevcut kartların yerleri korunur. Yalnızca eksik kartlar eklenir.","Keeps existing positions and only adds missing cards."))}
    }
    private var categoryList:some View {
        LazyVGrid(columns:[GridItem(.flexible(),spacing:14),GridItem(.flexible())],spacing:12) {
            ForEach(categories){tab in
                Button {select(tab)} label:{
                    HStack(spacing:13){
                        Image(systemName:tab.info.1).font(.system(size:19)).frame(width:33)
                            .foregroundStyle(Color.rgb(scheme == .dark ? 0xcbf983:0x275c4b))
                        Text(tab.info.0).font(.headline)
                        Spacer()
                        Image(systemName:"chevron.right").foregroundStyle(.secondary)
                    }.padding(16).frame(height:62).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:14))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
    private func rows(_ entries:[CatalogEntry],selection:CatalogEntry?)->some View {
        LazyVStack(spacing:4) {
            ForEach(entries){entry in
                HStack(spacing:7) {
                    CatalogButton(desk:desk,key:"thumbnail."+entry.dragKey,source:{entry.draft(in:desk,group:group)}){
                        HStack(spacing:12){
                            Image(systemName:entry.symbol).font(.system(size:17,weight:.medium))
                                .frame(width:38,height:38)
                                .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:11))
                            Text(entry.name).font(.system(size:14,weight:.medium))
                            if entries.contains(where:{$0 != entry && $0.name==entry.name}),case .panel=entry {
                                Text(orbitText("Klasik","Classic")).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName:"chevron.right").font(.system(size:12)).foregroundStyle(.secondary)
                        }.padding(.vertical,8).contentShape(Rectangle())
                    }.accessibilityLabel(entry.name)
                    CatalogActions(desk:desk,entry:entry,group:group)
                }.padding(.horizontal,10).buttonStyle(.plain)
                .background(entry==selection ? Color.accentColor.opacity(0.11):Color.clear,in:RoundedRectangle(cornerRadius:12))
                .id(entry)
                if entry != entries.last {Divider().padding(.leading,60)}
            }
        }
    }
    private var empty:some View {
        ContentUnavailableView(group == .favorites ? orbitText("Yıldızla favorilerine ekle","Star a card to add it here"):orbitText("Eşleşme yok","No matches"),systemImage:group == .favorites ? "star":"magnifyingglass")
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

                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if !visible {Button(orbitText("Sabitle","Pin")){desk.pin(t)}}
                            else {Button {desk.togglePin(t)}label:{Image(systemName:desk.board.pinned.contains(t.id) ? "pin.fill":"pin")}.help(orbitText("Hızlı erişim","Quick access"))}
                            Button {desk.editing=t}label:{Image(systemName:"chevron.right")}.accessibilityLabel(orbitText("Düzenle","Edit"))
                        }.padding(10).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:11))
                    }
                }
            }
        }
    }
    private func adjust(_ delta:Int){
        let count=group == .desktop ? placedResults.count:choices.count
        guard count>0 else{return}
        index=min(count-1,max(0,index+delta))
    }
    private func pick(){
        if group == .desktop {
            let list=placedResults
            if !list.isEmpty {desk.editing=list[min(max(0,index),list.count-1)]}
        } else {
            let list=choices
            if !list.isEmpty {desk.editing=list[min(max(0,index),list.count-1)].draft(in:desk,group:group)}
        }
    }
}

extension Array where Element==CatalogEntry {
    var recommended:[CatalogEntry] {
        // Prefer one design per task. Explicit search and favorites use the full index.
        var covered=Set<Kind>(),result=[CatalogEntry]()
        for entry in self {
            if case .ink=entry {result.append(entry);covered.insert(entry.kind)}
        }
        for entry in self where !CatalogEntry.secondary.contains(entry) {
            if case .ink=entry {continue}
            if entry == .panel(.friends) || entry == .panel(.shuttle) || covered.insert(entry.kind).inserted {
                result.append(entry)
            }
        }
        return result
    }
    var otherDesigns:[CatalogEntry] {
        let primary=Set(recommended)
        return filter{!primary.contains($0)}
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
