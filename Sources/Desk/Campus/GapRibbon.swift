import SwiftUI

/// One monotonic phase for the complete strip. It is independent of the study
/// clock. Losing visibility freezes it without deferring frames for playback.
struct GapWave {
    static let period=OrbitGapRibbon.period
    static let braking:Double=0.12
    private var elapsed:Double=0
    private var anchor:Double?
    private var slowing=false

    func seconds(at t:Double) -> Double {
        guard let anchor else {return elapsed}
        let delta=max(0,t-anchor)
        guard slowing else {return elapsed+delta}
        let u=min(delta,Self.braking)
        return elapsed+u-u*u/(2*Self.braking)
    }
    mutating func drive(at t:Double,playing:Bool,brake:Bool=false) {
        elapsed=seconds(at:t)
        slowing=brake && anchor != nil
        anchor=playing || slowing ? t:nil
    }
}

struct GapRibbon:View {
    enum Mode {case hidden,still,playing,paused,finished}
    let mode:Mode
    let plan:GapPlan
    let start:Date?
    let edge:Double
    let spans:[StudySpan]
    let position:Date
    let finished:Bool
    let ready:Bool
    /// The keyboard moves the end. What it does is never animated.
    let active:Bool
    let dragging:Bool
    let pulse:CGFloat
    var early=false
    var tint=CardLook.accent
    private struct Stage:Equatable {let mode:Mode;let ready:Bool}
    @State private var gestures=GapGestures()
    @State private var former:Int?
    /// The band has drawn itself once. It does not do so again after another window has covered it.
    @State private var arrived=false
    @State private var wave=GapWave()
    @State private var braking=false
    @State private var last:Stage?
    @State private var lowPower=false
    private var uptime:Double {ProcessInfo.processInfo.systemUptime}
    /// Time only runs in a session. A band that waits for its start stands still.
    private var breathes:Bool {mode == .playing && !ready}
    /// The place where the needle stands, as a share of the band.
    private var goal:Double {ready || (finished && !early) ? edge:plan.fraction(position)}

