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

extension Desktop {
    /// Even a temporarily hidden desktop will be shown again when a widget is
    /// added. Only the selected member of a stack owns a footprint.
    func occupied(excluding tile:Tile)->[CGRect] {
        let group=stack(for:tile.id)?.selected
        var boxes=iconProtection.rects
        boxes.reserveCapacity(boxes.count+panels.count)
        for (id,panel) in panels where id != tile.id && id != group && panel.canFit {
            boxes.append(CGRect(origin:panel.tile.origin,size:panel.tile.windowSize))
        }
        return boxes
    }


    func noRoom() {
        message=orbitText("Bu ekranda yeterli boş alan yok. Kartı küçült veya yer aç.",
                          "No free space on this display. Try a smaller widget or make room.")
    }

    /// Re-use all legal positions first. An icon added over one widget must
    /// never kick off a chain of movements across otherwise untouched cards.
    func reflowDesktop() {
        guard !quitting else{return}
        guard placement==nil,!panels.values.contains(where:{$0.hasDrag}) else {
            pendingReflow=true
            return
        }
        pendingReflow=false
        var taken=iconProtection.rects
        var displaced=[DeskPanel]()
        let ordered=current.placements.compactMap{panels[$0.id]}
        for panel in ordered {
            let proposed=CGRect(origin:panel.tile.origin,size:panel.tile.windowSize)
            if panel.canFit && !taken.contains(where:{!$0.insetBy(dx:-6,dy:-6).intersection(proposed).isEmpty}) {
                taken.append(proposed)
            } else {displaced.append(panel)}
        }
        for panel in displaced {
            panel.arrange(restore:!panel.canFit,avoiding:taken)
            if panel.canFit {
                taken.append(CGRect(origin:panel.tile.origin,size:panel.tile.windowSize))
                syncGroup(panel.tile)
            }
        }
        if !displaced.isEmpty {scheduleSave()}
    }

    func resumeReflow() {
        if pendingReflow || panels.values.contains(where:{!$0.canFit}) {reflowDesktop()}
    }
}
