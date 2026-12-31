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
    let active:Bool
    let dragging:Bool
    let pulse:CGFloat
    var early=false
    private struct Shift {
        let start:Double
        let from:Double
        let to:Double
        func value(at time:Double) -> Double {
            OrbitGapRibbon.transition(from:from,to:to,progress:(time-start)/0.16)
        }
    }
    @State private var shift:Shift?
    @State private var wave=GapWave()
    @State private var braking=false
    @State private var glint:Double?
    @State private var last:Mode?
    @State private var lowPower=false
    private var motion:Bool {mode == .playing || (mode == .paused && braking) || (mode == .finished && glint != nil)}
    private var uptime:Double {ProcessInfo.processInfo.systemUptime}

    var body:some View {
        Group {
            if mode == .still {
                picture(at:0,emphasis:pulse)
            } else if mode == .playing && shift == nil && !dragging {
                bars(picture(at:0,emphasis:0))
            } else if motion {
                // Build calendar ranges once per model update, outside the frame callback.
                let strip=picture(at:0,emphasis:0)
                TimelineView(.animation(minimumInterval:Cadence.interval(Cadence.drift,saving:lowPower))) { _ in
                    frame(strip,at:uptime)
                }
                .onAppear {lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled}
                .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
                    lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled
                }
            } else {
                picture(at:wave.seconds(at:uptime),emphasis:0)
            }
        }
        .frame(width:292,height:44)
        .onChange(of:edge) {previous,current in
            guard mode == .playing,ready,!dragging else {shift=nil;return}
            let t=uptime
            let original=shift?.value(at:t) ?? previous
            shift=Shift(start:t,from:original,to:current)
        }
        .onChange(of:ready) {_,_ in shift=nil}
        .task(id:shift?.start) {
            guard shift != nil else {return}
            do {try await Task.sleep(for:.milliseconds(180))} catch {return}
            shift=nil
        }
        .onChange(of:mode,initial:true) {_,new in
            guard new != .still || last != nil else {return}
            let t=uptime
            shift=nil
            braking=last == .playing && new == .paused
            glint=(last == .playing || last == .paused) && new == .finished ? t:nil
            wave.drive(at:t,playing:new == .playing,brake:braking)
            last=new
        }
        .task(id:mode) {
            if mode == .paused && braking {
                do {try await Task.sleep(for:.seconds(GapWave.braking))} catch {return}
                wave.drive(at:uptime,playing:false)
                braking=false
            } else if mode == .finished && glint != nil {
                do {try await Task.sleep(for:.milliseconds(180))} catch {return}
                glint=nil
            }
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
                OrbitGapBars(shape:.init(start:OrbitGapRibbon.x(chosen.lowerBound),end:OrbitGapRibbon.x(chosen.upperBound),ready:ready),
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
        next.completion=glint.map{min(1,max(0,(time-$0)/0.18))} ?? 0
        if let shift,let range=strip.selection {
            let end=shift.value(at:time)*GapPlan.horizon
            if end>range.lowerBound {next.selection=range.lowerBound..<end}
        }
        return next
    }

    func picture(at phase:Double,emphasis:CGFloat) -> OrbitGapRibbon {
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
                              phase:0.07+phase/GapWave.period,active:motion,focused:active,pressed:dragging,
                              reduceMotion:mode == .still,completion:emphasis,buffer:GapPlan.lead,
                              highlight:pulse,early:early)
    }
}

#if ORBIT_INK_QA
enum GapDrawProbe {
    @MainActor static var reduceMotion=false
    nonisolated(unsafe) static var render:((Double,Double,Bool)->Void)?
}
#endif
