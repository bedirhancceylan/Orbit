import SwiftUI

/// Presentation only. All offsets are elapsed seconds from one absolute
/// reference instant. The host owns timing, visibility, interaction and speech.
struct OrbitGapRibbon: View {
    enum State: Sendable { case ready, playing, paused, complete }

    nonisolated static let offsets: [TimeInterval] = (0...4).map { Double($0) * GapPlan.tick }
    nonisolated static let trackWidth: CGFloat = 280
    nonisolated static func minutes(forTranslation dx: CGFloat) -> Double {
        Double(dx / trackWidth) * GapPlan.horizonMinutes
    }
    nonisolated static let period: TimeInterval = 3.44
    static let size = CGSize(width: 292, height: 44)

    var state: State
    var selection: Range<TimeInterval>?
    var now: TimeInterval
    var busy: [Range<TimeInterval>] = []
    var spans: [Range<TimeInterval>] = []
    var gaps: [Range<TimeInterval>] = []
    var departure: TimeInterval? = nil
    var phase: Double
    var active: Bool
    var focused: Bool = false
    var pressed: Bool = false
    var reduceMotion: Bool = false
    var completion: Double = 0
    var buffer: TimeInterval = GapPlan.lead
    var highlight: CGFloat = 0
    var early = false
    /// What is painted. Moving bars leave out their own part.
    enum Part: Sendable { case all, under, over }
    var part = Part.all

    @Environment(\.accessibilityReduceMotion) private var systemReduce

    /// Drawing x excluding the six-point margin on each side.
    nonisolated static func x(_ seconds: TimeInterval) -> CGFloat {
        guard seconds.isFinite else { return 0 }
        return trackWidth * CGFloat(max(0, min(1, seconds / GapPlan.horizon)))
    }

    /// Only interpolate the displayed end during a change of duration.
    /// Hit-testing and eligibility always use the actual proposed end.
    nonisolated static func transition(from: TimeInterval, to: TimeInterval, progress: Double) -> TimeInterval {
        let p = min(1, max(0, progress))
        return from + (to - from) * (1 - pow(1 - p, 3))
    }

    nonisolated static func halfHeight(at unit: Double, phase: Double, ready: Bool) -> CGFloat {
        let light = cos(2 * .pi * (unit - phase))
        return CGFloat(8 + 7 * sin(unit * .pi) + 0.73 * (ready ? 1 : 0.58) * light)
    }

    var showsKeyboardFocus: Bool { state == .ready && focused && !pressed }

    var body: some View {
        let still = systemReduce || reduceMotion
        let snapshot = OrbitGapSnapshot(
            ready: state == .ready, selection: selection, now: now, busy: busy,
            spans: spans, gaps: gaps, departure: departure,
            phase: still || !phase.isFinite ? 0.07 : phase - floor(phase),
            pressed: pressed, keyboardFocus: showsKeyboardFocus,
            early: state == .complete && early,
            finish: still || !active || state != .complete ? 0 : min(1, max(0, completion)),
            highlight: highlight, buffer: buffer.isFinite ? max(0, buffer) : 0, part: part
        )
        Canvas(opaque: false, rendersAsynchronously: false) { graphics, _ in
            #if ORBIT_INK_QA
            GapDrawProbe.render?((phase-0.07)*Self.period,(selection?.upperBound ?? 0)/GapPlan.horizon,active)
            #endif
            graphics.translateBy(x: 6, y: 0)
            snapshot.draw(in: &graphics)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct OrbitGapSnapshot: Sendable {
    let ready: Bool
    let selection: Range<TimeInterval>?
    let now: TimeInterval
    let busy, spans, gaps: [Range<TimeInterval>]
    let departure: TimeInterval?
    let phase: Double
    let pressed, keyboardFocus, early: Bool
    let finish: Double
    let highlight: CGFloat
    let buffer: Double
    let part: OrbitGapRibbon.Part

    private func color(_ hex: Int, _ opacity: Double = 1) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255, opacity: opacity)
    }
    private func shape(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 0) -> Path {
        guard w > 0, h > 0 else { return Path() }
        let radius = min(r, min(w,h) / 2)
        return Path(roundedRect: CGRect(x:x,y:y,width:w,height:h),cornerRadius:radius,style:.circular)
    }
    private func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
    }
    private func x(_ t: TimeInterval) -> CGFloat { OrbitGapRibbon.x(t) }

