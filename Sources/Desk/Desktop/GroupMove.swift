import AppKit

extension Desktop {
    /// Temporary, scoped to a single profile and screen. A stack is one window.
    func selectWidgets(_ ids:Set<UUID>) {
        let valid=ids.filter { id in
            guard let p=panels[id] else{return false}
            return p.canFit && !positionLocked(p.tile)
        }
        let changed=selectedWidgets.symmetricDifference(valid)
        guard !changed.isEmpty else{return}
        selectedWidgets=valid
        for id in changed {panels[id]?.chrome.highlighted=valid.contains(id)}
    }

    func toggleSelection(_ panel:DeskPanel) {
        let same=selectedWidgets.filter{panels[$0]?.screen?.displayKey == panel.screen?.displayKey}
        selectWidgets(same.symmetricDifference([panel.tile.id]))
    }
}

/// Frames are visual feedback until mouse-up. Undo, stacks and persistence
/// see one transaction, including when the selected group changes displays.
@preconcurrency @MainActor final class GroupMove {
    struct Member {
        let panel:DeskPanel
        let frame:CGRect
        let level:NSWindow.Level
    }
    let members:[Member]
    private let group:CGRect
    private let offset:CGPoint
    private let source:DeskPanel
    private var map:PlacementMap!
    private var destination:CGPoint?
    private var latest:CGPoint?
    private var neighbors=[CGRect]()
    private let overlay=AlignmentOverlay()

    init(source:DeskPanel,grab:CGPoint) {
        self.source=source
        var panels=[source]
        if let desk=source.desk,desk.selectedWidgets.contains(source.tile.id) {
            for id in desk.selectedWidgets where id != source.tile.id {
                if let p=desk.panels[id],p.canFit,!p.positionLocked,p.screen?.displayKey == source.screen?.displayKey {
                    panels.append(p)
                }
            }
        }
        members=panels.map {Member(panel:$0,frame:$0.frame,level:$0.level)}
        let box=members.reduce(CGRect.null){$0.union($1.frame)}
        group=box
        offset=CGPoint(x:source.frame.minX-box.minX+grab.x,y:source.frame.minY-box.minY+grab.y)
        refresh()
        // The card under the hand is the first one. The others follow as a wave.
        for (index,p) in panels.enumerated() {
            p.partOfDrag=true;p.dragLevel(.popUpMenu)
            p.rise(after:CardLook.wave(index,of:panels.count))
        }
    }
    func refresh(reproject:Bool=false) {
        var boxes=[CGRect]()
        neighbors=[]
        if let desk=source.desk {
            let moving=Set(members.map{$0.panel.tile.id})
            boxes=desk.reservedPlaces
            for (id,p) in desk.panels where !moving.contains(id) && p.canFit {
                boxes.append(contentsOf:p.footprints)
                neighbors.append(p.frame)
            }
        }
        let local=members.count==1 ? [] : members.map{$0.frame.offsetBy(dx:-group.minX,dy:-group.minY)}
        map=PlacementMap(size:group.size,obstacles:boxes,displays:NSScreen.screens.map(PlacementDisplay.init),members:local)
        if reproject,let latest {update(latest)}
    }
    func update(_ cursor:CGPoint) {
        latest=cursor
        let free=NSEvent.modifierFlags.contains(.command) || source.desk?.alignsCards != true
        let (next,guides,area)=map.destination(cursor:cursor,grab:offset,beside:neighbors,free:free)
        overlay.show(next==nil ? []:guides,in:area)
        if next==destination {return}
        destination=next
        let origin=next ?? group.origin
        for member in members {
            let point=member.frame.offsetBy(dx:origin.x-group.minX,dy:origin.y-group.minY).origin
            if member.panel.frame.origin != point {member.panel.setFrameOrigin(point)}
        }
    }
    func finish(commit:Bool) {
        overlay.close()
        let desk=source.desk
        for (index,member) in members.enumerated() {
            member.panel.partOfDrag=false;member.panel.dragLevel(member.level)
            member.panel.putDown(settling:commit,after:CardLook.wave(index,of:members.count))
        }
        let owned=desk?.panels[source.tile.id]===source
        let valid=members.allSatisfy {
            (!owned || desk?.panels[$0.panel.tile.id] === $0.panel) &&
            $0.panel.frame.size == $0.panel.tile.windowSize && !$0.panel.positionLocked
        }
        guard commit,let destination,valid else {
            for m in members where m.panel.frame.origin != m.frame.origin {m.panel.setFrameOrigin(m.frame.origin)}
            if commit && self.destination==nil {desk?.noRoom()}
            return
        }
        guard destination != group.origin else{return}
        if owned {desk?.rememberLayout()}
        for member in members {
            let panel=member.panel
            panel.manualMove(panel.frame.origin,validated:true)
            if owned {desk?.syncGroup(panel.tile)}
        }
        if owned {desk?.didPlaceWidgets();desk?.save()}
    }
}
