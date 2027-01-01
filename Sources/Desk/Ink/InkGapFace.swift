import SwiftUI

struct GapPalette {
    let dark:Bool
    var card:Color { .rgb(dark ? 0x08090b:0xfcfdfd) }
    var text:Color { .rgb(dark ? 0xf7f9fc:0x151920) }
    var sub:Color { .rgb(dark ? 0xb4bcca:0x4d5869) }
    var ink:Color { .rgb(dark ? 0x60f0d1:0x096b58) }
    var onInk:Color { .rgb(dark ? 0x0d211c:0xffffff) }
    var bar:Color { .rgb(dark ? 0x283038:0xdfe4ea) }
    var busy:Color { .rgb(dark ? 0x616c7e:0x8995a3) }
    var ruler:Color { .rgb(dark ? 0x8995a5:0x627086) }
    var past:Color { .rgb(dark ? 0x27c19b:0x08715a) }
    var future:Color { .rgb(dark ? 0xa1f1d7:0x7cdbc0) }
    var warning:Color { .rgb(dark ? 0xffbf85:0x8e4000) }
    var step:Color { .rgb(dark ? 0x22262e:0xecf0f4) }
}

/// Nova always reserves the same 16 points for the upcoming four hours.
/// Use absolute increments so the labels also follow daylight-saving changes.
struct GapHourRow:View {
    let origin:Date
    let colors:GapPalette
    let twelveHour:Bool?
    static func dates(from origin:Date)->[Date] {
        OrbitGapRibbon.offsets.map {origin+$0}
    }

    static func labels(from origin:Date,format:OrbitFormat = .current,twelveHour:Bool?)->[String] {
        let full=dates(from:origin).map {format.time($0,twelveHour:twelveHour)}
        return full.enumerated().map { i,value in
            guard i>0 else {return value}
            for suffix in [" AM"," PM","ÖÖ ","ÖS "] where full[i-1].contains(suffix) && value.contains(suffix) {
                return value.replacingOccurrences(of:suffix,with:"")
            }
            return value
        }
    }

    /// Read aloud, the first time of another day brings its weekday along.
    static func spoken(from origin:Date,format:OrbitFormat = .current,zone:TimeZone = .autoupdatingCurrent,twelveHour:Bool?)->[String] {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        let all=dates(from:origin)
        return all.enumerated().map { i,date in
            let time=format.time(date,zone:zone,twelveHour:twelveHour)
            guard i>0,!calendar.isDate(date,inSameDayAs:all[i-1]) else {return time}
            return format.date(date,zone:zone,template:"EEEE")+" "+time
        }
    }

    var body:some View {
        let ticks=Self.labels(from:origin,twelveHour:twelveHour)
        ZStack {
            ForEach(ticks.indices,id:\.self) { i in
                // A period marker can appear twice across noon or midnight.
                // Compress the label locally so the centre ticks stay on the ruler.
                let period=ticks[i].contains(" ")
                let edge=i==0 || i==ticks.count-1
                let x=OrbitGapRibbon.x(OrbitGapRibbon.offsets[i])
                Text(verbatim:ticks[i]).font(.system(size:period ? 10.5:11.5,weight:.semibold))
                    .fontWidth(period ? .condensed:.standard)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(i==0 ? colors.text:colors.sub)
                    .frame(width:edge ? 46:50,alignment:edge ? (i==0 ? .leading:.trailing):.center)
                    .position(x:edge ? x+(i==0 ? 1:-1)*(period ? 19:23):x,y:8)
            }
        }.frame(width:280,height:16).allowsHitTesting(false)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(Self.spoken(from:origin,twelveHour:twelveHour).joined(separator:", "))
    }
}

private struct GapAxis:View {
    let plan:GapPlan
    let colors:GapPalette
    let start:Date?
    var edge:Double
    let spans:[StudySpan]
    let position:Date
    let finished:Bool
    let ready:Bool
    let mode:GapRibbon.Mode
    let active:Bool
    var dragging=false
    var early=false
    var detail:[String]=[]
    var catalogPulse:CGFloat?
    var twelveHour:Bool?
    private func stamp(_ date:Date) -> String {OrbitFormat.current.time(date,twelveHour:twelveHour)}
    private var description:String {
        var parts=GapHourRow.spoken(from:plan.origin,twelveHour:twelveHour)
        if !detail.isEmpty {parts+=detail}
        else if let start {parts.append(stamp(start)+" – "+stamp(plan.origin+edge*GapPlan.horizon))}
        for interval in plan.busy where interval.start<plan.origin+GapPlan.horizon {
            parts.append(orbitText("Meşgul","Busy")+" "+stamp(interval.start)+" – "+stamp(interval.end))
        }
        if let date=plan.limits.departure {parts.append(orbitText("Çıkış ","Leave ")+stamp(date))}
        return parts.joined(separator:", ")
    }

    var body:some View {
        ZStack(alignment:.top) {
            let ribbon=GapRibbon(mode:mode,plan:plan,start:start,edge:edge,spans:spans,
                                 position:position,finished:finished,ready:ready,active:active,dragging:dragging,pulse:catalogPulse ?? 0,early:early)
            if catalogPulse != nil {ribbon.picture(at:0,emphasis:0)}
            else {ribbon}
            GapHourRow(origin:plan.origin,colors:colors,twelveHour:twelveHour).offset(y:40)
        }.frame(width:280,height:56,alignment:.top).accessibilityElement(children:.ignore)
            .accessibilityLabel(description)
    }
}

