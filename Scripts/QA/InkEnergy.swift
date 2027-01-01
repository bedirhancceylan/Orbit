import SwiftUI
import AppKit
import Darwin

private struct EnergyCard:View {
    let tile:Tile
    @Binding var visible:Bool
    let report:(Bool)->Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        Card(tile:tile)
            .background(MeterVisibility(visible:$visible))
            .onChange(of:reduced,initial:true){_,value in report(value)}
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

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
        // Core Animation moves the flower and the hand. Orbit itself paints neither of them.
        if ["ready","running","shown","dial","paused","hidden"].contains(name) {precondition(frames.isEmpty)}
        if name=="reduced" {precondition((1...3).contains(frames.count) && frames.allSatisfy{$0.phase==0})}
    }
    // Inject fixtures before constructing Card. Keep the tiles out of the
    // layout and require an explicit source for every additional card.
    private static func fixture(_ entry:CatalogEntry,desk:Desktop)->Tile {
        let draft=entry.draft(in:desk)
        precondition(entry.matches(draft) && draft.isPreview && draft.desktop == nil)
        // The rings take their sample through InkFace and still animate with
        // visibility. The desktop variant would attach to shared account sessions.
        if entry == .ink(.limits) {return draft}
        let tile=Tile(draft.record)
        switch entry {
        case .ink(.gap):
            let now=desk.focus.now()
            tile.options["gapManualOnly"]="1"
            var agenda=CampusAgenda()
            agenda.setBusy(from:now+3600,to:now+5400,zone:.gmt,editing:nil)
            tile.campusAgenda=agenda
            tile.timer.tone = .silent
            tile.timer.start(minutes:25,at:now)
            tile.desktop=desk
        case .ink(.battery),.ink(.cpu),.ink(.network):
            let sample=SystemPreview.sample
            tile.meterSession=MeterSession(sample:{_,_ in sample})
        case .ink(.music),.panel(.music),.tool(.music):
            let sample=MusicPresentation.sample
            tile.musicSession=PersonalMusicSession(tile:tile) {source,command,ask in
                precondition(command == .info && !ask)
                return .success(.init(source:source,title:sample.title,artist:sample.artist,
                                      playing:true,elapsed:sample.elapsed,duration:sample.duration))
            }
            tile.options["pMusicSource"]=sample.identity.source.rawValue
        case .ink(.rain),.panel(.weather):
            tile.forecasts.provider=ForecastSampleProvider()
            tile.connectForecast(name:ForecastExamples.weather.place,latitude:47.57,longitude:10.29)
        default:preconditionFailure("Missing energy fixture")
        }
        precondition(entry.matches(tile) && !tile.isPreview)
        return tile
    }

    // Each window stays mounted while hidden. Check both the actual occlusion
    // and the signal the cards use to suspend their subscriptions.
    private static func measureCards(_ window:NSPanel,desk:Desktop) {
        let cards:[(String,CatalogEntry)]=[
            ("nova",.ink(.gap)),("battery",.ink(.battery)),("cpu",.ink(.cpu)),
            ("network",.ink(.network)),("ai-rings-example",.ink(.limits)),
            ("music",.ink(.music)),("record",.panel(.music)),("cassette",.tool(.music)),
            ("rain",.ink(.rain)),("weather",.panel(.weather))
        ]
        let origin=window.frame.origin
        window.contentView=nil
        for (name,entry) in cards {
            for reduced in [false,true] {
                let tile=fixture(entry,desk:desk)
                var visible=false,changes=0
                var observed:Bool?
                let probe=Binding(get:{visible},set:{visible=$0;changes+=1})
                // Only override the hosting tree. Confirm the public value seen
                // by the card without changing macOS accessibility preferences.
                let view=EnergyCard(tile:tile,visible:probe,report:{observed=$0})
                    .environment(\._accessibilityReduceMotion,reduced)
                window.setContentSize(tile.size)
                window.setFrameOrigin(origin)
                window.contentView=NSHostingView(rootView:view)
                defer {window.orderOut(nil);window.contentView=nil}
                for shown in [true,false] {
                    let label="card-\(name)-\(reduced ? "reduced":"normal")-\(shown ? "visible":"hidden")"
                    if shown {window.orderFrontRegardless()} else {window.orderOut(nil)}
                    pump(shown ? 0.9:0.35)
                    let baseline=changes
                    @MainActor func check() {
                        precondition(window.isVisible==shown && window.occlusionState.contains(.visible)==shown &&
                                     visible==shown && changes==baseline && observed==reduced,label)
                        switch entry {
                        case .ink(.battery),.ink(.cpu),.ink(.network):
                            precondition(tile.meterSession.running==shown && (tile.meterSession.snapshot != nil)==shown,label)
                        case .ink(.music),.panel(.music),.tool(.music):
                            precondition(tile.musicSession.link == (shown ? .playing:.reconnecting),label)
                        case .ink(.rain),.panel(.weather):
                            precondition(tile.forecasts.value != nil && tile.forecasts.listeners == (shown ? 1:0),label)
                        case .ink(.gap):
                            precondition(tile.timer.running && tile.desktop === desk && !desk.isDesktopIdle &&
                                         !desk.preferences.hidden && tile.campusAgenda.calendarID == nil,label)
                        default:break
                        }
                    }
                    check()
                    // Separate transition cost from sustained work. An occluded window may
                    // still drain queued frames for a short time after orderOut.
                    let count = ProcessInfo.processInfo.environment["ORBIT_QA_CARD_ENERGY"] == "repeat" ? 3 : 1
                    for index in 1...count {
                        let start=ProcessInfo.processInfo.systemUptime,cost=cpu()
                        pump(2)
                        let elapsed=ProcessInfo.processInfo.systemUptime-start,used=cpu()-cost
                        check()
                        print(label,String(format:"%.2fs  %.2f%% CPU",elapsed,100*used/elapsed),"sample",index)
                    }
                }
            }
        }
        print("PASS · \(cards.count) Card fixtures, normal and reduced motion, visible and hidden")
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
        if ["1", "repeat"].contains(env["ORBIT_QA_CARD_ENERGY"] ?? "") {measureCards(window,desk:desk)}
    }
}