    func draw(in c: inout GraphicsContext) {
        let start = x(selection?.lowerBound ?? 0)
        let end = x(selection?.upperBound ?? 0)
        if part != .over {
            for i in 0...60 {
                let mark = CGFloat(i) * OrbitGapRibbon.trackWidth / 60
                if i.isMultiple(of:15) {
                    c.fill(shape(mark-0.56,7,1.12,30,0.55),with:.color(color(0x717784,0.83)))
                } else if mark < start || mark > end || selection == nil {
                    c.fill(disc(mark,22,1.32),with:.color(color(0x707780,0.87)))
                }
            }
            if early && end > start { drawResult(from:start,to:end,in:&c) }
            for interval in busy where !interval.isEmpty {
                drawBusy(interval,in:&c)
            }
        }
        if part == .under { return }
        if !early && end > start {
            if part == .all { drawSelection(from:start,to:end,in:&c) }
            for gap in gaps where !gap.isEmpty {
                let a = x(gap.lowerBound), w = x(gap.upperBound) - a
                guard w > 0 else { continue }
                c.fill(shape(a,4,w,36),with:.color(color(0x08090b)))
                let dash = min(1.5,w)
                for i in 0..<4 {
                    let y = 12 + CGFloat(i)*6
                    c.fill(shape(a+(w-dash)/2,y,dash,3,0.7),with:.color(color(0xc3c7d1)))
                }
            }
        }
        if end > start || (early && now.isFinite) {
            let tip = early ? x(now) : end
            let halo = max(highlight,CGFloat(sin(.pi*finish)))
            let radius: CGFloat = pressed ? 6.5 : 5
            c.fill(shape(tip-1,6,2,32,1),with:.color(color(0xf8f9fa)))
            if keyboardFocus {
                // A two-point dark separation and a two-point white outer ring.
                c.fill(disc(tip,22,radius+4),with:.color(.white))
                c.fill(disc(tip,22,radius+2),with:.color(color(0x08090b)))
            } else {
                c.fill(disc(tip,22,radius+2.2+halo*1.9),with:.color(color(0x60f0d1,0.13+0.32*Double(halo))))
            }
            c.fill(disc(tip,22,radius),with:.color(color(0xf8f9fa)))
            c.fill(disc(tip,22,2.08),with:.color(color(0x128773)))
        }
        if now.isFinite && !early {
            let mark = x(now)
            if ready {
                c.fill(shape(mark-0.5,11,1,22,0.5),with:.color(color(0xf8f9fa,0.67)))
            } else {
                c.fill(shape(mark-0.88,5,1.76,34,0.8),with:.color(color(0xf8f9fa)))
                c.fill(disc(mark,4.5,2.65),with:.color(color(0xf8f9fa)))
            }
        }
        if let departure, (0...GapPlan.horizon).contains(departure) {
            let mark = x(departure)
            c.fill(shape(mark-0.9,2,1.8,37,0.8),with:.color(color(0xffb36b)))
            var flag = Path()
            flag.move(to:CGPoint(x:mark,y:1))
            flag.addLine(to:CGPoint(x:mark+8,y:4))
            flag.addLine(to:CGPoint(x:mark,y:9))
            flag.closeSubpath()
            c.fill(flag,with:.color(color(0xffb36b)))
        }
    }

