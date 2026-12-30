import SwiftUI

/// Nova's display reads a single snapshot from the source. Only the ribbon
/// interpolates between reads. It never advances a phase or starts a timer.
struct GapCounterStrip: View {
    let counter: GapConflict
    let now: Date
    let colors: GapPalette
    let visible: Bool
    let reduced: Bool

    private var accent: Color {counter.state == .onBreak ? colors.warning:colors.ink}
    static func clock(_ seconds:TimeInterval)->String {
        let total=Int(ceil(ClockMath.duration(seconds)))
        if total<3600 {return ClockMath.mmss(Double(total))}
        return String(format:"%ld:%02ld:%02ld",total/3600,(total/60)%60,total%60)
    }

    private var time: String { Self.clock(counter.remaining ?? floor(counter.elapsed)) }

    private func duration(_ value:TimeInterval)->String {
        let total=Int(ceil(value))
        return total%60==0 ? OrbitFormat.current.minutes(total/60):Self.clock(value)
    }

    private var leading: String {
        if counter.source == .pomodoro {
            let next=(counter.segment+1)%counter.segments.count
            let length=duration(counter.segments[next])
            if counter.state == .working {
                let long=next==counter.segments.count-1
                let phase=long ? orbitText("uzun mola","long break"):orbitText("mola","break")
                return orbitText("Odak","Focus")+" · "+length+" "+phase
            }
            let phase=next==0 ? orbitText("Uzun mola","Long break"):orbitText("Kısa mola","Short break")
            return phase+" · "+length+orbitText(" odak"," focus")
        }
        if counter.source == .stopwatch {return orbitText("Geçen süre","Elapsed")}
        if counter.state == .onBreak {return orbitText("Mola","Break")}
        if counter.source == .focus || counter.source == .nova {return orbitText("Odak","Focus")}
        return Self.clock(floor(counter.elapsed))+orbitText(" geçti"," elapsed")
    }

    private var trailing: String {
        if counter.source == .pomodoro {
            return orbitText("Tur ","Round ")+"\(counter.segment/2+1)/\(counter.segments.count/2)"
        }
        if let value=counter.duration {
            return orbitText("Hedef ","Target ")+duration(value)
        }
        return orbitText("Tur ","Laps ")+String(counter.laps.count)
    }

    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                VStack(alignment:.leading,spacing:1) {
                    Text(counter.source.title).font(.system(size:counter.label.isEmpty ? 20:18,weight:.bold))
                        .tracking(-0.45).minimumScaleFactor(0.8)
                    if !counter.label.isEmpty {
                        Text(verbatim:counter.label).font(.system(size:12,weight:.medium)).foregroundStyle(colors.sub)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
                Text(time).font(.system(size:27,weight:.semibold)).tracking(-1)
                    .monospacedDigit().minimumScaleFactor(0.6).foregroundStyle(accent)
                    .frame(width:time.count>5 ? 112:92,alignment:.trailing)
            }.frame(height:32)
            HStack(spacing:6) {
                Text(leading).foregroundStyle(accent).minimumScaleFactor(0.76)
                Spacer(minLength:0)
                Text(trailing).foregroundStyle(colors.sub).layoutPriority(1)
            }.font(.system(size:13,weight:.medium)).monospacedDigit().frame(height:16)
            if visible && !reduced {
                TimelineView(.animation(minimumInterval:ProcessInfo.processInfo.isLowPowerModeEnabled ? 1/30:nil)) { tick in
                    let delta=tick.date.timeIntervalSince(now)
                    ribbon(delta:delta>=0 && delta<2 ? delta:0)
                }.frame(height:26)
            } else {
                ribbon(delta:0).frame(height:26)
            }
        }.lineLimit(1).frame(width:274,height:74)
            .accessibilityElement(children:.combine).accessibilityHint(counter.hint)
    }

    private func ribbon(delta:TimeInterval) -> some View {
        Canvas {context,size in
            let width=size.width-10,mid=size.height/2
            context.translateBy(x:3,y:0)
            let elapsed=counter.elapsed+delta
            let phase=reduced ? 0.07:elapsed.truncatingRemainder(dividingBy:OrbitGapRibbon.period)/OrbitGapRibbon.period
            func bar(_ x:CGFloat,_ width:CGFloat,_ half:CGFloat,_ tint:Color) {
                let rect=CGRect(x:2+x-width/2,y:mid-half*0.70,width:width,height:1.40*half)
                context.fill(Path(roundedRect:rect,cornerRadius:width/2),with:.color(tint))
            }
            func marker(_ x:CGFloat) {
                bar(x,2,12,colors.text)
                let disc=Path(ellipseIn:CGRect(x:x-2,y:mid-4,width:8,height:8))
                context.fill(disc,with:.color(colors.text))
                context.stroke(disc,with:.color(colors.card),lineWidth:1.5)
            }
            guard let duration=counter.duration else {
                // The trailing minute scrolls continuously. Absolute lap
                // timestamps move with it and no end or target is implied.
                let first=elapsed-60
                for i in 0...60 {
                    let second=Int(elapsed)-i
                    guard second>=0 else {break}
                    let x=(Double(second)-first)*width/60
                    let height=OrbitGapRibbon.halfHeight(at:x/width,phase:phase,ready:false)
                    bar(x,3,height,accent.opacity(0.2+0.8*x/width))
                }
                for lap in counter.laps.reversed() {
                    if lap<first {break}
                    if lap<=elapsed {bar((lap-first)*width/60,2,12,colors.warning)}
                }
                marker(width)
                return
            }
            let sections=counter.segments
            let total=sections.reduce(0,+)
            let gutter:CGFloat=4
            let available=width-gutter*CGFloat(sections.count-1)
            var start:CGFloat=0
            var tip:CGFloat=0
            for (index,length) in sections.enumerated() {
                let w=available*length/total
                let bars=max(1,Int((w/4.55).rounded()))
                let pitch=w/Double(bars)
                let tint=index%2==1 ? colors.warning:colors.ink
                let progress=index<counter.segment ? 1:index>counter.segment ? 0:min(1,elapsed/duration)
                if index==counter.segment {tip=start+progress*w}
                for i in 0..<bars {
                    let u=(Double(i)+0.5)/Double(bars)
                    let height=OrbitGapRibbon.halfHeight(at:u,phase:phase,ready:false)
                    let filled=u<=progress
                    let opacity=filled ? 0.76+0.24*cos((u-phase)*2*Double.pi):index==counter.segment ? 0.3:0.17
                    bar(start+u*w,min(3.35,pitch*0.8),height,tint.opacity(opacity))
                }
                start+=w+gutter
            }
            marker(tip)
        }.accessibilityHidden(true)
    }
}