/// Static catalog data shares the installed card’s drawing. Only the common
/// catalog pulse can emphasize the chosen boundary. There is no local clock.
struct GapCatalogArtwork:View {
    @Environment(\.catalogPulse) private var pulse
    private let colors=GapPalette(dark:true)
    static let example:GapPlan = {
        let calendar=Calendar(identifier:.gregorian)
        let date=DateComponents(year:2026,month:12,day:28,hour:14,minute:19,second:3)
        let now=calendar.date(from:date)!
        let event=calendar.date(bySettingHour:15,minute:14,second:0,of:now)!
        return GapPlan(at:now,events:[CampusEvent(id:"example",title:"",kind:.meeting,start:event,end:event+60)])
    }()
    var body:some View {
        let plan=Self.example
        let minutes=plan.minutes(25)
        let title=orbitText("\(plan.fullMinutes) dk boş","\(plan.fullMinutes) min free")
        let edge=plan.fraction(plan.now+Double(minutes*60))
        ZStack(alignment:.topLeading) {
            colors.card
            HStack(spacing:6) {
                Text(title).font(.system(size:title.count>14 ? 19:22,weight:.semibold)).tracking(-0.35)
                    .lineLimit(1).minimumScaleFactor(0.77).layoutPriority(1)
                Spacer(minLength:0)
                if let slot=plan.slot {
                    let format=OrbitFormat.current
                    Text(plan.needsNowLabel ? orbitText("Şimdi","Now")+" – "+format.time(slot.end):format.range(slot.start,slot.end))
                        .font(.system(size:13.4,weight:.semibold)).tracking(-0.25)
                        .lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.trailing)
                        .foregroundStyle(colors.sub)
                }
                Image(systemName:"calendar").font(.system(size:15,weight:.medium))
                    .padding(.horizontal,7).frame(minWidth:32,minHeight:32).foregroundStyle(colors.ink)
            }.frame(width:281,height:34).position(x:163.5,y:32)
            GapAxis(plan:plan,colors:colors,start:plan.now,edge:edge,spans:[],position:plan.now,
                    finished:false,ready:true,mode:.still,active:false,catalogPulse:pulse)
                .position(x:160,y:76)
            HStack(spacing:8) {
                HStack(spacing:0) {
                    Image(systemName:"minus").font(.system(size:13,weight:.medium)).frame(width:GapTopicPill.step)
                    Text(OrbitFormat.current.minutes(minutes)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth:.infinity)
                    Image(systemName:"plus").font(.system(size:13,weight:.medium)).frame(width:GapTopicPill.step)
                }.font(.system(size:15,weight:.medium)).monospacedDigit()
                    .frame(width:GapTopicPill.stepper,height:36).background(colors.step,in:Capsule())
                GapTopicPill(topic:"CS 310",slot:1,colors:colors)
                HStack(spacing:7) {
                    Image(systemName:"play.fill").font(.system(size:13,weight:.semibold))
                    Text(orbitText("Başlat","Start")).font(.system(size:15,weight:.semibold))
                }.frame(width:GapTopicPill.start,height:36).foregroundStyle(colors.onInk).background(colors.ink,in:Capsule())
            }.frame(width:280,height:36).position(x:160,y:131)
        }.frame(width:320,height:168).foregroundStyle(colors.text)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}


/// What the time is for. Empty is a full answer too, so it only invites.
struct GapTopicPill:View {
    /// The row beneath the hours. The name takes what the other two leave.
    static let stepper:CGFloat=110,step:CGFloat=27,start:CGFloat=84
    let topic:String?
    let slot:Int?
    let colors:GapPalette
    var body:some View {
        HStack(spacing:5) {
            if topic != nil {StudyDot(slot:slot)}
            else {Image(systemName:"tag").font(.system(size:11,weight:.bold))}
            Text(topic ?? orbitText("Konu","Topic")).lineLimit(1).minimumScaleFactor(0.84).truncationMode(.tail)
        }.font(.system(size:13,weight:.semibold)).foregroundStyle(topic == nil ? colors.sub:colors.text)
            .padding(.horizontal,8).frame(maxWidth:.infinity).frame(height:36)
            .background(topic == nil ? Color.clear:colors.step,in:Capsule())
            .overlay(Capsule().strokeBorder(topic == nil ? colors.ruler.opacity(0.7):.clear,style:.init(lineWidth:1,dash:[4,3])))
            .contentShape(Capsule())
    }
}

private struct GapButtonStyle:ButtonStyle {
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7:1)
    }
}

struct InkGapFace:View {
    @ObservedObject var tile:Tile
    @ObservedObject var desk:Desktop
    let plan:GapPlan
    let now:Date
    let minutes:Int
    let reference:Date
    let visible:Bool
    let refresh:() -> Void
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    private var reduced:Bool {
        #if ORBIT_INK_QA
        systemReduced || GapDrawProbe.reduceMotion
        #else
        systemReduced
        #endif
    }
    @State private var plans=false
    @State private var dragging:Double?
    @State private var dragStart:Double?
    @FocusState private var handleFocus:Bool
    @State private var keyboardFocus=false
    @State var input=""
    @State var typing=false
    @State private var changed=false
    @State private var decision:GapEndRequest?
    @State var inspecting=false
    @State var naming=false
    @State var topicInput=""
    /// Return has just named the time. Return again starts it.
    @State var armed=false
    /// The strip shows the tasks that fit instead of the ribbon.
    @State var picking=false
    /// Moved by the arrow keys only. The pointer needs no mark.
    @State private var marked:UUID?
    @FocusState private var pickFocus:Bool
    @FocusState private var topicFocus:Bool
    @State private var lastStart:Date?
    @FocusState private var numberFocus:Bool
    @FocusState private var primaryFocus:Bool
    /// The way to the question before the end, and the way out of it.
    private enum Ending:Hashable {case end,cancel}
    @FocusState private var ending:Ending?

