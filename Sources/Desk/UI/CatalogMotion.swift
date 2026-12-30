import SwiftUI
import QuartzCore

extension EnvironmentValues {
    @Entry var catalogPulse:CGFloat=0
    @Entry var catalogTurn:Double=0
    @Entry var catalogConductor:CatalogConductor?=nil
}

/// Monotonic time only. A sleeping menu never accumulates missed frames.
struct CatalogTour {
    static let duration=0.88,stagger=0.075
    private(set) var visible=[String]()
    private(set) var running=[String:Double]()
    private var waiting=[String]()
    private var next=0.0
    private(set) var enabled=false
    private(set) var scrolling=false

    mutating func allow(_ flag:Bool,at now:Double) {
        guard flag != enabled else{return}
        enabled=flag
        if !flag {scrolling=false}
        reset(at:now)
    }
    mutating func scroll(_ flag:Bool,at now:Double) {
        guard flag != scrolling else{return}
        scrolling=flag
        reset(at:now+(flag ? 0:0.12))
    }
    mutating func reset(at now:Double) {
        running.removeAll()
        waiting=enabled && !scrolling ? visible:[]
        next=now
    }
    mutating func show(_ key:String,_ present:Bool) {
        if present {
            guard !visible.contains(key) else{return}
            visible.append(key)
            if enabled && !scrolling {waiting.append(key)}
        } else {
            visible.removeAll{$0==key}
            running[key]=nil
            waiting.removeAll{$0==key}
        }
    }
    mutating func interact(_ key:String?,at now:Double) {
        guard enabled,!scrolling,let key,visible.contains(key),running[key]==nil else{return}
        waiting.removeAll{$0==key}
        if running.count==3,let oldest=running.min(by:{$0.value<$1.value})?.key {running[oldest]=nil}
        begin(key,at:now)
    }
    private mutating func begin(_ key:String,at now:Double) {
        running[key]=now
        next=now+Self.stagger
    }
    /// Returns nil when there is no pending frame or wakeup.
    mutating func advance(at now:Double)->Double? {
        guard enabled,!scrolling,!visible.isEmpty else{return nil}
        running=running.filter{now-$0.value<Self.duration}
        if running.count<3,now>=next,!waiting.isEmpty {
            let key=waiting.removeFirst()
            begin(key,at:now)
        }
        if !running.isEmpty {return 1.0/60}
        // Do not wake a stationary gallery. A fresh exposure, hover or
        // keyboard selection will restart only the corresponding examples.
        return waiting.isEmpty ? nil:max(0,next-now)
    }
    func pulse(_ key:String,at now:Double)->CGFloat {
        guard let start=running[key] else{return 0}
        let t=min(1,max(0,(now-start)/Self.duration))
        return CGFloat(0.5-0.5*cos(t*2*Double.pi))
    }
}

/// Only the independently observed layers that are playing receive new values.
@Observable final class CatalogLight {
    var pulse:CGFloat=0
    private(set) var turn=0.0
    private var last=0.0
    func advance(to value:CGFloat) {
        // Integrate forward travel. Stopping halfway through the tour must
        // leave a reel in place instead of rewinding with the pulse.
        if value>0 {turn=(turn+abs(Double(value)-last)*0.5).truncatingRemainder(dividingBy:8)}
        last=Double(value)
        pulse=value
    }
}
@MainActor final class CatalogConductor {
    private var tour=CatalogTour()
    private var lights=[String:CatalogLight]()
    private var clock:Task<Void,Never>?
    private var display:CADisplayLink?

    // The run loop retains the display link and its target. Never retain the
    // catalog through that chain, including during an interrupted transition.
    @MainActor private final class FrameTarget: NSObject {
        weak var owner: CatalogConductor?
        @objc func step(_ link:CADisplayLink) {
            guard let owner, owner.display === link else { link.invalidate(); return }
            owner.wake()
        }
    }
    private var prior=Set<String>()
    private var now:Double {CACurrentMediaTime()}
    var playing:Int {tour.running.count}
    var pending:Bool {clock != nil || display != nil}
    func allow(_ flag:Bool) {
        guard tour.enabled != flag else{return}
        tour.allow(flag,at:now)
        wake()
    }
    func scroll(_ flag:Bool) {
        guard tour.scrolling != flag else{return}
        tour.scroll(flag,at:now)
        wake()
    }
    func show(_ key:String,_ light:CatalogLight,_ visible:Bool) {
        if visible {
            if lights[key] === light {return}
            lights[key]?.advance(to:0)
            lights[key]=light
        } else {
            guard lights[key] === light else{return}
            lights[key]=nil
            light.advance(to:0)
        }
        tour.show(key,visible)
        if !tour.scrolling {wake()}
    }
    func interact(_ key:String?=nil) {
        guard tour.enabled else{return}
        tour.interact(key,at:now)
        if key != nil {wake()}
    }
    private func tick()->Double? {
        let instant=now
        let delay=tour.advance(at:instant)
        for id in prior where tour.running[id]==nil {lights[id]?.advance(to:0)}
        prior=Set(tour.running.keys)
        for id in prior {lights[id]?.advance(to:tour.pulse(id,at:instant))}
        return delay
    }
    private func stopDisplay() {
        display?.invalidate()
        display=nil
    }
    private func wake() {
        clock?.cancel()
        clock=nil
        guard let delay=tick() else {stopDisplay();return}
        if !tour.running.isEmpty {
            if display != nil {return}
            if let screen=NSApp?.keyWindow?.screen ?? NSScreen.main {
                let target=FrameTarget()
                target.owner=self
                let link=screen.displayLink(target:target,selector:#selector(FrameTarget.step(_:)))
                let hz=Float(max(30,screen.maximumFramesPerSecond))
                let cap=ProcessInfo.processInfo.isLowPowerModeEnabled ? min(30,hz):hz
                link.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:cap,preferred:cap)
                display=link
                link.add(to:.main,forMode:.common)
                return
            }
        }
        // No display callbacks during the idle interval or scroll settling time.
        stopDisplay()
        clock=Task { [weak self] in
            do {try await Task.sleep(for:.seconds(delay))} catch {return}
            guard !Task.isCancelled,let self else{return}
            self.clock=nil
            self.wake()
        }
    }
    deinit {clock?.cancel();display?.invalidate()}
}
