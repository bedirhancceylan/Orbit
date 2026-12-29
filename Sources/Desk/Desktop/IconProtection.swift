import AppKit
import Combine

/// Only transient screen geometry. Never persist Finder's reply or retain
/// descriptors, and never do an Apple Event round trip from a mouse event.
@preconcurrency @MainActor final class IconProtection:ObservableObject {
    enum State:Equatable {case idle, disabled, requesting, ready, failed(FinderIcons.Issue)}
    @Published private(set) var state:State = .idle
    @Published private(set) var incomplete=false
    @Published var rects=[CGRect]()
    private(set) var finderRects=[CGRect]()
    private(set) var columns=[CGRect]()
    // nil means no trustworthy observation. An empty array is an explicitly
    // confirmed empty desktop. Fallback columns are never part of this set.
    private(set) var stableRects:[CGRect]? {
        didSet {if stableRects == nil && oldValue != nil {clearConflicts()}}
    }
    private var candidate:(boxes:[CGRect],received:TimeInterval,count:Int)?
    private static let confirmationDelay:TimeInterval=0.32
    private var generation:UInt=0
    private var lastDelivery = -Double.infinity
    private var followup:DispatchWorkItem?
    private var observing=false
    @Published private(set) var usingMargins=false
    private var fallback=[CGRect]()
    private var readAgain=false
    // FreePlacement adds six points to every object. Give each Finder cell
    // another ten so even a two-line label has a 16 pt perimeter.
    static let iconPadding:CGFloat=10
    static func edgeColumns(_ displays:[CGRect])->[CGRect] {
        displays.flatMap { frame -> [CGRect] in
            let width=min(136,floor(frame.width/6))
            return [CGRect(x:frame.minX,y:frame.minY,width:width,height:frame.height),
                    CGRect(x:frame.maxX-width,y:frame.minY,width:width,height:frame.height)]
        }
    }
    // Column guards are an optional fallback only while Finder is unavailable.
    // Do not displace saved cards during the initial asynchronous request.
    func configureColumns(_ enabled:Bool,displays:[CGRect]) {
        usingMargins=enabled
        fallback=enabled ? Self.edgeColumns(displays):[]
        apply(finderRects)
    }
    func setColumns(_ on:Bool) {
        guard let desktop else{return}
        desktop.preferences.reserveColumns=on
        configureColumns(on,displays:NSScreen.screens.map(\.visibleFrame))
        desktop.save()
    }
    func apply(_ boxes:[CGRect]) {
        finderRects=boxes
        let unavailable:Bool
        switch state {
        case .disabled,.failed:unavailable=true
        case .idle:unavailable=desktop==nil
        default:unavailable=incomplete
        }
        columns=unavailable ? fallback:[]
        let reserved=columns+boxes.map{$0.insetBy(dx:-Self.iconPadding,dy:-Self.iconPadding)}
        if rects != reserved {rects=reserved;desktop?.obstaclesChanged()}
    }
    func resetStability() {
        generation &+= 1
        followup?.cancel();followup=nil
        readAgain=false
        candidate=nil
        stableRects=nil
        lastDelivery = -Double.infinity
    }