    static func sample(active:Bool) -> GapCatalogArtwork {GapCatalogArtwork()}

    private var colors:GapPalette {GapPalette(dark:true)}
    private var ready:Bool {tile.timer.phase == .ready}
    private var finished:Bool {tile.timer.ringing || tile.timer.phase == .finished}
    private var ringing:Bool {tile.timer.ringing && tile.timer.tone != .silent}
    private var conflict:GapConflict? {
        guard desk.saveIssue==nil,decision==nil else {return nil}
        guard ready || tile.timer.paused else {return nil}
        return desk.gapBlocker(tile,at:now)
    }
    private var changeNotice:Bool {
        changed || (tile.timer.paused && desk.needsGapReview(tile,at:now) && decision==nil)
    }
    private var unavailable:Bool {plan.source == .unavailable || plan.source == .loading}
    private var entry:FocusEntry? {desk.focus.gapEntry(tile)}
    private var outcome:GapOutcome? {
        guard finished,let entry else {return nil}
        return GapOutcome(entry:entry,run:tile.gapRun)
    }
    private var details:[String] {
        guard let outcome,outcome.early else {return []}
        return outcome.details(twelveHour:twelveHour)
    }
    private var left:TimeInterval {tile.timer.remaining(at:now)}
    private var fit:Int? {
        guard tile.timer.paused,!changeNotice,decision==nil else {return nil}
        if case .shorter(let value)=plan.resume(left) {return value}
        return nil
    }
    private var typed:Int? {
        guard typing,!input.isEmpty,input.allSatisfy({$0.isASCII && $0.isNumber}),let n=Int(input),
              n>=GapPlan.shortest,n<=plan.capacity else {return nil}
        return n
    }
    private var chosen:Int {dragging.map{Int($0.rounded())} ?? typed ?? minutes}
    private var start:Date? {
        if ready {return plan.slot?.start}
        return tile.gapRun?.started ?? entry?.spans.first?.start ?? reference
    }
    private var end:Date? {
        if ready {return start.map{$0+Double(chosen*60)}}
        if finished {return entry?.spans.last?.end ?? now}
        return now+(fit.map{Double($0*60)} ?? left)
    }
    /// An old calendar file can miss a plan, so the free time is in doubt.
    /// A finished session no longer depends on it.
    private var oldCopy:String? {
        guard !finished,!unavailable,let found=desk.gapCopy(for:tile,at:now) else {return nil}
        return found.copy.text(at:now,failed:found.card.campus.failedCopy==found.copy.source)
    }
    private var conflictDuringRun:Bool {
        guard tile.timer.running,let end else {return false}
        return plan.limits.end.map{$0<end} ?? false
    }
    private var rush:Bool {
        if let original=tile.gapRun?.originalLeave,let revised=plan.limits.departure,revised<original {return true}
        return conflictDuringRun
    }
    private var warning:Bool {
        unavailable || changeNotice || rush || fit != nil || tile.gapRun?.departureLost==true
    }
    private var topic:String? {tile.gapTopic(at:now)}
    private var tasks:[GapTask] {desk.gapTasks(for:tile,plan:plan)}
    private func slot(_ topic:String?)->Int? {desk.focus.palette().preview(topic,at:now)}
    /// A session with several topics is edited in the history, part by part.
    private var nameable:Bool {
        // A save in the background must not take the field away while a person types.
        if finished {return desk.saveIssue==nil && !tile.timer.ringing && entry?.hasTopicHistory==false}
        return decision==nil && (tile.timer.running || tile.timer.paused)
    }
    private var twelveHour:Bool {OrbitFormat.current.usesTwelveHour(tile.options["12h"])}
    private func time(_ date:Date)->String {OrbitFormat.current.time(date,twelveHour:twelveHour)}
    private func range(_ start:Date,_ end:Date)->String {OrbitFormat.current.range(start,end,twelveHour:twelveHour)}
    private var title:String {
        if finished {
            return outcome?.title ?? orbitText("Tur bitti","Session complete")
        }
        if tile.timer.paused {return orbitText("Duraklatıldı","Paused")}
        if tile.timer.running {
            if let topic {return topic}
            let total=Int((tile.gapRun?.target ?? Double(tile.timer.activeDuration))/60)
            return orbitText("\(total) dk odak","\(total) min focus")
        }
        if let slot=plan.slot,plan.source == .agenda || plan.limits.departure != nil {
            if slot.start>now {return OrbitFormat.current.free(slot.start,twelveHour:twelveHour)}
            return orbitText("\(plan.fullMinutes) dk boş","\(plan.fullMinutes) min free")
        }
        return InkDesign.gap.name
    }
    private var intervalDescription:String {
        if !details.isEmpty {return details.joined(separator:", ")}
        guard ready,let slot=plan.slot,plan.source == .agenda || plan.limits.departure != nil else {return title}
        let a=OrbitFormat.current.time(slot.start,twelveHour:twelveHour,seconds:true)
        let b=OrbitFormat.current.time(slot.end,twelveHour:twelveHour,seconds:true)
        let value=plan.fullMinutes
        return a+" – "+b+" · "+orbitText("\(value) tam dakika kullanılabilir","\(value) full minutes available")
    }
    private var status:String {
        if desk.saveIssue != nil {return orbitText("Kaydedilemedi","Couldn’t save")}
        if finished {
            if let outcome,outcome.early {return outcome.goalLabel}
            return end.map(time) ?? ""
        }
        if decision != nil {return orbitText("Kalan ","Left ")+tile.timer.display(at:now)}
        if changeNotice {return orbitText("Aralık değişti","Window changed")}
        if tile.gapRun?.departureLost==true {return orbitText("Çıkış doğrulanamıyor","Departure unavailable")}
        if let fit {return orbitText("\(fit) dk sığıyor","\(fit) min fit")}
        if let leave=plan.limits.departure,plan.limits.reasons.first == .departure || rush {
            let stamp=time(leave)
            if let old=tile.gapRun?.originalLeave,leave<old {
                return orbitText("Çıkış erkene alındı","Earlier departure")+" · "+stamp
            }
            if let old=tile.gapRun?.originalLeave,leave>old {
                return orbitText("Çıkış değişti","Later departure")+" · "+stamp
            }
            return orbitText("Çıkış ","Leave ")+stamp
        }
        if conflictDuringRun {return orbitText("Aralık değişti","Window changed")}
        if plan.source == .loading {return orbitText("Takvim okunuyor…","Reading calendar…")}
        if let missed=plan.missed {return CampusPlan.Window.tooLate(time(missed))}
        if plan.source == .unavailable {return orbitText("Planı düzenle","Edit plans")}
        if ready,dragging != nil || typed != nil,let end {
            return OrbitFormat.current.until(end,twelveHour:twelveHour)
        }
        if ready && plan.source == .free {return ""}
        if ready,let slot=plan.slot {
            if slot.start>now && plan.needsNowLabel {
                return OrbitFormat.current.until(slot.end,twelveHour:twelveHour)
            }
            if plan.needsNowLabel {return orbitText("Şimdi","Now")+" – "+time(slot.end)}
            return range(slot.start,slot.end)
        }
        if ready {return orbitText("4 saatte yer yok","No slot in 4 hr")}
        guard let end else {return ""}
        return OrbitFormat.current.until(end,twelveHour:twelveHour)
    }