    private func drawResult(from start: CGFloat, to end: CGFloat, in c: inout GraphicsContext) {
        // Only the unworked tail is outlined. Gaps between real spans stay empty.
        let edge = x(now)
        if end-edge > 1 {
            let count = max(1,Int(((end-edge)/4.5).rounded()))
            let pitch = (end-edge)/CGFloat(count)
            let width = min(3.26,pitch*0.79)
            for i in 0..<count {
                let center = edge+(CGFloat(i)+0.5)*pitch
                let a = center-width/2
                if busy.contains(where:{ x($0.lowerBound-buffer)<a+width && x($0.upperBound)>a }) { continue }
                let half = OrbitGapRibbon.halfHeight(at:(center-start)/(end-start),phase:0.07,ready:false)
                let outline = shape(a+0.4,22-half+0.4,width-0.8,half*2-0.8,width/2)
                c.stroke(outline,with:.color(color(0x9096a2)),lineWidth:0.8)
            }
        }
        for span in spans where !span.isEmpty {
            let a = max(start,x(span.lowerBound)), b = min(end,x(span.upperBound))
            guard b>a else { continue }
            let count = max(1,Int(((b-a)/4.5).rounded()))
            let pitch = (b-a)/CGFloat(count)
            // Keep the true width of short recorded intervals.
            let width = min(3.26,count == 1 ? pitch : pitch*0.79)
            for i in 0..<count {
                let center = a+(CGFloat(i)+0.5)*pitch
                let half = OrbitGapRibbon.halfHeight(at:(center-start)/(end-start),phase:0.07,ready:false)
                c.fill(shape(center-width/2,22-half,width,half*2,width/2),with:.color(color(0x60f0d1)))
            }
        }
    }

    private func drawBusy(_ interval: Range<TimeInterval>, in c: inout GraphicsContext) {
        let l = x(interval.lowerBound), r = x(interval.upperBound)
        let limit = x(interval.lowerBound-buffer)
        guard r > 0, interval.lowerBound <= GapPlan.horizon+buffer else { return }
        if l > limit {
            var hatch = c
            hatch.clip(to:shape(limit,13,l-limit,18))
            for i in -1..<5 {
                var line = hatch
                line.translateBy(x:limit,y:13+CGFloat(i)*5)
                line.rotate(by:.radians(-0.48))
                line.fill(shape(-1,0,7,1.5,0.7),with:.color(color(0xca9f88,0.88)))
            }
        }
        guard r > l else { return }
        c.fill(shape(l,14,r-l,16),with:.color(color(0x08090b)))
        let count = max(1,Int(((r-l)/4.5).rounded()))
        let pitch = (r-l)/CGFloat(count)
        let width = min(2.45,pitch*0.8)
        for i in 0..<count {
            let center = l + (CGFloat(i)+0.5)*pitch
            c.fill(shape(center-width/2,15.5,width,13,width/2),with:.color(color(0x9096a2,0.85)))
        }
    }

    private func drawSelection(from start: CGFloat, to end: CGFloat, in c: inout GraphicsContext) {
        let width = end-start
        var selected = c
        selected.clip(to:shape(start,0,width,44))
        let a = CGPoint(x:start,y:0), b = CGPoint(x:end,y:0)
        let remaining = Gradient(stops:[
            .init(color:color(0x4ccde9),location:0),
            .init(color:color(0x60f0d1),location:0.54),
            .init(color:color(0xbbffce),location:1)
        ])
        let passed = Gradient(colors:[color(0x117d99),color(0x069b75)])
        let count = max(1,Int((width/4.5).rounded()))
        let pitch = width/CGFloat(count)
        let bar = min(pitch*0.79,3.26)
        let amplitude: Double = ready ? 1 : 0.58
        var silhouettes = Path()
        for i in 0..<count {
            let unit = (Double(i)+0.5)/Double(count)
            let center = start+CGFloat(unit)*width
            let half = OrbitGapRibbon.halfHeight(at:unit,phase:phase,ready:ready)
            let light = 0.5+0.5*cos(2 * .pi * (unit-phase))
            let left = center-bar/2
            let capsule = shape(left,22-half,bar,half*2,bar/2)
            var wash = selected
            wash.opacity = 0.87+0.12*light
            wash.fill(capsule,with:.linearGradient(remaining,startPoint:a,endPoint:b))
            selected.fill(capsule,with:.color(color(0xd2fff3,amplitude*0.48*pow(light,5))))
            selected.fill(shape(left+0.5,22-half+0.5,bar-1,1.5,0.75),with:.color(.white.opacity(0.22)))
            if !spans.isEmpty { silhouettes.addPath(capsule) }
        }
        // A single mask for all elapsed spans, including partial capsules.
        if !spans.isEmpty {
            selected.clip(to:silhouettes)
            for span in spans where !span.isEmpty {
                let l = x(span.lowerBound)
                selected.fill(shape(l,0,x(span.upperBound)-l,44),with:.linearGradient(passed,startPoint:a,endPoint:b))
            }
        }
    }
}
