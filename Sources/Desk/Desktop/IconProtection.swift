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
    @Published private(set) var usingMargins=false
    private var fallback=[CGRect]()
    private var dropped:DispatchWorkItem?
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
    func accept(_ icons:FinderIcons.Snapshot) {
        if state != .ready {state = .ready}
        if incomplete != icons.incomplete {incomplete=icons.incomplete}
        apply(icons.boxes)
    }
    private var worker=DispatchQueue(label:"local.kiyi.desktop.icons",qos:.utility)
    private var readInProgress=false
    private var screenChanged=false
    private var lastRead = -Double.infinity
    private var timer:Timer?
    private weak var desktop:Desktop?

    func start(_ desk:Desktop) {
        guard desk.writable else{return}
        desktop=desk
        if desk.preferences.avoidDesktopIcons == false {state = .disabled}
        configureColumns(desk.preferences.reserveColumns != false,displays:NSScreen.screens.map(\.visibleFrame))
        if state != .disabled {refresh(force:true)}
    }
    func stop() {
        timer?.invalidate();timer=nil
        dropped?.cancel();dropped=nil
        desktop=nil
    }
    func enable() {
        guard let desktop else{return}
        desktop.preferences.avoidDesktopIcons=true
        desktop.save()
        state = .requesting
        refresh(force:true,prompt:true)
    }
    func disable() {
        guard let desktop else{return}
        desktop.preferences.avoidDesktopIcons=false
        timer?.invalidate();timer=nil;state = .disabled
        apply([])
        desktop.save()
    }
    func displayChanged() {
        if let desk=desktop {
            // Old icon coordinates belong to the previous screen topology.
            // Don't overwrite a saved position before the displays settle.
            fallback=desk.preferences.reserveColumns != false ? Self.edgeColumns(NSScreen.screens.map(\.visibleFrame)) : []
            columns=columns.isEmpty ? []:fallback
            finderRects=[]
            rects=columns
        }
        if readInProgress {screenChanged=true}
        else {refresh(force:true)}
    }
    func finderDrop() {
        guard state == .ready || state == .failed(.unavailable) else{return}
        dropped?.cancel()
        refresh(force:true)
        // Finder may publish new coordinates a little after mouse-up.
        let pass=DispatchWorkItem{[weak self] in self?.refresh(force:true)}
        dropped=pass
        DispatchQueue.main.asyncAfter(deadline:.now()+0.32,execute:pass)
    }
    func refresh(force:Bool=false,prompt:Bool=false) {
        guard let desktop,!desktop.quitting,desktop.writable,desktop.preferences.avoidDesktopIcons != false,
              let top=NSScreen.screens.first?.frame.maxY else{return}
        let now=ProcessInfo.processInfo.systemUptime
        guard Bundle.main.bundleIdentifier=="local.kiyi.desktop" else{return}
        if readInProgress {if force {readAgain=true};return}
        // Recheck authorization silently after the user grants access in Settings.
        let delay:Double = state == .ready ? 0.55 : 2
        guard force || (state != .disabled && now-lastRead>delay) else{return}
        readInProgress=true;lastRead=now
        worker.async { [weak self] in
            let result=FinderIcons.read(primaryTop:top,requestPermission:prompt)
            DispatchQueue.main.async { [weak self] in self?.complete(result,prompt:prompt) }
        }
    }
    private func complete(_ result:Result<FinderIcons.Snapshot,FinderIcons.Issue>,prompt:Bool) {
        readInProgress=false
        let repeatRead=readAgain
        readAgain=false
        guard let desktop,!desktop.quitting,state != .disabled else{return}
        if state == .requesting && !prompt {refresh(force:true,prompt:true);return}
        if screenChanged {screenChanged=false;refresh(force:true);return}
        defer {if repeatRead {refresh(force:true)}}
        switch result {
        case .failure(let issue):
            state = .failed(issue)
            // Don't discard the last valid snapshot on a transient Finder timeout.
            if issue == .unavailable {apply(finderRects)}
            if issue != .unavailable {
                timer?.invalidate();timer=nil
                apply([])
                return
            }
        case .success(let icons):
            accept(icons)
        }
        if timer==nil {
            let pulse=Timer.scheduledTimer(withTimeInterval:4,repeats:true){[weak self] timer in
                MainActor.assumeIsolated {
                    guard let self,let desk=self.desktop else{timer.invalidate();return}
                    if !desk.preferences.hidden && !desk.panels.isEmpty && !desk.isDesktopIdle {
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
        reflowDesktop()
    }
}
