import SwiftUI
import AppKit

extension Desktop {
    var current: OrbitProfile { board.current }
    var visibleItems:[Tile] { let p=current, ids=p.exposed; return p.placements.compactMap{ids.contains($0.id) ? item($0.id) : nil} }
    var activeTimers:[Tile] {
        let active=runningCounter().flatMap {item($0.card)}
        let parked=items.filter { tile in
            guard !tile.isPreview,tile.kind.isSessionCounter,tile.id != active?.id else {return false}
            if tile.kind.isTimer {return tile.timer.paused || tile.timer.ringing}
            return ClockRun(tile.options).offset>0
        }
        return active.map {[$0]+parked} ?? parked
    }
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
        var occupied=[CGRect]()
        let ordered=current.placements.map(\.id).filter{ids.contains($0)}
        // Reserve intact slots first. A card from a disconnected display
        // must never take an unaffected card's place on the remaining screen.
        let screens=NSScreen.screens
        let locked=Set(ordered.filter { id in item(id).map(positionLocked) == true })
        let priority=ordered.filter(locked.contains) + ordered.filter{!locked.contains($0)}
        let displays=screens.map(PlacementDisplay.init)
        var reserved=[CGRect]()
        let intact=Set(priority.filter { id in
            guard let tile=item(id) else{return false}
            return PlacementDisplay.reserve(CGRect(origin:tile.origin,size:tile.windowSize),
                                            on:tile.spot?.screen,displays:displays,occupied:&reserved)
        })
        for id in priority.filter({intact.contains($0)}) + priority.filter({!intact.contains($0)}) {
            guard let t=item(id) else{continue}
            if let panel=panels[t.id] {panel.arrange(restore:true,avoiding:occupied)}
            else {
                let panel=DeskPanel(t,desk:self,show:!preferences.hidden,avoiding:occupied)
                if preferences.hidden {panel.conceal()}
                panels[t.id]=panel
            }
            if let panel=panels[id],panel.canFit {occupied.append(panel.layoutFrame)}
            panels[id]?.chrome.refresh(self,id,stack:stacked.contains(id))
        }
        // A profile can share the same home but use the old temporary slot
        // for another card. Also discard offsets outside a resized display.
        for panel in panels.values where panel.hasIconOffset {
            if !screens.contains(where:{$0.visibleFrame.contains(panel.layoutFrame) && $0.visibleFrame.contains(panel.frame)}) ||
                panel.frame.blocked(by:widgetObstacles(excluding:panel.tile)) {
                panel.displayFrame(panel.layoutFrame)
            }
        }
        selectWidgets(selectedWidgets.intersection(ids))
        reflowDesktop()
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
        closeCardPanel()
        capture(); editing=nil; board.active=id; board.undo=nil;firstRun=false

