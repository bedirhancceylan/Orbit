import SwiftUI
import AppKit

extension Desktop {
    var current: OrbitProfile { board.current }
    var visibleItems:[Tile] { let p=current, ids=p.exposed; return p.placements.compactMap{ids.contains($0.id) ? item($0.id) : nil} }
    var activeTimers:[Tile] { items.filter{$0.kind.isTimer && ($0.timer.running || $0.timer.paused || $0.timer.ringing)} }
    var preferredDisplay:NSScreen? { NSScreen.screens.first{$0.displayKey==current.display} ?? NSScreen.main }
    var defaultStyle:Finish {current.style ?? preferences.style}
    var defaultScale:Double {current.scale ?? preferences.scale}
    func item(_ id:UUID)->Tile? { itemsByID[id] }
    func stack(for id:UUID)->OrbitStack? {current.stacks.first{$0.members.contains(id)}}
    func capture() {
        var p=current
        for index in p.placements.indices {
            guard let t=item(p.placements[index].id) else{continue}
            p.placements[index]=OrbitLocation(t.record)
        }
        if p != current {board.current=p}
    }
    func reconcile() {
        let ids=current.exposed
        for id in Array(panels.keys) where !ids.contains(id) {panels.removeValue(forKey:id)?.dispose()}
        let stacked=Set(current.stacks.map(\.selected))
        var occupied=iconProtection.rects
        let ordered=current.placements.map(\.id).filter{ids.contains($0)}
        // Saved positions take precedence in profile order, with locked cards first.
        for id in ordered.filter({item($0)?.locked==true}) + ordered.filter({item($0)?.locked==false}) {
            guard let t=item(id) else{continue}
            if let panel=panels[t.id] {panel.arrange(restore:true,avoiding:occupied)}
            else {
                let panel=DeskPanel(t,desk:self,show:!preferences.hidden,avoiding:occupied)
                if preferences.hidden {panel.conceal()}
                panels[t.id]=panel
            }
            if panels[id]?.canFit==true {
                occupied.append(CGRect(origin:t.origin,size:t.windowSize))
                if stacked.contains(id) {syncGroup(t)}
            }
            panels[id]?.chrome.refresh(self,id,stack:stacked.contains(id))
        }
        selectWidgets(selectedWidgets.intersection(ids))
    }
    func applyProfile(){
        selectWidgets([])
        for place in current.placements {
            guard let t=item(place.id) else{continue}
            place.apply(t)
            if t.followsStyle && t.finish != defaultStyle { t.finish=defaultStyle }
            if t.followsScale && t.scale != defaultScale && (current.scale != nil || place.scale==preferences.scale) {t.scale=defaultScale}
        }
        reconcile()
    }
    func selectProfile(_ id:UUID) {
        guard writable, id != board.active,board.profiles.contains(where:{$0.id==id}),placement==nil else{return}
        if arranging {finishEditing(cancel:false)}
        capture(); editing=nil; board.active=id; board.undo=nil;firstRun=false

        if !current.initialized {
            guard let screen=preferredDisplay else{message="Ekran bulunamadı";return}
            board.current.initialized=true
            let starters=current.type.starters
            let boxes=Self.sampleLayout(in:screen.visibleFrame,scale:defaultScale,occupied:iconProtection.rects,ids:starters.map{$0.0})
            for (i,pair) in starters.enumerated() {
                let id=pair.0
                var row=id.record(style:defaultStyle,scale:boxes.indices.contains(i) ? boxes[i].2 : defaultScale)
                row.origin=boxes.indices.contains(i) ? boxes[i].1.origin : screen.visibleFrame.origin
                let tile=Tile(row)
                if !pair.1.isEmpty {tile.setMode(pair.1)}
                track(tile,restoring:false)
                if boxes.indices.contains(i) { board.current.put(OrbitLocation(tile.record)) }
                else if let point=freeSpot(tile) {tile.origin=point;board.current.put(OrbitLocation(tile.record))}
                else {board.pinned.insert(tile.id);message="Ekran dolu. Yerleşmeyen kartlara Hub’dan erişebilirsin."}
            }
        }
        applyProfile();tick();save()
    }
    func removeProfile(_ id:UUID) {
        guard board.profiles.count>1,let other=board.profiles.first(where:{$0.id != id}) else{return}
        if board.active==id {selectProfile(other.id)}
        board.profiles.removeAll{$0.id==id};save()
    }
    func changeDisplay(_ display:NSScreen) {
        rememberLayout()
        var p=current
        p.display=display.displayKey
        for i in p.placements.indices {p.placements[i].spot?.screen=display.displayKey}
        board.current=p
        applyProfile();save()
    }
    func rememberLayout() {
        guard !arranging else{return}
        capture();board.undo=current
    }
    func toggleEditing() {
        if arranging {finishEditing(cancel:false);return}
        if preferences.hidden {toggleVisibility()}
        capture();editStart=current;arranging=true
        marquee.start(self);marquee.editing(true)
        closeHub();closeLibrary();showEditBar()
    }
    func finishEditing(cancel:Bool) {
        guard arranging else{return}
        for panel in panels.values {panel.cancelDrag()}
        controlWindow?.orderOut(nil);controlWindow?.contentView=nil;controlWindow?.close();controlWindow=nil
        arranging=false
        marquee.editing(false);selectWidgets([])
        if let start=editStart {
            if cancel {board.current=start;applyProfile()} else {board.undo=start}
        }
        editStart=nil;save()
    }
    func undoLayout(){
        guard let undo=board.undo,undo.id==board.active else{return}
        capture()
        board.current=undo;board.undo=nil
        applyProfile();save()
    }
    func toggleFavorite(_ id:PanelID) {
        if !board.favorites.insert(id).inserted {board.favorites.remove(id)}
        save()
    }
    func toggleToolFavorite(_ kind:Kind) {
        guard writable,kind.canFavoriteAsTool else{return}
        var tools=board.toolFavorites ?? []
        if !tools.insert(kind).inserted {tools.remove(kind)}
        board.toolFavorites=tools
        save()
    }
    func togglePin(_ tile:Tile) {
        if !board.pinned.insert(tile.id).inserted {board.pinned.remove(tile.id)}
        save()
    }
    func freeSpot(_ tile:Tile,near point:CGPoint?=nil)->CGPoint? {
        guard let screen=preferredDisplay else{return nil}
        let area=screen.visibleFrame,size=tile.windowSize
        let preferred=point ?? CGPoint(x:area.minX+16,y:area.maxY-size.height-16)
        var boxes=iconProtection.rects
        let ids=current.exposed
        for loc in current.placements where ids.contains(loc.id) && loc.id != tile.id {
            guard let t=item(loc.id) else{continue}
            boxes.append(CGRect(origin:t.origin,size:t.windowSize))
        }
        return FreePlacement(in:area,size:size,avoiding:boxes,density:screen.backingScaleFactor).nearest(to:preferred)
    }
    func pin(_ tile:Tile,at pos:CGPoint?=nil){
        guard writable else{return}
        guard tile.isPreview || !current.contains(tile.id) else {beginPlacement(tile);return}
        iconProtection.refresh()
        guard let target=freeSpot(tile,near:pos) else {noRoom();return}
        rememberLayout()
        let selected=tile.isPreview ? Tile(tile.record) : tile
        selected.origin=target;selected.spot=nil
        if preferences.hidden {toggleVisibility()}
        install(selected);tick();save();editing=selected
    }
    func detach(_ tile:Tile){
        rememberLayout()
        board.current.remove(tile.id);reconcile()
        editing=nil;save()
    }
    func deletePermanently(_ tile:Tile) {
        focus.remove(tile)
        if tile.panel == .calendar || tile.panel == .shuttle {tile.campus.remove(tile)}
        if tile.panel == .three {MainActor.assumeIsolated { tile.studySession.shutdown() }}
        tile.stopSound();tile.desktop=nil
        changes.removeValue(forKey:tile.id)
        panels.removeValue(forKey:tile.id)?.dispose()
        for i in board.profiles.indices {board.profiles[i].remove(tile.id)}
        board.pinned.remove(tile.id);board.undo=nil;editStart?.remove(tile.id)
        itemsByID[tile.id]=nil;timed[tile.id]=nil;items.removeAll{$0.id==tile.id}
        if editing?.id==tile.id {editing=nil}
        reconcile();tick();save()
    }
    func startFocus(label:String,minutes:Int){
        guard (1...1440).contains(minutes) else{return}
        if let occupied=items.first(where:{$0.isStudyMode && ($0.timer.running || $0.timer.paused || $0.timer.ringing)}) {
            show(occupied)
            message=orbitText("Mevcut odak turunu bitir veya sıfırla.","Finish or reset the current focus first.")
            return
        }
        let timer=visibleItems.first(where:{$0.isStudyMode}) ?? Tile(PanelID.timer.record(style:defaultStyle,scale:defaultScale))
        if item(timer.id)==nil {
            timer.setStudyMode(true)
            if let origin=freeSpot(timer) {timer.origin=origin;install(timer)}
            else {track(timer,restoring:false);board.pinned.insert(timer.id)}
        }
        focus.start(tile:timer,label:StudyTopic.clean(label).isEmpty ? timer.label:label,minutes:minutes)
        tick(); save()
    }
    func addStackMenu(_ menu:NSMenu,_ t:Tile) {
        if let group=stack(for:t.id){
            let sub=menu.child(orbitText("Yığın","Stack"))
            for id in group.members {
                if let tile=item(id) {sub.command(tile.modeTitle,checked:id==t.id){[weak self] in self?.reveal(id)}}
            }
            sub.command("Sırada öne taşı"){[weak self] in self?.reorder(t.id)}
            sub.command("Yığından ayır"){[weak self] in self?.split(t.id)}
        } else {
            let fits=visibleItems.filter{$0.id != t.id && $0.scaled==t.scaled}
            if !fits.isEmpty {
                let sub=menu.child(orbitText("Yığın oluştur","Create stack"))
                for other in fits {sub.command(other.modeTitle){[weak self] in self?.join(t.id,other.id)}}
            }
        }
        menu.command(arranging ? "Düzenlemeyi bitir":"Masaüstünü düzenle"){[weak self] in self?.toggleEditing()}
    }
    func join(_ id:UUID,_ target:UUID){
        rememberLayout()
        guard let a=item(id),let b=item(target),a !== b else{return}
        let sizes=[a.id:a.scaled,b.id:b.scaled]
        guard board.current.merge(id,into:target,sizes:sizes) else{return}
        applyProfile();save()
    }
    func rotate(_ id:UUID,by n:Int){
        guard let i=current.stacks.firstIndex(where:{$0.members.contains(id)}) else{return}
        board.current.stacks[i].advance(by:n)
        reconcile();save()
    }
    func reveal(_ id:UUID){
        guard let i=current.stacks.firstIndex(where:{$0.members.contains(id)}) else{return}
        board.current.stacks[i].selected=id
        reconcile();save()
    }
    func reorder(_ id:UUID){
        guard let i=current.stacks.firstIndex(where:{$0.members.contains(id)}) else{return}
        rememberLayout()
        board.current.stacks[i].members.removeAll{$0==id}
        board.current.stacks[i].members.insert(id,at:0)
        save()
    }
    func split(_ id:UUID) {
        guard let tile=item(id) else{return}
        guard let screen=panels[stack(for:id)?.selected ?? id]?.screen ?? preferredDisplay else{return}
        let boxes=iconProtection.rects+panels.values.filter(\.canFit).map(\.frame)
        guard let point=FreePlacement(in:screen.visibleFrame,size:tile.windowSize,avoiding:boxes,
                                      density:screen.backingScaleFactor).nearest(to:tile.origin) else{noRoom();return}
        rememberLayout();board.current.unstack(id)
        tile.origin=point;tile.spot=nil
        board.current.put(OrbitLocation(tile.record))
        reconcile();save()
    }
    func syncGroup(_ tile:Tile) {
        guard let g=stack(for:tile.id) else{return}
        board.current.moveGroup(tile.id,origin:tile.origin,spot:tile.spot)
        for other in g.members where other != tile.id {item(other)?.origin=tile.origin;item(other)?.spot=tile.spot}
    }
}

