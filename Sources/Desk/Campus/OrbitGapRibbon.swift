import SwiftUI

/// Presentation only. All offsets are elapsed seconds from one absolute
/// reference instant. The host owns timing, visibility, interaction and speech.
struct OrbitGapRibbon: View {
    enum State: Sendable { case ready, playing, paused, complete }

    nonisolated static let offsets: [TimeInterval] = (0...4).map { Double($0) * GapPlan.mark }
    nonisolated static let trackWidth: CGFloat = 280
    nonisolated static func minutes(forTranslation dx: CGFloat) -> Double {
        Double(dx / trackWidth) * GapPlan.horizon / 60
    }
    nonisolated static let period: TimeInterval = 3.44
    static let size = CGSize(width: 292, height: 44)
    /// The middle of the button that starts a session, on the scale of the band.
    nonisolated static let button = 228.0

    var state: State
    var selection: Range<TimeInterval>?
    var now: TimeInterval
    var busy: [Range<TimeInterval>] = []
    var spans: [Range<TimeInterval>] = []
    var gaps: [Range<TimeInterval>] = []
    var departure: TimeInterval? = nil
    var phase: Double
    /// Where the needle stands while it goes from one meaning to another. Otherwise it stands at its own place.
    var needle: TimeInterval? = nil
    var moment = GapGestures.Moment.rest
    /// One colour for the whole band, the one of the topic. `former` is the colour that it had before.
    var tint = CardLook.accent
    var former: Int? = nil
    var focused: Bool = false
    var pressed: Bool = false
    var reduceMotion: Bool = false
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

    nonisolated static func halfHeight(at unit: Double, phase: Double, ready: Bool) -> CGFloat {
        let light = cos(2 * .pi * (unit - phase))
        return CGFloat(8 + 7 * sin(unit * .pi) + 0.73 * (ready ? 1 : 0.58) * light)
    }

    /// One bar of the band. Bars keep their places while the time changes. Only the last one grows or goes, by the part
    /// of it that the needle has passed.
    struct Bar: Equatable {
        static let pitch: CGFloat = 280 / 62, width: CGFloat = 3.2
        let center: CGFloat
        let unit: Double
        let cover: CGFloat
    }
    nonisolated static func bars(from start: CGFloat, to end: CGFloat) -> [Bar] {
        guard end > start else { return [] }
        return (0..<Int(((end - start) / Bar.pitch).rounded(.up))).map { i in
            let left = start + CGFloat(i) * Bar.pitch, center = left + Bar.pitch / 2
            return Bar(center: center, unit: Double(min(1, (center - start) / max(Bar.pitch, end - start))), cover: min(1, (end - left) / Bar.pitch))
        }
    }
    /// The light of the wave. A band that waits is one even colour.
    nonisolated static func light(at unit: Double, phase: Double) -> Double { 0.5 + 0.5 * cos(2 * .pi * (unit - phase)) }
    nonisolated static func shine(_ light: Double) -> Double { 0.26 * pow(light, 5) }
    /// The same colour in the shade, for time that is over.
    nonisolated static func worked(_ tint: Int) -> Int {
        var mixed = 0
        for shift in [16, 8, 0] {
            let a = Double((tint >> shift) & 255), b = Double((CardLook.ground >> shift) & 255)
            mixed |= Int((a * 0.42 + b * 0.58).rounded()) << shift
        }
        return mixed
    }

    var showsKeyboardFocus: Bool { state == .ready && focused && !pressed }