    var body:some View {
        ZStack(alignment:.topLeading) {
            colors.card
            if let counter=conflict {
                GapCounterStrip(counter:counter,now:now,colors:colors,visible:visible,reduced:reduced,twelveHour:twelveHour)
                    .position(x:160,y:46)
                GapHourRow(origin:CounterTimeline(counter,now:now).origin,colors:colors,twelveHour:twelveHour)
                    .position(x:160,y:96)
                HStack(spacing:8) {
                    minor(orbitText("Duraklat","Pause"),width:141) {
                        guard visible else {return}
                        _=desk.pauseFromGap(tile,matching:counter)
                        refresh()
                    }
                    visit(counter)
                }.frame(width:280,height:36).position(x:160,y:131)
            } else {
                header.frame(width:281,height:34).position(x:163.5,y:32)
                track.position(x:160,y:76)
                controls.frame(width:280,height:36).position(x:160,y:131)
                .keyframeAnimator(initialValue:1.0,trigger:reduced ? 0:ready ? 1:tile.timer.paused ? 2:finished ? 3:4) { view,opacity in
                    view.opacity(opacity)
                } keyframes:{_ in
                    MoveKeyframe(0.74)
                    CubicKeyframe(1,duration:0.18)
                }
            }
        }.frame(width:320,height:168)
            .foregroundStyle(colors.text).buttonStyle(GapButtonStyle())
            .clipShape(RoundedRectangle(cornerRadius:WidgetSize.radius,style:.continuous))
            .accessibilityElement(children:.contain)
            .accessibilityLabel(InkDesign.gap.name)
            .onReceive(NotificationCenter.default.publisher(for:.inkFocusControl)) {note in
                guard visible,!tile.isPreview,let target=note.object as? Tile,target === tile else {return}
                primaryFocus=true
            }
            .onChange(of:conflict?.card) { _,value in
                guard value != nil else {return}
                typing=false;dragging=nil;dragStart=nil;handleFocus=false;keyboardFocus=false
                inspecting=false;plans=false;changed=false;naming=false;armed=false;picking=false
            }
            .onChange(of:tile.timer.phase) { _,_ in
                if !ready {typing=false;dragging=nil;dragStart=nil;handleFocus=false;keyboardFocus=false}
                naming=false;armed=false;picking=false
                if !tile.timer.paused {decision=nil}
                if finished {changed=false}
            }
            // The last minute passed or the task was finished elsewhere.
            .onChange(of:picking && tasks.isEmpty) {_,gone in if gone {picking=false}}
            .onChange(of:tile.options["interrupted"]) { _,value in
                if value=="1" {decision=nil;plans=false}
            }
            .onKeyPress(.escape) {
                if naming {naming=false;return .handled}
                if picking {picking=false;return .handled}
                if typing {typing=false;numberFocus=false;return .handled}
                if let decision {cancel(decision);return .handled}
                return .ignored
            }
    }