/// Each desktop window subscribes only to edit and stack changes, not to
/// catalog queries, inspector focus, save status or settings sheets.
final class PanelChrome:ObservableObject {
    @Published var arranging=false
    @Published var highlighted=false
    @Published var stacked=false
    func refresh(_ desk:Desktop,_ id:UUID,stack:Bool?=nil) {
        let active=desk.selectedWidgets.contains(id)
        if highlighted != active {highlighted=active}
        if arranging != desk.arranging {arranging=desk.arranging}
        if let stack,stacked != stack {stacked=stack}
    }
}
struct DesktopFace:View {
    @ObservedObject var tile:Tile
    let desk:Desktop
    @ObservedObject var chrome:PanelChrome
    @State private var hover=false
    var body:some View {
        ScaledFace(tile:tile,shadow:false)
        .background {
            // A Clear card still has a grab surface, excluding its rounded corners.
            RoundedRectangle(cornerRadius:Metrics.radius(tile.size)*tile.scale,style:.continuous)
                .fill(.black.opacity(0.012))
        }
        .overlay {
            if chrome.highlighted {
                RoundedRectangle(cornerRadius:Metrics.radius(tile.size)*tile.scale,style:.continuous)
                    .fill(Color.accentColor.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius:Metrics.radius(tile.size)*tile.scale,style:.continuous)
                        .strokeBorder(Color.accentColor,lineWidth:3))
                    .allowsHitTesting(false)
            } else if chrome.arranging {
                RoundedRectangle(cornerRadius:Metrics.radius(tile.size)*tile.scale,style:.continuous)
                    .strokeBorder(.white.opacity(0.7),lineWidth:1.5)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment:.top) {
            if chrome.stacked && (hover || chrome.arranging) {
                HStack(spacing:4){
                    Button {desk.rotate(tile.id,by:-1)} label:{Image(systemName:"chevron.left").frame(width:26,height:18)}.accessibilityLabel("Önceki")
                    Button {desk.rotate(tile.id,by:1)} label:{Image(systemName:"chevron.right").frame(width:26,height:18)}.accessibilityLabel("Sonraki")
                }.font(.caption.bold()).buttonStyle(.plain).foregroundStyle(.white).background(.black.opacity(0.75),in:Capsule())
            }
        }.onHover {if chrome.stacked && hover != $0 {hover=$0}}
    }
}