        if !current.initialized {
            guard let screen=preferredDisplay else{message=orbitText("Ekran bulunamadı","No display found");return}
            board.current.initialized=true
            let starters=current.type.starters
            let boxes=Self.sampleLayout(in:screen.visibleFrame,scale:defaultScale,occupied:reservedPlaces,ids:starters.map{$0.0})
            for (i,pair) in starters.enumerated() {
                let id=pair.0
                var row=id.record(style:defaultStyle,scale:boxes.indices.contains(i) ? boxes[i].2 : defaultScale)
                row.origin=boxes.indices.contains(i) ? boxes[i].1.origin : screen.visibleFrame.origin
                let tile=Tile(row)
                if !pair.1.isEmpty {tile.setMode(pair.1)}
                track(tile,restoring:false)
                if boxes.indices.contains(i) { board.current.put(OrbitLocation(tile.record)) }
                else if let point=freeSpot(tile) {tile.origin=point;board.current.put(OrbitLocation(tile.record))}
                else {board.pinned.insert(tile.id);message=orbitText("Ekran dolu. Yerleşmeyen kartlara Hub’dan erişebilirsin.",
                                                                         "Display full. Find the remaining cards in the Hub.")}
            }
        }
        applyProfile();tick();save()
    }
    func removeProfile(_ id:UUID) {
        guard board.profiles.count>1,let other=board.profiles.first(where:{$0.id != id}) else{return}
        if board.active==id {selectProfile(other.id)}
        board.profiles.removeAll{$0.id==id};save()
    }
    func setPositionLocked(_ tile:Tile,_ locked:Bool) {
        guard writable,tile.locked != locked else{return}
        guard !tile.isPreview,current.contains(tile.id) else{tile.locked=locked;return}
        let visible=stack(for:tile.id)?.selected ?? tile.id
        if let panel=panels[visible],locked {
            if placement != nil || panel.hasDrag || panel.partOfDrag {interruptPlacement()}
            // Explicitly locking the card means locking what the user sees.
            // Never replace an off-screen home with its temporary projection.
            if panel.hasIconOffset,!panel.positionLocked,panel.layoutFrame.origin==panel.tile.origin,
               let screen=panel.screen,screen.visibleFrame.contains(panel.frame),
               panel.tile.spot.map({$0.screen==screen.displayKey}) ?? true,
               panel.manualMove(panel.frame.origin,validated:true) {
                syncGroup(panel.tile)
            }
        }
        tile.locked=locked
        selectWidgets(selectedWidgets)
        reflowDesktop()
        save()
    }
    func changeDisplay(_ display:NSScreen) {
        guard writable,placement==nil else{return}
        capture()
        var p=current
        p.display=display.displayKey
        var occupied=reservedPlaces
        let exposed=p.exposed
        let fixed=Set(exposed.filter{ id in item(id).map(positionLocked) == true })
        for id in fixed {
            if let panel=panels[id],panel.canFit {occupied.append(contentsOf:panel.footprints)}
        }
        for loc in p.placements where exposed.contains(loc.id) && !fixed.contains(loc.id) {
            guard let tile=item(loc.id) else{continue}
            let size=tile.windowSize, area=display.visibleFrame
            let point=loc.spot?.location(in:area,size:size) ?? loc.origin
            guard let rect=PlacementDisplay(display).fitting(point,size:size,avoiding:occupied) else{noRoom();return}
            occupied.append(rect)
            p.moveGroup(loc.id,origin:rect.origin,spot:ScreenSpot(screen:display.displayKey,bounds:area,rect:rect))
        }
        if !arranging {board.undo=current}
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
        editStart=nil;resumeReflow();save()
    }
    func undoLayout(){
        guard writable,var undo=board.undo,undo.id==board.active else{return}
        capture()
        // Undo is atomic for a group. Leave its checkpoint intact until a
        // subsequently locked member can safely be restored.
        for loc in current.placements where loc.locked {
            guard let i=undo.placements.firstIndex(where:{$0.id==loc.id}),
                  undo.placements[i].origin==loc.origin,undo.placements[i].spot==loc.spot else {
                message=orbitText("Geri almak için önce ilgili kartın konum kilidini aç.",
                                  "Unlock the affected widget before undoing this layout.")
                return
            }
            undo.placements[i].locked=true
        }
        board.current=undo;board.undo=nil
        let before=panels.mapValues(\.frame)
        applyProfile();save()
        // A card that is back arrives like a new one. One that has gone back to its place settles there.
        for (id,panel) in panels {
            if let old=before[id] {if old.origin != panel.frame.origin {panel.settle()}} else {panel.arrive()}
        }
    }
    func toggleFavorite(_ id:PanelID) {
        guard writable else{return}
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
        guard writable else{return}
        if !board.pinned.insert(tile.id).inserted {board.pinned.remove(tile.id)}
        save()
    }
    func freeSpot(_ tile:Tile,near point:CGPoint?=nil)->CGPoint? {
        guard let screen=preferredDisplay else{return nil}
        let area=screen.visibleFrame,size=tile.windowSize
        let preferred=point ?? CGPoint(x:area.minX+16,y:area.maxY-size.height-16)
        var boxes=reservedPlaces
        let ids=current.exposed
        for loc in current.placements where ids.contains(loc.id) && loc.id != tile.id {
            guard let t=item(loc.id) else{continue}
            if let panel=panels[loc.id],panel.canFit {boxes.append(contentsOf:panel.footprints)}
            else {boxes.append(CGRect(origin:t.origin,size:t.windowSize))}
        }
        return FreePlacement(in:area,size:size,avoiding:boxes,density:screen.backingScaleFactor).nearest(to:preferred)
    }
    func pin(_ tile:Tile,at pos:CGPoint?=nil){
        guard canPlace(tile) else{return}
        guard tile.isPreview || !current.contains(tile.id) else {beginPlacement(tile);return}
        iconProtection.refresh()
        guard let target=freeSpot(tile,near:pos) else {noRoom();return}
        rememberLayout()
        let selected=tile.isPreview ? Tile(tile.record) : tile
        selected.origin=target;selected.spot=nil
        if preferences.hidden {toggleVisibility()}
        install(selected);tick();save()
        editing=nil
        confirmAction(selected.modeTitle+orbitText(" masaüstüne eklendi."," added to desktop."))
    }
    func addStackMenu(_ menu:NSMenu,_ t:Tile) {
        if let group=stack(for:t.id){
            let sub=menu.child(orbitText("Yığın","Stack"))
            for id in group.members {
                if let tile=item(id) {sub.command(tile.shownTitle,checked:id==t.id){[weak self] in self?.reveal(id)}}
            }
            sub.command(orbitText("Sırada öne taşı","Move to front")){[weak self] in self?.reorder(t.id)}
            if !t.locked {sub.command(orbitText("Yığından ayır","Remove from stack")){[weak self] in self?.split(t.id)}}
        } else if !t.locked {
            let fits=visibleItems.filter{$0.id != t.id && $0.scaled==t.scaled}
            if !fits.isEmpty {
                let sub=menu.child(orbitText("Yığın oluştur","Create stack"))
                for other in fits {sub.command(other.shownTitle){[weak self] in self?.join(t.id,other.id)}}
            }
        }
        menu.command(arranging ? orbitText("Düzenlemeyi bitir","Finish editing"):orbitText("Masaüstünü düzenle","Edit desktop")){[weak self] in self?.toggleEditing()}
    }
    func join(_ id:UUID,_ target:UUID){
        guard writable,let a=item(id),let b=item(target),a !== b,!positionLocked(a) else{return}
        rememberLayout()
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
        guard writable,let tile=item(id),!tile.locked else{return}
        guard let screen=panels[stack(for:id)?.selected ?? id]?.screen ?? preferredDisplay else{return}
        let boxes=reservedPlaces+panels.values.filter(\.canFit).flatMap(\.footprints)
        guard let point=FreePlacement(in:screen.visibleFrame,size:tile.windowSize,avoiding:boxes,
                                      density:screen.backingScaleFactor).nearest(to:tile.origin) else{noRoom();return}
        rememberLayout();board.current.unstack(id)
        tile.origin=point
        tile.spot=ScreenSpot(screen:screen.displayKey,bounds:screen.visibleFrame,rect:CGRect(origin:point,size:tile.windowSize))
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
    @Published var inspected=false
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
    @Environment(\.accessibilityReduceMotion) private var reduced
    /// Selected, open in the settings or free to be arranged.
    @ViewBuilder private var state:some View {
        let shape=RoundedRectangle(cornerRadius:tile.cardRadius*tile.scale,style:.continuous)
        if chrome.highlighted {
            shape.fill(Color.accentColor.opacity(0.14))
                .overlay(shape.strokeBorder(Color.accentColor,lineWidth:3))
                .allowsHitTesting(false).transition(.opacity)
        } else if chrome.inspected {
            shape.strokeBorder(Color.rgb(0x91f5d2),lineWidth:1.5).allowsHitTesting(false).transition(.opacity)
        } else if chrome.arranging {
            shape.strokeBorder(.white.opacity(0.7),lineWidth:1.5).allowsHitTesting(false).transition(.opacity)
        }
    }
    var body:some View {
        ScaledFace(tile:tile,shadow:false)
        .background {
            // A Clear card still has a grab surface, excluding its rounded corners.
            if tile.inkDesign == nil && tile.finish == .clear {
                RoundedRectangle(cornerRadius:tile.cardRadius*tile.scale,style:.continuous)
                    .fill(.black.opacity(0.012))
            }
        }
        .overlay {
            ZStack {state}
                // Somebody who drags a band over many cards sees each one answer. What a key does is there at once.
                .animation(NSApp?.currentEvent?.type == .keyDown ? nil:CardLook.motion(.press,reduced:reduced),value:chrome.highlighted)
        }
        .overlay(alignment:.top) {
            if (hover || chrome.arranging || NSWorkspace.shared.isVoiceOverEnabled) && (!(chrome.arranging || tile.covered) || chrome.stacked) {
                HStack(spacing:2) {
                    if chrome.stacked {
                        Button {desk.rotate(tile.id,by:-1)} label:{Image(systemName:"chevron.left").frame(width:28,height:28).contentShape(Rectangle())}.accessibilityLabel(orbitText("Önceki","Previous"))
                        Button {desk.rotate(tile.id,by:1)} label:{Image(systemName:"chevron.right").frame(width:28,height:28).contentShape(Rectangle())}.accessibilityLabel(orbitText("Sonraki","Next"))
                    }
                    if !chrome.arranging && !tile.covered {
                        Button {desk.show(tile)} label:{
                            Image(systemName:"slider.horizontal.3").frame(width:34,height:28).contentShape(Rectangle())
                        }.help(orbitText("Kart ayarları","Card settings"))
                            .accessibilityLabel(tile.modeTitle+", "+orbitText("Kart ayarları","Card settings"))
                    }
                }.font(.system(size:12,weight:.semibold)).buttonStyle(.plain).foregroundStyle(.white)
                    .background(Color.rgb(0x1D2128),in:Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.18)).allowsHitTesting(false))
                    .padding(.top,1)
                    .transition(reduced ? .identity:.opacity)
            }
        }.onHover {inside in
            guard hover != inside else{return}
            withAnimation(reduced ? nil:.easeOut(duration:0.16)) {hover=inside}
        }
        .accessibilityAction(named:Text(tile.covered ? orbitText("Kişisel kartları geri getir","Show private cards"):orbitText("Kart ayarları","Card settings"))) {
            if tile.covered {desk.setCovering(false)} else {desk.show(tile)}
        }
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
