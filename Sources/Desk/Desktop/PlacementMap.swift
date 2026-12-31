import AppKit

extension Tile {
    var windowSize:CGSize {CGSize(width:scaled.width.rounded(),height:scaled.height.rounded())}
}

/// A stationary set of obstacles is shared by the whole gesture. Switching
/// screens rebuilds only the projection for the newly active display.
struct PlacementMap {
    let size:CGSize
    let obstacles:[CGRect]
    let members:[CGRect]
    private let displays:[PlacementDisplay]
    private var active = -1
    private var solver:FreePlacement?
    var usable:CGRect? {displays.indices.contains(active) ? displays[active].usable:nil}

    init(size:CGSize,obstacles:[CGRect],displays:[PlacementDisplay],members:[CGRect]=[]) {
        self.members=members
        self.size=size
        self.obstacles=obstacles
        self.displays=displays
    }

    mutating func destination(cursor:CGPoint,grab:CGPoint)->CGPoint? {
        if active < 0 || !displays[active].frame.contains(cursor) {
            guard let index=displays.firstIndex(where:{$0.frame.contains(cursor)}) else{return nil}
            active=index
            let display=displays[index]
            solver=FreePlacement(in:display.usable,size:size,avoiding:obstacles,density:display.density,members:members)
        }
        return solver?.nearest(to:CGPoint(x:cursor.x-grab.x,y:cursor.y-grab.y))
    }
}

extension CGRect {
    func overlapsIcon(_ reserved:[CGRect])->Bool {
        // Finder cells are padded by 10 for FreePlacement's additional 6 pt.
        reserved.contains{!$0.insetBy(dx:IconProtection.iconPadding,dy:IconProtection.iconPadding).intersection(self).isEmpty}
    }

    func blocked(by boxes:[CGRect])->Bool {
        boxes.contains{!$0.insetBy(dx:-6,dy:-6).intersection(self).isEmpty}
    }
}

extension Desktop {
    /// Both a visible window and its return position must stay available.
    /// The latter prevents a move into another card's slot while it is displaced.
    func widgetObstacles(excluding tile:Tile)->[CGRect] {
        let group=stack(for:tile.id)?.selected
        var boxes=[CGRect]()
        for (id,panel) in panels where id != tile.id && id != group && panel.canFit {
            boxes.append(contentsOf:panel.footprints)
        }
        return boxes
    }

    /// What a new place must leave free: files, and the widgets of macOS that
    /// would cover the card. Cards that already stand somewhere stay there.
    var reservedPlaces:[CGRect] {iconProtection.rects + SystemPlaces.current()}

    func occupied(excluding tile:Tile)->[CGRect] {
        reservedPlaces + widgetObstacles(excluding:tile)
    }

    func positionLocked(_ tile:Tile)->Bool {
        tile.locked || stack(for:tile.id)?.members.contains(where:{item($0)?.locked == true}) == true
    }

    /// A new card may be locked before its first drop. Once installed,
    /// check every stack member at both gesture start and commit.
    func canPlace(_ tile:Tile)->Bool {
        writable && !quitting && (tile.isPreview || !current.contains(tile.id) || !positionLocked(tile))
    }

    func noRoom() {
        message=orbitText("Bu ekranda yeterli boş alan yok. Kartı küçült veya yer aç.",
                          "No free space on this display. Try a smaller widget or make room.")
    }

    func setAutoMoveWidgets(_ enabled:Bool) {
        guard writable,enabled != (preferences.autoMoveWidgets == true) else{return}
        preferences.autoMoveWidgets=enabled
        reflowDesktop()
        if enabled && iconProtection.stableRects == nil {iconProtection.refresh(force:true)}
        save()
    }

    /// Explicit user choice, unlike automatic projection. Recheck live
    /// obstacles, leave locked stacks intact, and make this move undoable.
    func resolveIconConflict(_ panel:DeskPanel) {
        let t=panel.tile
        guard writable,panels[t.id]===panel,!positionLocked(t),!panel.hasDrag,
              placement==nil,let screen=panel.screen,let icons=iconProtection.stableRects,
              panel.frame.overlapsIcon(icons) else{return}
        guard let rect=PlacementDisplay(screen).fitting(panel.frame.origin,size:t.windowSize,
                                                        avoiding:occupied(excluding:t)) else{noRoom();return}
        guard rect != panel.frame else{return}
        rememberLayout()
        panel.manualMove(rect.origin,validated:true)
        syncGroup(t)
        didPlaceWidgets()
        save()
    }

    func updateIconConflicts() {
        guard let icons=iconProtection.stableRects else{return}
        let ids=Set(panels.compactMap{ id,p in p.canFit && p.frame.overlapsIcon(icons) ? id:nil })
        if iconConflicts != ids {iconConflicts=ids}
    }

    func stableIconsChanged() {
        if preferences.autoMoveWidgets == true {reflowDesktop()}
        else {updateIconConflicts()}
    }

    /// Keep projection independent of NSPanel. Resolve blockers and display
    /// geometry lazily so stationary cards never need a nearest-free search.
    func iconProjection(for tile:Tile,frame:CGRect,home:CGRect,
                        display:@autoclosure ()->PlacementDisplay?,
                        obstacles:@autoclosure ()->[CGRect])->CGRect? {
        let automatic=preferences.autoMoveWidgets == true && preferences.avoidDesktopIcons != false
        guard automatic || frame != home,!positionLocked(tile) else{return nil}
        let stable=iconProtection.stableRects
        guard !automatic || (stable != nil && !isDesktopIdle && !preferences.hidden) else{return nil}
        let icons=automatic ? stable ?? [] : []
        if frame != home && !home.blocked(by:icons) && !home.blocked(by:obstacles()) {return home}
        // Clearance applies only to destinations. A nearby icon is not a hit.
        guard automatic,frame.overlapsIcon(icons),let display=display() else{return nil}
        // macOS keeps its own widgets above the cards.
        return display.fitting(frame.origin,size:home.size,avoiding:icons+obstacles()+SystemPlaces.current())
    }

    /// Only move the effective window. Never publish a Tile change, enqueue
    /// a save, sync a stack or replace the user's undo checkpoint here.
    func reflowDesktop() {
        guard !quitting,writable else{return}
        guard placement==nil,!arranging,!panels.values.contains(where:{$0.hasDrag || $0.partOfDrag}) else {
            pendingReflow=true
            return
        }
        pendingReflow=false
        for loc in current.placements {
            guard let panel=panels[loc.id],panel.canFit,
                  preferences.autoMoveWidgets == true || panel.hasIconOffset else{continue}
            if let rect=iconProjection(for:panel.tile,frame:panel.frame,home:panel.layoutFrame,
                                       display:panel.screen.map(PlacementDisplay.init),
                                       obstacles:widgetObstacles(excluding:panel.tile)) {
                panel.displayFrame(rect)
            }
        }
        updateIconConflicts()
    }

    func resumeReflow() {
        if pendingReflow {reflowDesktop()}
    }

    func didPlaceWidgets() {
        if panels.values.contains(where:{!$0.canFit}) {reconcile()}
        else {updateIconConflicts()}
    }
}

extension DeskPanel {
    var footprints:[CGRect] {frame == layoutFrame ? [frame] : [frame,layoutFrame]}
}
