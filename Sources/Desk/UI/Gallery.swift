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
    @State private var scroll=ScrollPosition()
    @State private var offsets=[String:CGFloat]()
    @State private var focusBeforePreview=false
    @State private var conductor=CatalogConductor()
    @State private var exposed=false
    @State private var appVisible=true
    /// False for the moment in which a page comes, and the side from which it comes.
    @State private var settled=true
    @State private var origin=CGSize.zero
    /// Counts the pages that came. Quick clicks can end on the page that is drawn already, and that one has to come back too.
    @State private var arrivals=0
    @State private var detail=CatalogDetail()
    @Namespace private var plates
    /// The detail opens with a click. Return and Esc wait for nothing.
    private var passage:Animation? {CatalogPage.keyed ? nil:CardLook.motion(.change,reduced:reduce)}
    private var motionAllowed:Bool {
        exposed && appVisible && !reduce && !desk.isDesktopIdle && desk.opening==nil &&
        desk.editing==nil && desk.placement==nil && desk.catalogPlan==nil &&
        !desk.settingsVisible && !desk.connectionsVisible && !desk.socialVisible && desk.hiddenCardID==nil
    }
    @FocusState private var categoryFocus:OrbitTab?
    @State private var previousCategory:OrbitTab?
    private var pageKey:String {ink ? "ink.\(section.rawValue)":group.rawValue+"."+query}
    @FocusState private var searching:Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var style:ShellStyle {ShellStyle(scheme)}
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
        let search=CatalogQuery(query,placed:true)
        return desk.items.inProfileOrder(desk.current).filter {$0.catalogMatches(search)}
    }
    private var choices:[CatalogEntry] {
        if ink {return section.cards.map(CatalogEntry.ink)}
        guard !directory && group != .desktop else{return []}
        return desk.displayedCatalog(query,group:group)
    }
    private func select(_ tab:OrbitTab,collection:Bool=false,opens:Bool=false){
        let page=pageKey,from=CatalogPage.place(desk.tab,collection:ink)
        desk.query="";desk.tab=tab;desk.inkCollection=collection
        index = -1;searching=false
        if pageKey != page {arrive(CatalogPage.side(from:from,to:CatalogPage.place(tab,collection:collection),opens:opens))}
    }
    private func select(_ item:CollectionSection) {
        guard item != section else{return}
        arrive(CatalogPage.row(from:section.rawValue,to:item.rawValue))
        section=item
    }
    /// The next page starts a little to the side of its button. What a key opens is there at once.
    private func arrive(_ from:CGSize) {
        guard !CatalogPage.keyed else{return}
        origin=from
        settled=false
        arrivals+=1
    }
    var body:some View {
        GeometryReader{proxy in
            let mini=proxy.size.width<806
            let width=proxy.size.width-(mini ? 0:201)
            HStack(spacing:0){
                if !mini {side;Divider()}
                VStack(spacing:0){
                    toolbar(mini, width:width, offer:desk.catalogOffer)
                    if desk.failure != nil {LayoutNotice(desk:desk).padding(.horizontal,16)}
                    else if let note=desk.message {banner(note)}
                    browser(width:min(width-44,664))
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    .animation(CardLook.motion(.arrive,reduced:reduce),value:desk.message==nil)
            }
            .background(MeterVisibility(visible:$exposed))
            .environment(\.catalogConductor,conductor)
            .onChange(of:motionAllowed,initial:true){_,enabled in conductor.allow(enabled)}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didHideNotification)){_ in appVisible=false}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didUnhideNotification)){_ in appVisible=true}
            .onDisappear {conductor.allow(false)}
            .onContinuousHover {phase in
                if case .active=phase {conductor.interact()}
            }
            .background(style.window).foregroundStyle(style.text).tint(style.accent)
            .allowsHitTesting(desk.editing==nil)
            .accessibilityHidden(desk.editing != nil)
            .overlay {
                if let tile=desk.editing,tile.isPreview {
                    style.scrim.onTapGesture {desk.editing=nil}
                    CatalogPreview(desk:desk,tile:tile,available:proxy.size) {detail.sent=true}.id(tile.id)
                        .clipShape(RoundedRectangle(cornerRadius:24,style:.continuous))
                        .overlay(RoundedRectangle(cornerRadius:24,style:.continuous).strokeBorder(style.edge))
                        .shadow(color:.black.opacity(0.22),radius:24,y:9)
                        .transition(CatalogPassage(detail:detail))
                        .accessibilityAddTraits(.isModal)
                }
            }
            .animation(passage,value:desk.editing?.id)
            .sheet(item:$desk.catalogPlan) {plan in CatalogConfirmation(desk:desk,plan:plan)}
            .alert(orbitText("Kart bu profilde görünmüyor","Card is hidden in this profile"),
                   isPresented:Binding(get:{desk.hiddenCardID != nil},set:{if !$0 {desk.hiddenCardID=nil}}),
                   presenting:desk.hiddenCardID) {id in
                Button(orbitText("Göster","Show")) {desk.revealStoredCard(id)}
                Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
            }
            .sheet(isPresented:$desk.settingsVisible){OrbitSettings(desk:desk)}
            .sheet(isPresented:$desk.socialVisible){CommunitySheet(desk:desk,model:desk.social)}
            .sheet(isPresented:$desk.connectionsVisible){ConnectionCenter(desk:desk)}
        }
        .overlay {
            if let id=desk.opening {OrbitOpening {desk.dismissOpening(id)}.id(id)}
        }
        .ignoresSafeArea()
        .background {
            if desk.editing==nil { Button(""){searching=true}.keyboardShortcut("f").hidden() }
        }
        .onChange(of:desk.searchRequest){_,_ in if desk.editing==nil && !desk.hubIsVisible {searching=true}}
        .onChange(of:desk.query){_,_ in index = -1}
        .onChange(of:desk.editing?.id) {_,id in
            if id != nil {detail.sent=false;focusBeforePreview=searching;searching=false}
            else if focusBeforePreview {searching=true;focusBeforePreview=false}
        }
        .onChange(of:section){_,_ in index = -1}
        .onChange(of:desk.tab){_,_ in index = -1;desk.editing=nil}
        .onChange(of:desk.inkCollection){_,_ in index = -1;desk.editing=nil}
        .onExitCommand {
            if desk.editing != nil {desk.editing=nil}
            else if searching || !desk.query.isEmpty {searching=false;desk.query=""}
            else {desk.closeLibrary()}
        }
    }
    private var side:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:8){
                OrbitSymbol().frame(width:28,height:28).accessibilityHidden(true)
                Text("Orbit").font(ShellStyle.section)
            }.padding(.leading,4).padding(.top,28).padding(.bottom,8)
            ScrollView(showsIndicators:false) {
                VStack(alignment:.leading,spacing:2) {
                    tabButton(.all,collection:true)
                    tabButton(.favorites)
                    tabButton(.desktop)
                    Divider().padding(.vertical,8).padding(.horizontal,8)
                    tabButton(.all)
                    ForEach(categories){t in tabButton(t)}
                }
                // The plate of the open page travels to the next one. A key needs no way.
                .animation(CatalogPage.keyed ? nil:CardLook.travel(reduced:reduce),value:pageKey)
            }
            Divider()
            CatalogTabButton(name:orbitText("Ayarlar","Settings"),icon:"gearshape",selected:false,plates:plates) {desk.settingsVisible=true}
        }.padding(12).frame(width:200).background(style.sidebar)
    }
    private func tabButton(_ tab:OrbitTab,collection:Bool=false)->some View {
        let selected=collection ? ink:(!ink && desk.tab==tab && (query.isEmpty || tab == .desktop))
        let name=collection ? orbitText("Seçki","Collection"):tab.info.0
        return CatalogTabButton(name:name,icon:collection ? "square.grid.2x2.fill":tab.info.1,selected:selected,plates:plates) {
            select(tab,collection:collection)
        }
    }
    func toolbar(_ mini:Bool, width:CGFloat, offer:ReleaseOffer?)->some View {
        let activity = desk.releaseActivity
        let split = mini && width < 724 && (offer != nil || activity != nil)
        return VStack(spacing:0) {
            toolbarRow(mini,offer:split ? nil:offer,activity:split ? nil:activity)
            if split {
                Group {
                    if let activity { updateProgress(activity) }
                    else if let offer { updateAction(offer) }
                }
                    .frame(maxWidth:.infinity,alignment:.trailing)
                    .padding(.horizontal,15).padding(.bottom,8)
            }
        }
    }

    private func updateAction(_ offer:ReleaseOffer)->some View {
        Button { desk.chooseRelease() } label: {
            HStack(spacing:6) {
                Image(systemName:"arrow.down.circle.fill").font(.system(size:15))
                Text(offer.label).lineLimit(1)
            }
            .padding(.horizontal,4)
        }
        .buttonStyle(ShellButton(.quiet))
        .background(style.accent.opacity(0.10),in:RoundedRectangle(cornerRadius:10,style:.continuous))
        .fixedSize()
        .help(offer.help)
        .accessibilityIdentifier("Orbit.Catalog.Update")
        .accessibilityLabel(offer.label)
        .accessibilityHint(offer.help)
    }

    /// Takes the place of the button, so a click always has a visible answer.
    private func updateProgress(_ text:String)->some View {
        HStack(spacing:7) {
            ProgressView().controlSize(.small)
            Text(text).font(ShellStyle.action).monospacedDigit().lineLimit(1)
        }
        .padding(.horizontal,11).frame(height:32)
        .background {
            GeometryReader { area in
                ZStack(alignment:.leading) {
                    style.accent.opacity(0.10)
                    style.accent.opacity(0.22).frame(width:area.size.width*(desk.releaseProgress ?? 0))
                        .animation(CardLook.travel(reduced:reduce),value:desk.releaseProgress)
                }
            }.clipShape(RoundedRectangle(cornerRadius:10,style:.continuous))
        }
        .fixedSize()
        .accessibilityElement(children:.ignore).accessibilityLabel(text)
        .accessibilityIdentifier("Orbit.Catalog.Updating")
    }

    private func toolbarRow(_ mini:Bool,offer:ReleaseOffer?,activity:String?)->some View {
        HStack(spacing:12){
            if mini {
                Menu {
                    Button(orbitText("Seçki","Collection")){select(.all,collection:true)}
                    ForEach(OrbitTab.allCases){t in Button(t.info.0){select(t)}}
                } label:{
                    Label(ink ? orbitText("Seçki","Collection"):desk.tab.info.0,systemImage:"sidebar.left")
                        .font(ShellStyle.action).lineLimit(2)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(minWidth:62,maxWidth:144)
                .accessibilityLabel(orbitText("Gezinme","Browse"))
            }
            HStack(spacing:7){
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField(group == .desktop ? orbitText("Ekli kartlarda ara","Search added cards"):orbitText("Kart ara","Search cards"),text:$desk.query).textFieldStyle(.plain)
                    .focused($searching).onSubmit{pick()}
                    .onKeyPress(keys:[.downArrow,.upArrow]){key in
                        adjust(key.key == .upArrow ? -1:1);return .handled
                    }
                if desk.query.isEmpty {Text("⌘F").font(ShellStyle.note).foregroundStyle(style.muted)}
                else {Button{desk.query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel(orbitText("Temizle","Clear"))}
            }.padding(.horizontal,12).frame(height:34).frame(minWidth:115,maxWidth:320)
             .background(style.input,in:RoundedRectangle(cornerRadius:11))
             .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(searching ? style.accent:style.edge))
            Spacer(minLength:0)
            if let activity { updateProgress(activity) }
            else if let offer { updateAction(offer) }
            OrbitProfileMenu(desk:desk)
            Menu {
                Button(orbitText("Masaüstünü düzenle","Edit desktop")){desk.toggleEditing()}
                Button(desk.preferences.hidden ? orbitText("Kartları göster","Show cards"):orbitText("Kartları gizle","Hide cards")){desk.toggleVisibility()}
                Button(orbitText("Son düzeni geri al","Undo layout")){desk.undoLayout()}.disabled(desk.board.undo==nil)
                Button(orbitText("Başlangıç düzeni","Starter layout")) {
                    desk.catalogPlan=CatalogPlan(profile:desk.board.active,study:false)
                }.disabled(!desk.writable || desk.arranging || desk.placement != nil)
                Divider()
                Button(orbitText("Hızlı erişim","Quick access")){desk.toggleHub()}
                Button(orbitText("Günlük çalışma","Study history")){desk.showFocusHistory()}
                Button(orbitText("Yakınlar ve hesap…","Close friends and account…")){desk.showCommunity()}
                Button(orbitText("Bağlantılar…","Connections…")){desk.connectionsVisible=true}
                Divider()
                Button(orbitText("Menü çubuğuna küçült","Minimize to menu bar")){desk.window?.performMiniaturize(nil)}
                Button(orbitText("Ayarlar…","Settings…")){desk.settingsVisible=true}
                Button(orbitText("Yardım","Help")){desk.help()}
            } label:{Image(systemName:"ellipsis.circle").font(.title3)}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(orbitText("Diğer işlemler","More actions"))
        }.padding(.horizontal,mini ? 15:24).padding(.top,mini ? 30:20).padding(.bottom,mini ? 8:14)
    }
    private func banner(_ text:String)->some View {
        let color=desk.noticeSucceeded ? style.accent:style.warning
        return HStack {
            Image(systemName:desk.noticeSucceeded ? "checkmark.circle.fill":"exclamationmark.circle").foregroundStyle(color)
            Text(text).font(ShellStyle.body)
            Spacer()
            Button {desk.message=nil} label:{Image(systemName:"xmark").font(.system(size:12,weight:.medium))}
                .buttonStyle(ShellButton(.icon)).accessibilityLabel(orbitText("Kapat","Close"))
        }.padding(.leading,12).padding(.trailing,4).padding(.vertical,4)
            .background(style.panel,in:RoundedRectangle(cornerRadius:12,style:.continuous)).padding(.horizontal,16)
            .transition(AnyTransition.offset(y:-8).combined(with:.opacity))
    }
    private func browser(width:CGFloat)->some View {
        let list=choices
        let selection=list.indices.contains(index) ? list[index]:nil
        let key=pageKey
        let bodyWidth=width<550 && !directory ? min(width,320):width
        return ScrollViewReader {proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    sectionTitle
                    if ink {collectionTabs}
                    // The title and the choices stay where they are, only what they stand for comes from its side.
                    Group {
                        if directory {categoryList(width)}
                        else if group == .desktop {placed(bodyWidth)}
                        else if list.isEmpty {empty}
                        else {
                            Label(orbitText("Önizleme","Preview"),systemImage:"eye")
                                .font(ShellStyle.note).foregroundStyle(style.muted)
                                .opacity(desk.editing==nil ? 1:0)
                            // Another page is another grid. Only the results of one search give their places to each other.
                            CatalogGrid(desk:desk,entries:list,group:group,width:bodyWidth,selection:selection)
                                .id(query.isEmpty ? key:"search")
                        }
                    }.opacity(settled ? 1:0).offset(settled || reduce ? CGSize.zero:origin)
                }
                .frame(width:bodyWidth,alignment:.leading).frame(maxWidth:.infinity)
                .padding(.top,5).padding(.bottom,24)
            }
            .scrollPosition($scroll)
            .onScrollPhaseChange {_,phase in conductor.scroll(phase != .idle)}
            .task(id:key) {
                conductor.interact()
            }
            .task(id:arrivals) {
                guard !settled else{return}
                await Task.yield()
                guard !Task.isCancelled else{return}
                withAnimation(reduce ? Animation.easeOut(duration:CardLook.Pace.press.rawValue):CardLook.motion(.arrive,reduced:false)) {settled=true}
            }
            .onScrollGeometryChange(for:CGFloat.self){$0.contentOffset.y} action:{_,value in
                if value.isFinite {offsets[key]=max(value,0)}
            }
            .onChange(of:key){_,to in
                scroll.scrollTo(y:offsets[to] ?? 0)
                if directory {categoryFocus=previousCategory}
            }
            .onChange(of:index){_,i in
                if list.indices.contains(i) {proxy.scrollTo(list[i],anchor:.center)}
                else if group == .desktop && placedResults.indices.contains(i) {proxy.scrollTo(placedResults[i].id,anchor:.center)}
            }
        }
    }
    private var sectionTitle:some View {
        HStack(spacing:8) {
            Text(title).font(ShellStyle.heading).tracking(CardLook.Role.figure.tracking).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
            if ink && section == .work {
                Button {
                    desk.catalogPlan=CatalogPlan(profile:desk.board.active,study:true)
                } label:{Label(orbitText("Dördünü ekle","Add all four"),systemImage:"plus")}
                    .buttonStyle(ShellButton(.primary))
                    .disabled(!desk.writable || desk.arranging || desk.placement != nil)
            }
            if group == .desktop {
                IconProtectionButton(model:desk.iconProtection,desk:desk)
                Button(orbitText("Düzenle","Edit")){desk.toggleEditing()}.buttonStyle(ShellButton())
            }
        }
    }

    private var collectionTabs:some View {
        CardSegments(options:CollectionSection.allCases,selection:section,title:{$0.title}) {select($0)}
    }

    private func categoryList(_ width:CGFloat)->some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:width<550 ? 1:2),spacing:12) {
            ForEach(categories){tab in
                Button {previousCategory=tab;select(tab,opens:true)} label:{
                    HStack(spacing:12) {
                        Image(systemName:tab.info.1).font(.system(size:17)).frame(width:24).foregroundStyle(style.muted)
                        Text(tab.info.0).font(ShellStyle.action).fixedSize(horizontal:false,vertical:true)
                        Spacer(minLength:4)
                        Image(systemName:"chevron.right").font(.system(size:12,weight:.medium)).foregroundStyle(style.muted)
                    }.padding(.horizontal,16).frame(minHeight:56)
                }.buttonStyle(ShellPlate()).focused($categoryFocus,equals:tab)
            }
        }
    }

    private var empty:some View {
        let favorite=group == .favorites
        let resume=query.isEmpty
        return VStack(spacing:16) {
            Image(systemName:favorite ? "star":resume ? "macwindow":"magnifyingglass")
                .font(.system(size:28)).foregroundStyle(style.muted)
            Text(favorite ? orbitText("Yıldızla favorilerine ekle","Star a card to add it here"):resume ? title:orbitText("Eşleşme yok","No matches"))
                .font(ShellStyle.section).multilineTextAlignment(.center)
            Button(resume ? (favorite ? orbitText("Seçki","Collection"):orbitText("İlk kartı ekle","Add your first card")):orbitText("Temizle","Clear")) {
                if resume {select(.all,collection:true)} else {desk.query=""}
            }.buttonStyle(ShellButton(.primary))
        }.frame(maxWidth:.infinity).padding(.vertical,44)
    }
    private func placed(_ width:CGFloat)->some View {
        let ids=Set(desk.current.placements.map(\.id))
        let results=placedResults
        return VStack(alignment:.leading,spacing:12){
            if results.isEmpty {empty}
            ForEach([true,false],id:\.self){visible in
                let rows=results.filter{ids.contains($0.id)==visible}
                if !rows.isEmpty {
                    Text(visible ? desk.current.title:orbitText("Diğer kayıtlar","Other saved cards")).font(ShellStyle.action).foregroundStyle(style.muted)
                    CatalogPlacedGrid(desk:desk,tiles:rows,current:visible,width:width,
                                      selected:results.indices.contains(index) ? results[index].id:nil)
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
            if !list.isEmpty {desk.openStoredCard(list[min(max(0,index),list.count-1)])}
        } else {
            let list=choices
            if !list.isEmpty {desk.editing=list[min(max(0,index),list.count-1)].draft(in:desk,group:group)}
        }
    }
}

/// From where a page of the catalog comes. Its button stands above or below the last one in the side list.
/// A category of the overview opens to the right, where its arrow points.
enum CatalogPage {
    /// What a key does is there at once.
    @MainActor static var keyed:Bool {
        let event=NSApp?.currentEvent?.type
        return event == .keyDown || event == .keyUp
    }

    static func place(_ tab:OrbitTab,collection:Bool)->Int {
        if collection {return 0}
        let first:[OrbitTab]=[.favorites,.desktop,.all]
        return 1+(first.firstIndex(of:tab) ?? first.count+(OrbitTab.allCases.firstIndex(of:tab) ?? 0))
    }
    static func side(from:Int,to:Int,opens:Bool)->CGSize {
        opens ? CGSize(width:PagePassage.room,height:0):CGSize(width:0,height:to<from ? -PagePassage.room:PagePassage.room)
    }
    static func row(from:Int,to:Int)->CGSize {CGSize(width:to<from ? -PagePassage.room:PagePassage.room,height:0)}
}

/// Whether the card of the open detail went to the desktop.
final class CatalogDetail {var sent=false}

/// The detail grows a little as it comes and shrinks as it goes. When its card went to the desktop, it rises instead.
/// What leaves keeps its last picture, so it asks only when it moves.
struct CatalogPassage:Transition {
    let detail:CatalogDetail
    func body(content:Content,phase:TransitionPhase)->some View {
        let rises=phase.value>0 && detail.sent
        return content.scaleEffect(phase.isIdentity || rises ? 1:0.96).offset(y:rises ? -24:0).opacity(phase.isIdentity ? 1:0)
    }
}

/// One line of the side list. The plate belongs to the whole list and lies under the open page.
private struct CatalogTabButton:View {
    let name:String
    let icon:String
    let selected:Bool
    let plates:Namespace.ID
    let open:()->Void
    @State private var over=false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let style=ShellStyle(scheme),shape=RoundedRectangle(cornerRadius:9,style:.continuous)
        Button(action:open) {
            HStack(spacing:8){
                Image(systemName:icon).font(.system(size:14,weight:.medium)).frame(width:20)
                    .foregroundStyle(selected ? style.accent:style.muted).accessibilityHidden(true)
                Text(name).font(ShellStyle.action).foregroundStyle(selected || over ? style.text:style.muted)
                    .lineLimit(2).minimumScaleFactor(0.9)
                Spacer(minLength:0)
            }.padding(.horizontal,8).padding(.vertical,4).frame(minHeight:32).contentShape(Rectangle())
            .background {
                if selected {shape.fill(style.control).matchedGeometryEffect(id:"plate",in:plates)}
                else if over {shape.fill(style.control.opacity(0.5))}
            }
        }.buttonStyle(CardPress()).onHover {over=$0}
            .animation(CardLook.motion(.press,reduced:reduced),value:over)
            .accessibilityAddTraits(selected ? .isSelected:[])
    }
}