    /// Shorter ways to say the free time, from the longest to the shortest.
    private var brief:[String]? {
        guard ready,plan.source != .free,let slot=plan.slot else {return nil}
        return [OrbitFormat.current.until(slot.end,twelveHour:twelveHour),time(slot.end)]
    }
    private var header:some View {
        // During a session the end has its place and a long name gives way.
        let shares=nameable,copy=oldCopy
        let note=Group {
            if let brief {
                // Next to a long free time only the end of it still fits on the line.
                ViewThatFits(in:.horizontal) {
                    ForEach([status]+brief,id:\.self) {Text($0).lineLimit(1).fixedSize()}
                }
            } else {
                Text(status).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.trailing)
            }
        }.font(.system(size:13.4,weight:.semibold)).tracking(-0.25)
            .foregroundStyle(warning ? colors.warning:colors.sub)
        return HStack(spacing:6) {
            if tile.timer.running,topic != nil {StudyDot(slot:slot(topic),size:10)}
            let heading=Text(title)
                .font(.system(size:title.count>14 ? 19:22,weight:.semibold)).tracking(-0.35)
                .lineLimit(1).minimumScaleFactor(0.77)
            if tasks.isEmpty {
                heading.layoutPriority(shares ? 0:1)
                    .accessibilityHint(intervalDescription).help(intervalDescription)
            } else {
                // The free time itself opens what fits into it.
                let label=orbitText("Sığan görevler","Tasks that fit")
                Button {if picking {picking=false} else {pick()}} label:{
                    HStack(spacing:4) {
                        heading
                        Image(systemName:"checklist").font(.system(size:13,weight:.semibold)).foregroundStyle(colors.ink)
                    }.frame(minHeight:32).contentShape(Rectangle())
                }.layoutPriority(1)
                    .accessibilityLabel(title+", "+label).accessibilityHint(intervalDescription)
                    .accessibilityAddTraits(picking ? .isSelected:[]).help(label+" · "+intervalDescription)
            }
            Spacer(minLength:0)
            if !status.isEmpty {
                if shares {Snug(limit:100) {note}.layoutPriority(1)} else {note}
            }
            if nameable {
                Button {if naming {naming=false} else {name()}} label:{
                    Image(systemName:topic == nil ? "tag":"tag.fill").font(.system(size:14,weight:.medium))
                        .frame(width:28,height:32).foregroundStyle(topic == nil ? colors.ink:StudyTopicInk.color(slot(topic))).contentShape(Rectangle())
                }.accessibilityLabel(topicHint).help(topicHint)
            }
            let plansLabel=orbitText("Plan ekle","Add plans")
            Button {plans.toggle()} label:{
                HStack(spacing:6) {
                    calendarIcon(marked:copy != nil)
                    if ready && status.isEmpty {Text(plansLabel).font(.system(size:13,weight:.semibold))}
                }.padding(.horizontal,7).frame(minWidth:32,minHeight:32)
                    .foregroundStyle(colors.ink).contentShape(Rectangle())
            }.accessibilityLabel(ready && status.isEmpty ? plansLabel:orbitText("Planım","My plans"))
                .accessibilityValue(copy ?? "").help(copy ?? "")
                .popover(isPresented:$plans) {
                    InkGapSettings(tile:tile,close:{plans=false;refresh()})
                }
        }
    }

    /// The mark lies over the icon, so the row keeps its widths.
    private func calendarIcon(marked:Bool)->some View {
        Image(systemName:"calendar").font(.system(size:15,weight:.medium)).overlay(alignment:.topTrailing) {
            if marked {
                Image(systemName:"exclamationmark.triangle.fill").font(.system(size:9,weight:.bold))
                    .foregroundStyle(colors.warning).padding(1).background(colors.card,in:Circle())
                    .offset(x:6,y:-4).accessibilityHidden(true)
            }
        }
    }

    private var motion:GapRibbon.Mode {
        if reduced {return .still}
        if !visible || start==nil {return .hidden}
        if finished {return .finished}
        if tile.timer.paused {return .paused}
        return .playing
    }
    private var track:some View {
        let spans=entry?.spans ?? []
        let selection=outcome?.selectedEnd ?? end
        let edge=dragging.map{(start.map(plan.fraction) ?? 0)+$0/GapPlan.horizonMinutes} ?? selection.map(plan.fraction) ?? 0
        let offers=picking ? self.tasks:[]
        return ZStack(alignment:.top) {
            GapAxis(plan:plan,colors:colors,start:start,edge:edge,spans:spans,
                    position:finished ? (end ?? now):now,finished:finished,
                    ready:ready,mode:motion,active:keyboardFocus && handleFocus,
                    dragging:dragging != nil,early:outcome?.early==true,detail:details,twelveHour:twelveHour)
                .contentShape(Rectangle()).onTapGesture {inspecting.toggle()}
            if ready,!typing,!naming,offers.isEmpty,!inspecting,start != nil,plan.capacity>=GapPlan.shortest {
                Color.clear.frame(width:32,height:32)
                    // The ribbon draws its own circular focus indicator at the end marker.
                    .contentShape(Rectangle()).focusable().focusEffectDisabled().focused($handleFocus)
                    .accessibilityLabel(orbitText("Süre","Duration")).accessibilityValue(OrbitFormat.current.minutes(chosen))
                    .accessibilityAdjustableAction { direction in
                        choose(chosen+(direction == .increment ? 1:-1))
                    }
                    .onChange(of:handleFocus) {_,focus in
                        // A default first responder is not keyboard navigation.
                        let event=NSApp?.currentEvent
                        keyboardFocus=focus && event?.type == .keyDown && event?.keyCode==48
                    }
                    .onKeyPress(.leftArrow) {keyboardFocus=true;choose(chosen-1);return .handled}
                    .onKeyPress(.rightArrow) {keyboardFocus=true;choose(chosen+1);return .handled}
                    .highPriorityGesture(DragGesture(minimumDistance:0,coordinateSpace:.named("gapStrip"))
                        .onChanged { value in
                            keyboardFocus=false
                            if dragStart==nil {dragStart=Double(chosen)}
                            let minute=(dragStart ?? Double(chosen))+OrbitGapRibbon.minutes(forTranslation:value.translation.width)
                            dragging=max(Double(GapPlan.shortest),min(Double(plan.capacity),minute))
                        }.onEnded { _ in
                            let value=chosen
                            dragging=nil
                            dragStart=nil
                            handleFocus=false
                            keyboardFocus=false
                            choose(value)
                        })
                    .background {if visible {Color.clear.widgetInput()}}
                    .position(x:OrbitGapRibbon.trackWidth*edge,y:22)
            }
            if naming {
                // The ruler ends at both sides and must not look out behind the names.
                recent.frame(width:280,height:39).background(colors.card.padding(.horizontal,-8).padding(.top,-6))
            } else if !offers.isEmpty {
                fitting(offers).frame(width:280,height:39).background(colors.card.padding(.horizontal,-8).padding(.top,-6))
            } else if typing {
                HStack(spacing:5) {
                    ForEach(GapPlan.presets.filter{$0<=plan.capacity},id:\.self) { value in
                        Button { choose(value) } label: {
                            Text(verbatim:String(value))
                                .font(.system(size:14,weight:.semibold)).monospacedDigit()
                                .frame(maxWidth:.infinity,minHeight:36)
                                .background(value == chosen ? colors.step:Color.clear,in:RoundedRectangle(cornerRadius:11))
                                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(value == chosen ? colors.ink:colors.ruler))
                                .contentShape(Rectangle())
                        }.accessibilityLabel(OrbitFormat.current.minutes(value))
                            .help(OrbitFormat.current.minutes(value))
                    }
                }.frame(width:280,height:39).background(colors.card.padding(.horizontal,-8).padding(.top,-6))
            } else if inspecting,!details.isEmpty {
                ScrollView {
                    Button {inspecting=false} label:{
                        VStack(spacing:2) {
                            ForEach(details.indices,id:\.self) {i in
                                Text(details[i]).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }.font(.system(size:12,weight:.semibold))
                            .frame(width:276).frame(minHeight:39).contentShape(Rectangle())
                    }
                }.frame(width:280,height:39).background(colors.card).widgetInput(scrollOnly:true)
            } else if inspecting,let start,let end {
                Button {inspecting=false} label:{
                    VStack(spacing:1) {
                        Text(range(start,end)).monospacedDigit()
                        Text(reason).foregroundStyle(colors.sub).lineLimit(1).minimumScaleFactor(0.75)
                    }.font(.system(size:13,weight:.semibold))
                    .frame(width:280,height:39).background(colors.card)
                }
            }
        }.frame(width:280,height:56).coordinateSpace(name:"gapStrip")
    }

    private var reason:String {
        var names=[String]()
        if plan.limits.reasons.contains(.departure) {names.append(orbitText("Çıkış","Departure"))}
        if plan.limits.reasons.contains(.calendar) {names.append(orbitText("Takvim","Calendar"))}
        if names.isEmpty {names.append(OrbitFormat.current.minutes(chosen))}
        if let oldCopy {names.append(oldCopy)}
        return names.joined(separator:" · ")
    }

    @ViewBuilder private var controls:some View {
        HStack(spacing:8) {
            if ringing {
                caption(orbitText("Süre doldu","Time’s up"))
                primary(orbitText("Sustur","Silence")) {tile.acknowledge()}
            } else if let issue=desk.saveIssue,ready || finished {
                caption(orbitText("Kaydedilemedi","Couldn’t save"))
                if issue.canRetry {
                    primary(orbitText("Tekrar dene","Retry"),enabled:!desk.retryingSave) {desk.retrySave()}
                }
            } else if let decision {
                minor(orbitText("Vazgeç","Cancel"),width:70) {cancel(decision)}
                    .keyboardShortcut(.cancelAction).focused($ending,equals:.cancel)
                primary(GapOutcome.confirm(decision.elapsed)) {
                    _=desk.confirmEndGap(tile,request:decision)
                    self.decision=nil
                    refresh()
                }.keyboardShortcut(.defaultAction)
            } else if naming,ready || nameable {
                nameRow
            } else if finished {
                if outcome?.early==true {
                    if desk.gapSaveSettled {caption(orbitText("Kaydedildi","Saved"))}
                    else {Spacer(minLength:0)}
                } else if let start,let end {
                    caption(range(start,end))
                } else {Spacer(minLength:0)}
                primary(orbitText("Yeni aralık","Find time"),enabled:outcome?.early != true || desk.gapSaveSettled) {
                    if tile.timer.ringing {tile.acknowledge()}
                    _=desk.resetGap(tile)
                    changed=false
                    inspecting=false
                    refresh()
                }.accessibilityLabel(orbitText("Yeni aralık","Find the next free slot"))
            } else if ready {
                if plan.slot==nil || unavailable {
                    Spacer(minLength:0)
                    primary(orbitText("Planı düzenle","Edit plans")) {plans=true}
                } else {
                    duration
                    Button {name()} label:{GapTopicPill(topic:topic,slot:slot(topic),colors:colors)}
                        .accessibilityLabel(topicHint).help(topic ?? topicHint)
                    primary(orbitText("Başlat","Start"),icon:"play.fill",width:GapTopicPill.start,
                            enabled:plan.canStart(chosen) && (!typing || typed != nil)) {
                        let selected=chosen
                        if let typed {choose(typed)}
                        let ok=desk.startGap(tile,minutes:selected,at:desk.focus.now(),expected:plan)
                        if ok {lastStart = .now}
                        changed = !ok
                        inspecting=false
                        refresh()
                    }.keyboardShortcut(armed && !typing ? .defaultAction:nil)
                        .accessibilityHint([topic,OrbitFormat.current.minutes(chosen)].compactMap(\.self).joined(separator:", "))
                }
            } else {
                Text(tile.timer.display(at:now)).monospacedDigit().font(.system(size:24,weight:.semibold))
                    .tracking(-1.05).lineLimit(1).minimumScaleFactor(0.79).frame(width:76)
                minor(rush ? orbitText("Şimdi bitir","End now"):orbitText("Bitir","End")) {
                    decision=desk.beginEndingGap(tile)
                    refresh()
                }.focused($ending,equals:.end)
                if tile.timer.running {
                    primary(orbitText("Duraklat","Pause"),icon:"pause.fill") {
                        guard lastStart.map({Date().timeIntervalSince($0)>0.24}) ?? true else {return}
                        _=desk.pauseGap(tile)
                        refresh()
                    }
                } else if changeNotice {
                    primary(orbitText("Kontrol et","Check again")) {
                        changed = !desk.reassessGap(tile,at:desk.focus.now())
                        refresh()
                    }.accessibilityLabel(orbitText("Uygun süreyi yeniden kontrol et","Check available time again"))
                } else if let fit {
                    primary(orbitText("\(fit) dk sürdür","Resume \(fit) min"),enabled:desk.saveIssue==nil) {resume(fit)}
                } else {
                    primary(orbitText("Sürdür","Resume"),icon:"play.fill",
                            enabled:desk.saveIssue==nil && plan.resume(left) == .all) {resume(nil)}
                }
            }
        }.keyboardPass($ending,when:decision==nil) {$0 == .end && decision != nil ? .cancel:$0 == .cancel && decision==nil ? .end:nil}
    }
    private func visit(_ blocker:GapConflict)->some View {
        primary(blocker.action,link:true) {
            guard visible,let target=desk.gapDestination(from:tile,matching:blocker) else {refresh();return}
            desk.revealInkFocus(target)
            refresh()
        }.help(blocker.hint).accessibilityHint(blocker.hint)
    }
    private func cancel(_ request:GapEndRequest) {
        changed = !desk.cancelEndGap(tile,request:request)
        decision=nil
        refresh()
    }
    private func resume(_ accepted:Int?) {
        changed = !desk.resumeGap(tile,acceptingMinutes:accepted,at:desk.focus.now())
        refresh()
    }
    private func choose(_ value:Int) {
        guard (GapPlan.shortest...GapPlan.longest).contains(value),value<=plan.capacity else {return}
        tile.options["gapMinutes"]=String(value)
        numberFocus=false
        typing=false
        changed=false
        refresh()
    }
    private var topicHint:String {
        topic.map{orbitText("Konu: ","Topic: ")+$0} ?? orbitText("Ne için çalıştığını yaz","Say what this time is for")
    }
    private func name() {
        if let typed {choose(typed)}
        topicInput=topic ?? ""
        typing=false;inspecting=false;plans=false;armed=false;picking=false
        naming=true
    }
    private func pick() {
        if let typed {choose(typed)}
        typing=false;inspecting=false;plans=false;armed=false;naming=false
        // Opened from the keyboard, the first task waits for Return.
        marked=NSApp?.currentEvent?.type == .keyDown ? tasks.first?.id:nil
        picking=true
    }
    /// Topic and time change in the row below. Start stays a step of its own.
    private func take(_ id:UUID) {
        guard desk.chooseGapTask(tile,id,at:desk.focus.now()) else {refresh();return}
        picking=false;changed=false;armed=true
        DispatchQueue.main.async {primaryFocus=true}
        refresh()
    }
    private func mark(_ step:Int,in rows:[GapTask]) {
        let place=rows.firstIndex{$0.id==marked}.map{$0+step} ?? (step>0 ? 0:rows.count-1)
        marked=rows[min(rows.count-1,max(0,place))].id
    }
    private func fitting(_ rows:[GapTask])->some View {
        ScrollViewReader {place in
            StudyChipRow {
                ForEach(rows) { task in
                    Button {take(task.id)} label:{
                        HStack(spacing:5) {
                            StudyDot(slot:slot(StudyTopic.named(task.topic)))
                            Snug(limit:112) {Text(verbatim:task.title).lineLimit(1).truncationMode(.tail)}
                            Text(task.time).monospacedDigit().foregroundStyle(colors.sub)
                        }.font(.system(size:13,weight:.semibold)).fixedSize()
                            .foregroundStyle(colors.text).padding(.horizontal,11).frame(height:34).background(colors.step,in:Capsule())
                            .overlay(Capsule().strokeBorder(marked==task.id ? colors.ink:.clear,lineWidth:2)).contentShape(Capsule())
                    }.accessibilityLabel(task.spoken).help(task.spoken)
                }
            }.onChange(of:marked) {_,id in if let id {place.scrollTo(id)}}
        }.background {
            Color.clear.focusable().focusEffectDisabled().focused($pickFocus)
                .onKeyPress(.leftArrow) {mark(-1,in:rows);return .handled}
                .onKeyPress(.rightArrow) {mark(1,in:rows);return .handled}
                .onKeyPress(keys:[.return,.space]) {_ in
                    guard let marked,rows.contains(where:{$0.id==marked}) else {return .ignored}
                    take(marked)
                    return .handled
                }
                .onAppear {pickFocus=true}.allowsHitTesting(false).accessibilityHidden(true)
        }
    }
    private func apply(_ text:String) {
        _=desk.setGapTopic(tile,text)
        naming=false
        if ready {
            armed=true
            DispatchQueue.main.async {primaryFocus=true}
        }
        refresh()
    }
    /// Topics that were studied lately, one tap away.
    private var recent:some View {
        let names=StudyTopic.suggestions(desk.focus.recentTopics(),typed:topicInput,current:topic)
        let typed=StudyTopic.named(topicInput),fresh=typed != nil && StudyTopic.id(typed) != StudyTopic.id(topic)
        return Group {
            if names.isEmpty,fresh {
                // A second spelling of a course is visible before it is saved.
                Text(orbitText("Yeni konu, kendi rengini alır.","A new topic gets its own color."))
            } else if names.isEmpty,topic == nil {
                Text(orbitText("Ders, proje ya da istediğin bir ad. Boş bırakabilirsin.","A course, a project or any name. You can leave it empty."))
            } else {
                StudyChipRow {
                    if topic != nil,!fresh {chip(nil)}
                    ForEach(names,id:\.self) {chip($0)}
                }
            }
        }.font(.system(size:12.5,weight:.medium)).foregroundStyle(colors.sub).lineLimit(2).multilineTextAlignment(.center)
    }
    private func chip(_ name:String?)->some View {
        Button {apply(name ?? "")} label:{
            HStack(spacing:5) {
                if let name {
                    StudyDot(slot:slot(name))
                    Snug(limit:112) {Text(name).lineLimit(1).truncationMode(.tail)}
                } else {
                    Image(systemName:"xmark").font(.system(size:10,weight:.bold))
                    Text(orbitText("Konusuz","No topic"))
                }
            }.font(.system(size:13,weight:.semibold)).fixedSize()
                .foregroundStyle(colors.text).padding(.horizontal,11).frame(height:34).background(colors.step,in:Capsule()).contentShape(Capsule())
        }
    }
    @ViewBuilder private var nameRow:some View {
        HStack(spacing:7) {
            StudyDot(slot:slot(StudyTopic.named(topicInput)),size:9)
            TextField("",text:$topicInput,prompt:Text("CS 301").foregroundStyle(colors.ruler))
                .focused($topicFocus).widgetInput().textFieldStyle(.plain).font(.system(size:15,weight:.medium))
                .onAppear {topicFocus=true}
                .onSubmit {apply(topicInput)}
                .onExitCommand {naming=false}
                .onChange(of:topicInput) {_,text in if text.count>72 {topicInput=String(text.prefix(72))}}
                .accessibilityLabel(orbitText("Konu","Topic"))
        }.padding(.horizontal,13).frame(maxWidth:.infinity).frame(height:36).background(colors.step,in:Capsule())
        primary(orbitText("Tamam","Done"),width:GapTopicPill.start) {apply(topicInput)}
    }

    private var duration:some View {
        HStack(spacing:0) {
            adjust(-1)
            if typing {
                TextField("",text:$input)
                    .focused($numberFocus).widgetInput().textFieldStyle(.plain).multilineTextAlignment(.center)
                    .onAppear {numberFocus=true}
                    .onSubmit {if let typed {choose(typed)}}
                    .onExitCommand {typing=false}
                    .onChange(of:numberFocus) {_,focus in if !focus {typing=false}}
                    .accessibilityLabel(orbitText("Süre","Duration"))
                    .foregroundStyle(typed==nil ? colors.warning:colors.text).frame(width:GapTopicPill.stepper-2*GapTopicPill.step)
            } else {
                Button(OrbitFormat.current.minutes(chosen)) {input=String(minutes);picking=false;typing=true}
                    .lineLimit(1).minimumScaleFactor(0.8).frame(width:GapTopicPill.stepper-2*GapTopicPill.step,height:36)
            }
            adjust(1)
        }.font(.system(size:15,weight:.medium)).monospacedDigit()
            .frame(width:GapTopicPill.stepper,height:36).background(colors.step,in:Capsule())
    }
    private func adjust(_ step:Int) -> some View {
        let enabled=(GapPlan.shortest...GapPlan.longest).contains(chosen+step) && chosen+step<=plan.capacity
        return Button {choose(chosen+step)} label:{
            Image(systemName:step<0 ? "minus":"plus").font(.system(size:13,weight:.medium))
                .frame(width:GapTopicPill.step,height:36).contentShape(Rectangle())
                .foregroundStyle(enabled ? colors.text:colors.ruler)
        }.keyboardRest(!enabled,dim:1).accessibilityLabel(step<0 ? orbitText("Bir dakika azalt","Decrease by one minute"):orbitText("Bir dakika artır","Increase by one minute"))
    }

    private func primary(_ text:String,icon:String?=nil,link:Bool=false,width:CGFloat=119,enabled:Bool=true,action:@escaping ()->Void) -> some View {
        HStack(spacing:0) {
            if width==119 {Spacer(minLength:0)}
            Button {
                let held=primaryFocus
                action()
                // Its answer often puts the next step in this place, as another button.
                if held {DispatchQueue.main.async {primaryFocus=true}}
            } label:{
                HStack(spacing:link ? 4:7) {
                    if let icon {Image(systemName:icon).font(.system(size:13,weight:.semibold))}
                    Text(text).font(.system(size:text.count>13 || (link && text.count>10) ? 13:15,weight:.semibold))
                        .lineLimit(link ? 1:2).minimumScaleFactor(0.84).multilineTextAlignment(.center)
                    if link {Image(systemName:"arrow.up.right").font(.system(size:12,weight:.bold)).accessibilityHidden(true)}
                }.padding(.horizontal,7).frame(width:width,height:36)
                .foregroundStyle(enabled ? colors.onInk:colors.sub)
                .background(enabled ? colors.ink:colors.step,in:Capsule()).contentShape(Capsule())
            }.disabled(!enabled).focused($primaryFocus)
        }
    }
    private func minor(_ text:String,width:CGFloat?=nil,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Text(text).font(.system(size:13,weight:.semibold)).lineLimit(2)
                .minimumScaleFactor(0.86).multilineTextAlignment(.center)
                .padding(.horizontal,4).frame(width:width ?? (text.count>8 ? 62:50),height:36)
                .background(colors.step,in:Capsule()).contentShape(Capsule())
        }
    }
    private func caption(_ text:String) -> some View {
        Text(text).font(.system(size:14,weight:.medium)).lineLimit(2).minimumScaleFactor(0.86)
            .frame(maxWidth:.infinity,alignment:.leading)
    }
}