private final class LayoutBar:NSPanel {
    weak var owner:Desktop?
    override var canBecomeKey:Bool {true}
    override func cancelOperation(_ sender:Any?){owner?.finishEditing(cancel:true)}
}
extension Desktop {
    func showEditBar(){
        guard let area=preferredDisplay?.visibleFrame else{return}
        let frame=CGRect(x:area.midX-235,y:area.maxY-58,width:470,height:48)
        let bar=LayoutBar(contentRect:frame,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        bar.owner=self;bar.level = .floating;bar.hidesOnDeactivate=false
        bar.backgroundColor = .clear;bar.isOpaque=false;bar.isReleasedWhenClosed=false
        bar.isMovableByWindowBackground=true
        let view=NSHostingView(rootView:HStack(spacing:12){
            Image(nsImage:OrbitMark.template)
            Text(orbitText("Sürükleyerek seç · ⌘ ile ekle","Drag to select · ⌘ to add")).font(.callout.weight(.medium)).lineLimit(1)
            Spacer()
            Button(orbitText("İptal","Cancel")){[weak self] in self?.finishEditing(cancel:true)}.keyboardShortcut(.cancelAction)
            Button(orbitText("Bitti","Done")){[weak self] in self?.finishEditing(cancel:false)}.keyboardShortcut(.defaultAction)
        }.padding(.horizontal,12).frame(width:470,height:48).background(.regularMaterial,in:Capsule()))
        view.sizingOptions=[];bar.contentView=view
        controlWindow=bar;bar.makeKeyAndOrderFront(nil)
    }
}