extension Array where Element==CatalogEntry {
    // Stable ordering for unfiltered collections. Search keeps exact hits first.
    var galleryOrder:[CatalogEntry] {
        var designs=[CatalogEntry](), others=[CatalogEntry]()
        for item in self {
            if case .ink=item {designs.append(item)} else {others.append(item)}
        }
        return designs+others
    }
    var recommended:[CatalogEntry] {
        // Prefer one design per task. Explicit search and favorites use the full index.
        var covered=Set<Kind>(),result=[CatalogEntry]()
        for entry in self {
            if case .ink(let design)=entry {
                result.append(entry)
                if ![.overlap,.rain,.upcoming,.today,.shuttle].contains(design) {covered.insert(entry.kind)}
            }
        }
        for entry in self where !CatalogEntry.secondary.contains(entry) {
            if case .ink=entry {continue}
            if [.tool(.word),.tool(.flip),.tool(.simpleClock)].contains(entry) {continue}
            if entry == .panel(.friends) || entry == .panel(.shuttle) || covered.insert(entry.kind).inserted {
                result.append(entry)
            }
        }
        return result
    }
    var categoryOrder:[CatalogEntry] {
        let first=recommended
        let primary=Set(first)
        return first+filter{!primary.contains($0)}
    }
}

extension Array where Element==Tile {
    func inProfileOrder(_ profile:OrbitProfile)->[Tile] {
        let current=Set(profile.placements.map(\.id))
        return filter {current.contains($0.id)} + filter {!current.contains($0.id)}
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
        // When SwiftUI moves focus out of the search field, AppKit may
        // deliver Escape directly instead of calling cancelOperation.
        if event.type == .keyDown,event.keyCode==53,
           event.modifierFlags.intersection([.command,.shift,.option,.control,.function]).isEmpty,
           attachedSheet==nil,NSApp.modalWindow==nil,
           let owner,owner.window === self,owner.editing?.isPreview==true,
           owner.placement==nil,owner.catalogPlan==nil,owner.hiddenCardID==nil,
           !owner.settingsVisible,!owner.connectionsVisible,!owner.socialVisible,
           (firstResponder as? NSTextView)?.hasMarkedText() != true {
            owner.editing=nil
            return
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
