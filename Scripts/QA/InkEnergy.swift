import SwiftUI
import AppKit
import Darwin

@main @MainActor enum InkEnergy {
    static func cpu()->Double {
        var usage=rusage()
        precondition(getrusage(RUSAGE_SELF,&usage)==0)
        func sec(_ t:timeval)->Double {Double(t.tv_sec)+Double(t.tv_usec)/1e6}
        return sec(usage.ru_utime)+sec(usage.ru_stime)
    }
    // Run AppKit's event queue, including the WindowServer occlusion events.
    static func pump(_ seconds:Double) {
        let end=Date.now+seconds
        while Date.now<end {
            if let e=NSApp.nextEvent(matching:.any,until:end,inMode:.default,dequeue:true) {
                NSApp.sendEvent(e)
            }
            NSApp.updateWindows()
        }
    }
    static var frames=[(left:Double,phase:Double)]()
    static func measure(_ name:String) {
        pump(0.35)
        frames.removeAll(keepingCapacity:true)
        let start=ProcessInfo.processInfo.systemUptime,cost=cpu()
        pump(2)
        let elapsed=ProcessInfo.processInfo.systemUptime-start
        let fps=Double(frames.count)/elapsed
        let change=(frames.first?.left ?? 0)-(frames.last?.left ?? 0)
        print(name,String(format:"%.2fs  %.2f%% CPU  %d timer samples  %.1f fps  %.3fs elapsed",elapsed,(cpu()-cost)*100/elapsed,frames.count,fps,change))
        if ["running","shown","dial"].contains(name) {
            precondition(fps>=0.75*Double(NSScreen.main?.maximumFramesPerSecond ?? 60) && change>1.65 && change<=elapsed+0.15)
            precondition(zip(frames,frames.dropFirst()).allSatisfy{$0.left >= $1.left})
        }
        if ["ready","paused","hidden"].contains(name) {precondition(frames.isEmpty)}
        if name=="reduced" {precondition((1...3).contains(frames.count) && frames.allSatisfy{$0.phase==0})}
    }
    static func main() throws {
        setbuf(stdout,nil)
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],env["TMPDIR"]==root,env["CFFIXED_USER_HOME"]==env["HOME"] else{exit(2)}
        _=NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("Energy.json")))
        let tile=Tile(InkDesign.study.draft(desk).record)
        desk.track(tile,restoring:false)
        let window=NSPanel(contentRect:CGRect(origin:.zero,size:InkDesign.size),
                           styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.hidesOnDeactivate=false
        window.ignoresMouseEvents=true
        window.isOpaque=false
        window.backgroundColor = .clear
        window.alphaValue=1
        window.level = .floating
        window.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
        if let screen=NSScreen.main {
            window.setFrameOrigin(CGPoint(x:screen.visibleFrame.minX+8,y:screen.visibleFrame.minY+8))
        }
        var visible=false
        let probe=Binding(get:{visible},set:{visible=$0})
        InkSurface.painted={frames.append(($0,$1))}
        let host=NSHostingView(rootView:Card(tile:tile).background(MeterVisibility(visible:probe)))
        window.contentView=host
        window.orderFrontRegardless()
        defer {tile.reset();window.orderOut(nil);window.contentView=nil;window.close()}
        measure("ready")
        print("window",window.frame,"visible",window.isVisible,"occlusion",window.occlusionState.contains(.visible),"probe",visible)
        guard visible && !tile.timer.running else{print("Visible window required");exit(1)}
        tile.handleInkTimer(.toggle)
        desk.tick()
        let id=tile.timer.runID
        measure("running")
        let left=tile.timer.remaining(at:.now)
        precondition(visible && left<1499)
        window.orderOut(nil)
        measure("hidden")
        guard !visible && tile.timer.remaining(at:.now)<left-1 && tile.timer.runID==id else{print("Hidden state failed",visible);exit(1)}
        window.orderFrontRegardless()
        measure("shown")
        precondition(visible && tile.timer.runID==id)
        tile.handleInkTimer(.toggle)
        desk.tick()
        let paused=tile.timer.remaining(at:.now)
        measure("paused")
        precondition(paused==tile.timer.remaining(at:.now) && tile.timer.paused)
        precondition(!tile.inkTimerState(at:.now).moves && !InkDesign.music.sample.animate(visible:true,reduced:true))
        tile.reset()
        tile.handleInkTimer(.toggle)
        desk.tick()
        window.contentView=NSHostingView(rootView:InkTimer(tile:tile,visible:true,reduced:true))
        measure("reduced")
        tile.reset()
        tile.setStudyMode(false)
        tile.handleInkTimer(.toggle)
        desk.tick()
        window.contentView=NSHostingView(rootView:Card(tile:tile))
        measure("dial")
        tile.reset()
        desk.tick()
        for design in [InkDesign.timer,.music,.shuttle,.rain,.battery,.limits,.network] {
            let view=InkMotion(state:design.sample,visible:true,preview:true)
            window.contentView=NSHostingView(rootView:view)
            measure("catalog-"+design.rawValue)
        }
        window.orderOut(nil)
        print("PASS · visible → hidden → visible, same clock, paused time unchanged, reduced-motion gate")
    }
}