    // A serial queue alone cannot prevent a reply that began before a drop,
    // permission change, hide or display change from arriving afterwards.
    struct Observation {
        fileprivate let generation:UInt
        fileprivate let began:TimeInterval
        fileprivate let stationary:Bool
    }
    private var canSettle:Bool {
        guard let desk=desktop else{return true}
        return desk.writable && !desk.quitting && !desk.preferences.hidden && !desk.isDesktopIdle && !desk.arranging &&
            desk.placement==nil && !desk.panels.values.contains(where:{$0.hasDrag || $0.partOfDrag})
    }
    func observation(at time:TimeInterval,stationary:Bool=true)->Observation {
        Observation(generation:generation,began:time,stationary:stationary && canSettle)
    }
    func accept(_ icons:FinderIcons.Snapshot,at time:TimeInterval=ProcessInfo.processInfo.systemUptime) {
        receive(.success(icons),from:observation(at:time),at:time)
    }
    func receive(_ result:Result<FinderIcons.Snapshot,FinderIcons.Issue>,from read:Observation,
                 at time:TimeInterval,stationary:Bool=true) {
        guard read.generation==generation,read.began>=lastDelivery,time>=read.began,
              state != .disabled,desktop?.preferences.avoidDesktopIcons != false else{return}
        lastDelivery=time
        switch result {
        case .failure(let issue):
            resetStability()
            if state != .failed(issue) {state = .failed(issue)}
            if issue == .unavailable {
                // A timeout does not erase useful geometry for a manual drag.
                apply(finderRects)
            } else {
                timer?.invalidate();timer=nil
                apply([])
                clearConflicts()
            }
        case .success(let icons):
            let changed=state != .ready || incomplete != icons.incomplete || finderRects != icons.boxes
            if state != .ready {state = .ready}
            if incomplete != icons.incomplete {incomplete=icons.incomplete}
            if changed {apply(icons.boxes)}
            // Only live previews see partial, approximate or in-gesture data.
            // A full desktop position + two metrics allow 3 × 0.65 s of IPC.
            guard !icons.incomplete,!icons.estimated,read.stationary,stationary,canSettle,
                  time-read.began <= 2 else {
                candidate=nil;stableRects=nil
                return
            }
            guard stableRects != rects else{return}
            stableRects=nil
            guard let previous=candidate,previous.boxes==rects else {
                candidate=(rects,time,1)
                return
            }
            // Measure the quiet gap from completion to the *start* of the next
            // request. A slow reply must not count as a second observation.
            guard read.began-previous.received >= Self.confirmationDelay else{return}
            if rects.isEmpty && previous.count<2 {
                candidate=(rects,time,previous.count+1)
                return
            }
            candidate=nil
            stableRects=rects
            desktop?.stableIconsChanged()
        }
    }
    private func clearConflicts() {
        if let desktop,!desktop.iconConflicts.isEmpty {desktop.iconConflicts.removeAll()}
    }
    private let worker=DispatchQueue(label:"local.kiyi.desktop.icons",qos:.utility)
    private var readInProgress=false
    private var lastRead = -Double.infinity
    private var timer:Timer?
    private weak var desktop:Desktop?