    var body:some View {
        Group {
            if mode == .still {
                picture(at:0)
            } else if mode != .hidden && (gestures.last != nil || braking) {
                // Build calendar ranges once per model update, outside the frame callback.
                let strip=picture(at:0)
                let frames:Double=gestures.last == nil ? Cadence.drift:60
                TimelineView(.animation(minimumInterval:Cadence.interval(frames,saving:lowPower))) { _ in
                    frame(strip,at:uptime)
                }
                .onAppear {lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled}
                .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
                    lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled
                }
            } else if breathes {
                bars(picture(at:0))
            } else {
                picture(at:wave.seconds(at:uptime))
            }
        }
        .frame(width:292,height:44)
        .onChange(of:edge) {previous,current in
            guard mode == .playing,ready,!dragging,!active else {gestures.end=nil;return}
            // The clock also moves an end that is far away, by less than is seen.
            guard gestures.end != nil || abs(current-previous)*280>0.5 else {return}
            gestures.end=GapTravel.next(gestures.end,from:previous,to:current,at:uptime)
        }
        .onChange(of:tint) {previous,_ in
            guard mode == .playing || mode == .paused else {return}
            former=previous
            gestures.sweep=uptime
        }
        .onChange(of:Stage(mode:mode,ready:ready),initial:true) {_,new in
            guard new.mode != .still || last != nil else {return}
            let t=uptime,old=last
            let seen=new.mode != .hidden && new.mode != .still
            if !seen {gestures=GapGestures()}
            braking=old?.mode == .playing && old?.ready == false && new.mode == .paused
            wave.drive(at:t,playing:breathes,brake:braking)
            last=new
            guard seen else {return}
            if !arrived {
                arrived=true
                gestures.arrive=t
            } else if let old,old.mode != .hidden,old.mode != .still {
                if old.ready,!new.ready {gestures.launch=t}
                else if !old.ready,new.ready {gestures.arrive=t}
                if new.mode == .finished,old.mode != .finished {gestures.close=t}
            }
        }
        .onChange(of:ready || finished) {
            // The needle goes over from the chosen end to now, and back.
            guard mode != .hidden,mode != .still,arrived else {return}
            gestures.end=nil
            gestures.needle=GapTravel.next(gestures.needle,from:ready || finished ? plan.fraction(position):edge,to:goal,at:uptime)
        }
        .task(id:gestures.last) {
            guard gestures.last != nil else {return}
            do {try await Task.sleep(for:.seconds(GapGestures.length+0.02))} catch {return}
            gestures.settle(at:uptime)
            if gestures.sweep == nil {former=nil}
        }
        .task(id:mode) {
            guard mode == .paused && braking else {return}
            do {try await Task.sleep(for:.seconds(GapWave.braking))} catch {return}
            wave.drive(at:uptime,playing:false)
            braking=false
        }
    }

    /// The wave runs by itself. Only a new minute or another plan paints anything.
    private func bars(_ strip:OrbitGapRibbon) -> some View {
        var under=strip,over=strip
        under.part = .under
        over.part = .over
        let t=uptime
        return ZStack(alignment:.topLeading) {
            under
            if let chosen=strip.selection {
                OrbitGapBars(shape:.init(start:OrbitGapRibbon.x(chosen.lowerBound),end:OrbitGapRibbon.x(chosen.upperBound),tint:tint),
                             passed:strip.spans.filter{!$0.isEmpty}.map{OrbitGapRibbon.x($0.lowerBound)..<OrbitGapRibbon.x($0.upperBound)},
                             elapsed:wave.seconds(at:t),uptime:t)
                    .frame(width:280,height:44).offset(x:6)
            }
            over
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    private func frame(_ strip:OrbitGapRibbon,at time:Double) -> OrbitGapRibbon {
        var next=strip
        next.phase=0.07+wave.seconds(at:time)/GapWave.period
        next.moment=gestures.moment(at:time)
        if gestures.sweep != nil {next.former=former}
        if let end=gestures.end,let range=strip.selection {
            let place=end.value(at:time)*GapPlan.horizon
            if place>range.lowerBound {next.selection=range.lowerBound..<place}
        }
        next.needle=gestures.needle.map {$0.value(at:time)*GapPlan.horizon}
        return next
    }

    func picture(at phase:Double) -> OrbitGapRibbon {
        let origin=plan.origin
        let begin=start?.timeIntervalSince(origin) ?? 0
        let end=edge*GapPlan.horizon
        let mark=position.timeIntervalSince(origin)
        let selection=start != nil && end>begin ? begin..<end:nil
        let schedule=plan.busy.map{$0.start.timeIntervalSince(origin)..<$0.end.timeIntervalSince(origin)}
        var history=[Range<TimeInterval>]()
        var waits=[Range<TimeInterval>]()
        var last=begin
        for span in spans where span.end>span.start {
            let a=span.start.timeIntervalSince(origin),b=span.end.timeIntervalSince(origin)
            if a>last {waits.append(last..<a)}
            history.append(a..<b)
            last=max(last,b)
        }
        if !finished && !history.isEmpty && mark>last {waits.append(last..<mark)}
        let state:OrbitGapRibbon.State=ready ? .ready:finished ? .complete:mode == .paused ? .paused:.playing
        return OrbitGapRibbon(state:state,selection:selection,now:mark,busy:schedule,spans:history,
                              gaps:waits,departure:plan.limits.departure?.timeIntervalSince(origin),
                              phase:0.07+phase/GapWave.period,tint:tint,focused:active,pressed:dragging,
                              reduceMotion:mode == .still,buffer:GapPlan.lead,
                              highlight:pulse,early:early)
    }
}

#if ORBIT_INK_QA
enum GapDrawProbe {
    @MainActor static var reduceMotion=false
    nonisolated(unsafe) static var render:((Double,Double,Bool)->Void)?
}
#endif