    var body: some View {
        let still = systemReduce || reduceMotion
        let snapshot = OrbitGapSnapshot(
            state: state, selection: selection, now: now, busy: busy,
            spans: spans, gaps: gaps, departure: departure,
            phase: still || !phase.isFinite ? 0.07 : phase - floor(phase), needle: needle,
            moment: still ? .rest : moment, tint: tint, former: former,
            pressed: pressed, keyboardFocus: showsKeyboardFocus,
            early: state == .complete && early,
            highlight: highlight, buffer: buffer.isFinite ? max(0, buffer) : 0, part: part
        )
        Canvas(opaque: false, rendersAsynchronously: false) { graphics, _ in
            #if ORBIT_INK_QA
            GapDrawProbe.render?((phase-0.07)*Self.period,(selection?.upperBound ?? 0)/GapPlan.horizon,state != .ready)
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
    let state: OrbitGapRibbon.State
    let selection: Range<TimeInterval>?
    let now: TimeInterval
    let busy, spans, gaps: [Range<TimeInterval>]
    let departure: TimeInterval?
    let phase: Double
    let needle: TimeInterval?
    let moment: GapGestures.Moment
    let tint: Int
    let former: Int?
    let pressed, keyboardFocus, early: Bool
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
    private var ready: Bool { state == .ready }

    func draw(in c: inout GraphicsContext) {
        let start = x(selection?.lowerBound ?? 0)
        let end = x(selection?.upperBound ?? 0)
        if part != .over {
            for i in 0...60 {
                let mark = CGFloat(i) * OrbitGapRibbon.trackWidth / 60, half = i.isMultiple(of:15)
                guard mark < start || mark > end || selection == nil else { continue }
                c.fill(disc(mark,22,half ? 1.4 : 1),with:.color(color(half ? CardLook.faint : 0x3A3C41)))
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
                c.fill(shape(a,4,w,36),with:.color(color(CardLook.ground)))
                let dash = min(1.5,w)
                for i in 0..<4 {
                    let y = 12 + CGFloat(i)*6
                    c.fill(shape(a+(w-dash)/2,y,dash,3,0.7),with:.color(color(CardLook.quiet)))
                }
            }
        }
        if let departure, (0...GapPlan.horizon).contains(departure) {
            // The way out is a plan like others. It only warns when the chosen time goes beyond it.
            let mark = x(departure), late = (selection?.upperBound ?? 0) > departure + 1
            let paint = color(late ? CardLook.caution : CardLook.quiet)
            c.fill(shape(mark-0.9,2,1.8,37,0.8),with:.color(paint))
            var flag = Path()
            flag.move(to:CGPoint(x:mark,y:1))
            flag.addLine(to:CGPoint(x:mark+8,y:4))
            flag.addLine(to:CGPoint(x:mark,y:9))
            flag.closeSubpath()
            c.fill(flag,with:.color(paint))
        }
        // While time runs the needle says now, and a thin line keeps the end that was chosen.
        if !ready && !early && end > start && state != .complete { c.fill(shape(end-0.5,6,1,32,0.5),with:.color(color(CardLook.text,0.35))) }
        let own = ready || (state == .complete && !early) ? (end > start ? selection?.upperBound : nil) : now
        if let place = needle ?? own, place.isFinite { drawNeedle(at:x(place),in:&c) }
    }

    /// The one mark that a person moves, or that time moves.
    private func drawNeedle(at tip: CGFloat, in c: inout GraphicsContext) {
        let radius: CGFloat = pressed ? 6 : 4 + highlight
        c.fill(shape(tip-2.4,3,4.8,38,2.4),with:.color(color(CardLook.ground)))
        c.fill(shape(tip-1,4,2,36,1),with:.color(color(CardLook.text)))
        if keyboardFocus {
            // A two-point dark separation and a two-point white outer ring.
            c.fill(disc(tip,22,radius+4),with:.color(.white))
        }
        c.fill(disc(tip,22,radius+2),with:.color(color(CardLook.ground)))
        c.fill(disc(tip,22,radius),with:.color(color(CardLook.text)))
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
                c.stroke(outline,with:.color(color(CardLook.faint)),lineWidth:0.8)
            }
        }
        for span in spans where !span.isEmpty {
            let a = max(start,x(span.lowerBound)), b = min(end,x(span.upperBound))
            guard b>a else { continue }
            let count = max(1,Int(((b-a)/4.5).rounded()))
            let pitch = (b-a)/CGFloat(count)
            // No minimum width. A few seconds are exactly their share of the band.
            let width = min(3.26,count == 1 ? pitch : pitch*0.79)
            for i in 0..<count {
                let center = a+(CGFloat(i)+0.5)*pitch
                let half = OrbitGapRibbon.halfHeight(at:(center-start)/(end-start),phase:0.07,ready:false)
                c.fill(shape(center-width/2,22-half,width,half*2,width/2),with:.color(color(tint)))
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
                line.fill(shape(-1,0,7,1.5,0.7),with:.color(color(CardLook.faint,0.8)))
            }
        }
        guard r > l else { return }
        c.fill(shape(l,14,r-l,16),with:.color(color(CardLook.ground)))
        let count = max(1,Int(((r-l)/4.5).rounded()))
        let pitch = (r-l)/CGFloat(count)
        let width = min(2.45,pitch*0.8)
        for i in 0..<count {
            let center = l + (CGFloat(i)+0.5)*pitch
            c.fill(shape(center-width/2,15.5,width,13,width/2),with:.color(color(CardLook.faint)))
        }
    }

    private func drawSelection(from start: CGFloat, to end: CGFloat, in c: inout GraphicsContext) {
        let reach = max(OrbitGapRibbon.button, OrbitGapRibbon.trackWidth - OrbitGapRibbon.button)
        let front = former == nil ? end : start + (end - start) * moment.front()
        // Time that runs has a light, and it comes up with the start.
        let lit = ready ? 0 : moment.launch.map { min(1, $0 / 0.28) } ?? (state == .complete ? 0 : 1)
        var silhouettes = Path()
        for bar in OrbitGapRibbon.bars(from: start, to: end) {
            var half = OrbitGapRibbon.halfHeight(at:bar.unit,phase:phase,ready:ready) * bar.cover
            half *= moment.height(unit: bar.unit, way: abs(Double(bar.center) - OrbitGapRibbon.button) / reach)
            // A finished band is closed. What is left of it is a line of beads.
            if state == .complete { half += (1.6 - half) * moment.closed(unit: bar.unit) }
            let width = OrbitGapRibbon.Bar.width, light = OrbitGapRibbon.light(at: bar.unit, phase: phase)
            let capsule = shape(bar.center-width/2,22-half,width,half*2,width/2)
            c.fill(capsule,with:.color(color(bar.center < front ? tint : former ?? tint,moment.opacity(unit: bar.unit)*(1-0.13*lit*(1-light)))))
            if lit > 0 { c.fill(capsule,with:.color(.white.opacity(lit*OrbitGapRibbon.shine(light)))) }
            if !spans.isEmpty { silhouettes.addPath(capsule) }
        }
        // A single mask for all elapsed spans, including partial capsules.
        if !spans.isEmpty && state != .complete {
            var selected = c
            selected.clip(to:silhouettes)
            for span in spans where !span.isEmpty {
                let l = x(span.lowerBound)
                selected.fill(shape(l,0,x(span.upperBound)-l,44),with:.color(color(OrbitGapRibbon.worked(tint))))
            }
        }
    }
}