    func start(_ desk:Desktop,observeFinder:Bool=true) {
        guard desk.writable else{return}
        resetStability()
        desktop=desk
        observing=observeFinder && Bundle.main.bundleIdentifier=="local.kiyi.desktop"
        state = desk.preferences.avoidDesktopIcons == false ? .disabled : .idle
        configureColumns(desk.preferences.reserveColumns != false,displays:NSScreen.screens.map(\.visibleFrame))
        if state != .disabled && !desk.preferences.hidden {refresh(force:true)}
    }
    func stop() {
        timer?.invalidate();timer=nil
        resetStability()
        observing=false
        desktop=nil
    }
    func enable() {
        guard let desktop else{return}
        resetStability()
        desktop.preferences.avoidDesktopIcons=true
        desktop.save()
        state = .requesting
        refresh(force:true,prompt:true)
    }
    func disable() {
        guard let desktop else{return}
        resetStability()
        desktop.preferences.avoidDesktopIcons=false
        timer?.invalidate();timer=nil;state = .disabled
        apply([])
        clearConflicts()
        desktop.reflowDesktop()
        desktop.save()
    }
    func displayChanged() {
        resetStability()
        if let desk=desktop {
            // Old icon coordinates belong to the previous screen topology.
            // Don't overwrite a saved position before the displays settle.
            fallback=desk.preferences.reserveColumns != false ? Self.edgeColumns(NSScreen.screens.map(\.visibleFrame)) : []
            columns=columns.isEmpty ? []:fallback
            finderRects=[]
            rects=columns
        }
        if desktop?.preferences.hidden != true {refresh(force:true)}
    }
    func finderDrop() {
        resetStability()
        guard state == .ready || state == .failed(.unavailable) || state == .idle else{return}
        // Finder may not publish the new positions until after mouse-up.
        scheduleCheck(remaining:2)
    }
    private func scheduleCheck(remaining:Int) {
        guard observing,let desktop,!desktop.panels.isEmpty,canSettle else{return}
        followup?.cancel()
        let pass=DispatchWorkItem{[weak self,generation] in
            guard let self,self.generation==generation else{return}
            self.followup=nil
            guard self.desktop?.panels.isEmpty==false,self.canSettle,NSEvent.pressedMouseButtons==0 else{return}
            self.refresh(force:true,remaining:remaining)
        }
        followup=pass
        DispatchQueue.main.asyncAfter(deadline:.now()+Self.confirmationDelay,execute:pass)
    }
    func refresh(force:Bool=false,prompt:Bool=false,remaining:Int=2) {
        guard observing,let desktop,!desktop.quitting,desktop.writable,!desktop.isDesktopIdle,
              desktop.preferences.avoidDesktopIcons != false,
              let top=NSScreen.screens.first?.frame.maxY else{return}
        let now=ProcessInfo.processInfo.systemUptime
        if readInProgress {if force {readAgain=true};return}
        // Recheck authorization silently after the user grants access in Settings.
        let delay:Double = state == .ready ? 0.55 : 2
        guard force || (state != .disabled && now-lastRead>delay) else{return}
        followup?.cancel();followup=nil
        let read=observation(at:now,stationary:NSEvent.pressedMouseButtons==0)
        readInProgress=true;lastRead=now
        // Arm the original periodic fallback even if the initial reply becomes
        // obsolete before delivery (for example, the user immediately drags).
        startTimer()
        worker.async { [weak self] in
            let result=FinderIcons.read(primaryTop:top,requestPermission:prompt)
            DispatchQueue.main.async { [weak self] in self?.complete(result,from:read,prompt:prompt,remaining:remaining) }
        }
    }
    private func complete(_ result:Result<FinderIcons.Snapshot,FinderIcons.Issue>,from read:Observation,
                          prompt:Bool,remaining:Int) {
        readInProgress=false
        let repeatRead=readAgain
        readAgain=false
        guard observing,let desktop,!desktop.quitting,!desktop.isDesktopIdle,state != .disabled else{return}
        if state == .requesting && !prompt {refresh(force:true,prompt:true);return}
        defer {if repeatRead {refresh(force:true)}}
        guard read.generation==generation else{return}
        let now=ProcessInfo.processInfo.systemUptime
        // Cover drags originating outside Finder's desktop and a mouse-up
        // queued before delivery of the global NSEvent monitor callback.
        let lastRelease=CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.leftMouseUp)
        let stationary=NSEvent.pressedMouseButtons==0 && lastRelease >= now-read.began
        if let pending=candidate,
           CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.leftMouseDragged) < now-pending.received {
            candidate=nil
        }
        receive(result,from:read,at:now,stationary:stationary)
        guard state == .ready || state == .failed(.unavailable) else{return}
        // A single 4 s pulse can trigger at most two verification reads,
        // even if Finder is continuously re-sorting a large batch of files.
        if candidate != nil && !repeatRead && remaining>0 {
            scheduleCheck(remaining:remaining-1)
        }
    }
    private func startTimer() {
        if timer==nil {
            let pulse=Timer.scheduledTimer(withTimeInterval:4,repeats:true){[weak self] timer in
                MainActor.assumeIsolated {
                    guard let self,let desk=self.desktop else{timer.invalidate();return}
                    if !desk.preferences.hidden && !desk.panels.isEmpty && !desk.isDesktopIdle &&
                        self.followup==nil && NSEvent.pressedMouseButtons==0 {
                        self.refresh(force:self.state == .failed(.unavailable))
                    }
                }
            }
            pulse.tolerance=0.6
            timer=pulse
        }
    }
}

extension Desktop {
    func obstaclesChanged(){
        placement?.refreshScreens()
        for panel in panels.values where panel.hasDrag {panel.refreshDragMap()}
    }
}
