import SwiftUI

struct GapPalette {
    let dark:Bool
    var card:Color { .rgb(dark ? CardLook.ground:0xfcfdfd) }
    var text:Color { .rgb(dark ? CardLook.text:0x151920) }
    var sub:Color { .rgb(dark ? CardLook.quiet:0x4d5869) }
    var ink:Color { .rgb(dark ? CardLook.accent:0x096b58) }
    var onInk:Color { .rgb(dark ? CardLook.onAccent:0xffffff) }
    var bar:Color { .rgb(dark ? CardLook.active:0xdfe4ea) }
    var ruler:Color { .rgb(dark ? CardLook.faint:0x627086) }
    var warning:Color { .rgb(dark ? CardLook.caution:0x8e4000) }
    var step:Color { .rgb(dark ? CardLook.raised:0xecf0f4) }
}

/// Nova always reserves the same 16 points for the hours that it looks ahead.
/// Use absolute increments so the labels also follow daylight-saving changes.
struct GapHourRow:View {
    let origin:Date
    let colors:GapPalette
    let twelveHour:Bool?
    /// The moment under the needle. Its hour is brighter when the needle stands on it.
    var chosen:Date? = nil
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
                let offset=OrbitGapRibbon.offsets[i]
                let here=chosen.map {abs($0.timeIntervalSince(origin)-offset)<60} ?? false
                // The AM/PM suffix may appear twice when crossing noon or midnight.
                let period=ticks[i].contains(" ")
                let edge=i==0 || i==ticks.count-1
                let x=OrbitGapRibbon.x(offset)
                Text(verbatim:ticks[i]).cardText(.note,here ? colors.text:nil,minimum:0.78)
                    .fontWidth(period ? .condensed:.standard)
                    .frame(width:edge ? 46:50,alignment:edge ? (i==0 ? .leading:.trailing):.center)
                    // Half of its width, so the first and the last hour end at the inset of the card.
                    .position(x:edge ? x+(i==0 ? 1:-1)*23:x,y:8)
            }
        }.frame(width:280,height:16).allowsHitTesting(false)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(Self.spoken(from:origin,twelveHour:twelveHour).joined(separator:", "))
    }
}

struct GapAxis:View {
    let plan:GapPlan
    let colors:GapPalette
    let start:Date?
    /// The session can end beyond the visible four hours after a pause.
    let end:Date?
    var edge:Double
    let spans:[StudySpan]
    let position:Date
    let finished:Bool
    let ready:Bool
    let mode:GapRibbon.Mode
    let active:Bool
    var dragging=false
    var early=false
    var tint=CardLook.accent
    var detail:[String]=[]
    var catalogPulse:CGFloat?
    var covered=false
    var twelveHour:Bool?
    private func stamp(_ date:Date) -> String {OrbitFormat.current.time(date,twelveHour:twelveHour)}
    var description:String {
        var parts=GapHourRow.spoken(from:plan.origin,twelveHour:twelveHour)
        if !detail.isEmpty {parts+=detail}
        else if let start,let end {parts.append(stamp(start)+" – "+stamp(end))}
        for interval in plan.busy where interval.start<plan.origin+GapPlan.horizon {
            parts.append(orbitText("Meşgul","Busy")+" "+stamp(interval.start)+" – "+stamp(interval.end))
        }
        if let date=plan.limits.departure {parts.append(orbitText("Çıkış ","Leave ")+stamp(date))}
        return parts.joined(separator:", ")
    }

    var hours:GapHourRow {
        let chosen=ready || (finished && !early) ? plan.origin+edge*GapPlan.horizon:position
        return GapHourRow(origin:plan.origin,colors:colors,twelveHour:twelveHour,chosen:chosen)
    }

    var body:some View {
        ZStack(alignment:.top) {
            let ribbon=GapRibbon(mode:mode,plan:plan,start:start,edge:edge,spans:spans,
                                 position:position,finished:finished,ready:ready,active:active,dragging:dragging,pulse:catalogPulse ?? 0,early:early,tint:tint)
            if catalogPulse != nil {ribbon.picture(at:0)}
            else if !covered {ribbon}
            hours.offset(y:40)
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
        let minutes=plan.minutes(25),end=plan.now+Double(minutes*60)
        ZStack(alignment:.topLeading) {
            colors.card
            HStack(spacing:8) {
                HStack(alignment:.firstTextBaseline,spacing:8) {
                    GapLead(amount:GapLead.length(minutes),colors:colors,still:true)
                    Text(GapLead.until(end)).cardText(.label)
                }
                Spacer(minLength:0)
                Text(GapLead.free(plan.fullMinutes)).cardText(.label)
                Image(systemName:"calendar").font(.system(size:15,weight:.medium)).foregroundStyle(colors.sub)
            }.frame(width:280,height:34).position(x:160,y:GapLead.header)
            GapAxis(plan:plan,colors:colors,start:plan.now,end:end,edge:plan.fraction(end),spans:[],position:plan.now,
                    finished:false,ready:true,mode:.still,active:false,tint:GapTopicPill.tint("CS 310",1),catalogPulse:pulse)
                .position(x:160,y:GapLead.axis)
            HStack(spacing:8) {
                HStack(spacing:0) {
                    Image(systemName:"minus").frame(width:GapTopicPill.step)
                    Image(systemName:"plus").frame(width:GapTopicPill.step)
                }.font(.system(size:13,weight:.medium)).foregroundStyle(colors.sub).frame(height:36).modifier(GapPlate(fill:colors.step))
                GapTopicPill(topic:"CS 310",slot:1,colors:colors).modifier(GapPlate(fill:colors.step))
                Text(orbitText("Başlat","Start")).cardText(.title,colors.onInk)
                    .frame(width:GapTopicPill.start,height:36).modifier(GapPlate(fill:colors.ink))
            }.frame(width:280,height:36).position(x:160,y:GapLead.controls)
        }.frame(width:320,height:168).foregroundStyle(colors.text)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The time of Nova is the largest thing on the card. Its unit is small and quiet on the same line.
struct GapLead:View {
    /// Middles of the three rows. Letters begin and buttons end at the inset of the card.
    static let header:CGFloat=30,axis:CGFloat=76,controls:CGFloat=130
    /// 25 dk, 2 sa 30 dk or 24:13. Every number is followed by its unit, a clock has none.
    let amount:String
    let colors:GapPalette
    /// A hand or the keyboard. Then the digits change at once.
    var still=false
    private var parts:[(number:String,unit:String)] {
        let words=amount.split(separator:" ").map(String.init)
        return stride(from:0,to:words.count,by:2).map {(words[$0],words.indices.contains($0+1) ? words[$0+1]:"")}
    }
    var body:some View {
        HStack(alignment:.firstTextBaseline,spacing:6) {
            ForEach(Array(parts.enumerated()),id:\.offset) { _,part in
                if let value=Double(part.number) {
                    CardNumber(value:value,unit:part.unit,role:.figure,color:colors.text,quiet:colors.sub) {String(Int($0))}
                        .transaction {if still {$0.disablesAnimations=true}}
                } else {
                    // A clock that runs changes with every second and has no digits to follow.
                    HStack(alignment:.firstTextBaseline,spacing:3) {
                        Text(part.number).cardText(.figure,colors.text)
                        if !part.unit.isEmpty {Text(part.unit).cardText(.label,colors.sub)}
                    }
                }
            }
        }.fixedSize()
    }
    /// An hour is still sixty minutes. Above it hours and minutes say more than a number with three digits.
    static func length(_ minutes:Int)->String {
        minutes>60 ? OrbitFormat.current.duration(minutes:minutes):OrbitFormat.current.minutes(minutes)
    }
    /// The six common durations, in minutes. Preserve the five-minute shortcut at full capacity.
    static func choices(_ capacity:Int)->[Int] {[5,15,25,50,90,GapPlan.longest].filter {$0<=capacity}}
    /// Beside the time, so it does not begin a sentence.
    static func until(_ date:Date,twelveHour:Bool?=nil)->String {
        let format=OrbitFormat.current
        return orbitText(format.until(date,twelveHour:twelveHour),"until "+format.time(date,twelveHour:twelveHour))
    }
    static func free(_ minutes:Int)->String {length(minutes)+orbitText(" boş"," free")}
}

/// What the time is for. Empty is a full answer too, so it only invites.
struct GapTopicPill:View {
    /// The row beneath the hours. The name takes what the other two leave.
    static let stepper:CGFloat=84,step:CGFloat=42,start:CGFloat=104
    let topic:String?
    let slot:Int?
    let colors:GapPalette
    /// The band has the colour of the topic. Time without one has the accent of the card.
    static func tint(_ topic:String?,_ slot:Int?)->Int {
        guard topic != nil,let slot else {return CardLook.accent}
        return StudyTopicInk.hues[slot%StudyTopicInk.hues.count]
    }
    var body:some View {
        HStack(spacing:6) {
            if topic != nil {StudyDot(slot:slot)}
            Text(topic ?? orbitText("Konu","Topic")).cardText(.label,topic == nil ? colors.sub:colors.text,minimum:0.84).truncationMode(.tail)
        }.padding(.horizontal,8).frame(maxWidth:.infinity).frame(height:36).contentShape(Rectangle())
    }
}

/// The surface of a control. It rises with the pointer.
struct GapPlate:ViewModifier {
    let fill:Color
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover=false
    func body(content:Content)->some View {
        let shape=RoundedRectangle(cornerRadius:12,style:.continuous)
        content.background(fill,in:shape).overlay {shape.fill(.white.opacity(hover && enabled ? 0.07:0)).allowsHitTesting(false)}
            .contentShape(shape).onHover {hover=$0}
            .animation(CardLook.motion(.press,reduced:reduced),value:hover)
    }
}

/// The buttons on both sides of the topic change places as one gesture. The new ones come from the middle, and only
/// they move: the old ones are gone at once, so none of them can still be pressed or hold the keyboard.
private struct GapPlaces:ViewModifier {
    let stage:Int
    /// Where the middle of the row is from here.
    let side:CGFloat
    /// Nobody waits for buttons that cannot be seen, or that should not move.
    let moves:Bool
    @State private var turn=0
    func body(content:Content)->some View {
        content.keyframeAnimator(initialValue:1.0,trigger:turn) { view,share in
            view.opacity(share).offset(x:(1-share)*18*side)
        } keyframes:{_ in
            MoveKeyframe(0.0)
            LinearKeyframe(1.0,duration:CardLook.Pace.arrive.rawValue,
                           timingCurve:.bezier(startControlPoint:.init(x:0.23,y:1),endControlPoint:.init(x:0.32,y:1)))
        }
        .onAppear {if moves {turn+=1}}
        .onChange(of:stage) {if moves {turn+=1}}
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
            return GapLead.length(total)+orbitText(" odak"," focus")
        }
        return suggests ? GapLead.length(chosen):InkDesign.gap.name
    }
    /// There is free time, and the card names a length for it.
    private var suggests:Bool {ready && !unavailable && plan.slot != nil}
    /// The largest text of the card and what it means, from the longest way to say it to the shortest.
    private var lead:(amount:String,beside:[String]) {
        func until(_ date:Date)->[String] {[GapLead.until(date,twelveHour:twelveHour),time(date)]}
        if suggests,let start,let end {return (GapLead.length(chosen),start>now ? [range(start,end)]:until(end))}
        if finished {
            guard let outcome else {return ("",[])}
            // 25 dk, and then what became of it.
            let amount=GapOutcome.amount(outcome.seconds)
            return amount.isEmpty ? ("",[]):(amount,[outcome.title.dropFirst(amount.count).trimmingCharacters(in:.whitespaces)])
        }
        if ready {return ("",[])}
        return (tile.timer.display(at:now),tile.timer.paused ? [title]:end.map(until) ?? [])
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
        // The time that is left stands large beside the question.
        if decision != nil {return ""}
        if changeNotice {return orbitText("Aralık değişti","Window changed")}
        if tile.gapRun?.departureLost==true {return orbitText("Çıkış doğrulanamıyor","Departure unavailable")}
        if let fit {return GapLead.length(fit)+orbitText(" sığıyor"," fit")}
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
        if ready && plan.source == .free {return ""}
        if suggests {return GapLead.free(plan.fullMinutes)}
        let hours=Int(GapPlan.horizon/3600)
        return ready ? orbitText("\(hours) saatte yer yok","No slot in \(hours) hr"):""
    }

    var body:some View {
        ZStack(alignment:.topLeading) {
            colors.card
            if let counter=conflict {
                GapCounterStrip(counter:counter,now:now,colors:colors,visible:visible,reduced:reduced,twelveHour:twelveHour)
                    .position(x:160,y:GapCounterStrip.middle)
                GapHourRow(origin:CounterTimeline(counter,now:now).origin,colors:colors,twelveHour:twelveHour,chosen:now)
                    .position(x:160,y:GapCounterStrip.hours)
                HStack(spacing:8) {
                    minor(orbitText("Duraklat","Pause"),width:141) {
                        guard visible else {return}
                        _=desk.pauseFromGap(tile,matching:counter)
                        refresh()
                    }
                    visit(counter)
                }.frame(width:280,height:36).position(x:160,y:GapLead.controls)
            } else {
                header.frame(width:280,height:34).position(x:160,y:GapLead.header)
                track.position(x:160,y:GapLead.axis)
                controls.frame(width:280,height:36).position(x:160,y:GapLead.controls)
            }
        }.frame(width:320,height:168)
            .foregroundStyle(colors.text).buttonStyle(CardPress())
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
            .onAppear(perform:askAgain)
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

    /// The keyboard and a hand change the time at once. A click on minus or plus lets the digits roll.
    private var leadStill:Bool {!visible || dragging != nil || keyboardFocus}
    private var header:some View {
        let copy=oldCopy,lead=lead
        return HStack(spacing:8) {
            ZStack(alignment:.leading) {
                HStack(alignment:.firstTextBaseline,spacing:8) {
                    Group {
                        if typing {amount}
                        else if suggests {
                            // The time itself opens the field for another one.
                            Button {input=String(minutes);picking=false;typing=true} label:{
                                GapLead(amount:lead.amount,colors:colors,still:leadStill).contentShape(Rectangle())
                            }.accessibilityLabel(orbitText("Süre","Duration")+", "+title).accessibilityHint(intervalDescription).help(intervalDescription)
                        } else if lead.amount.isEmpty {
                            Text(title).cardText(.figure,colors.text,minimum:0.6)
                        } else {
                            GapLead(amount:lead.amount,colors:colors,still:true)
                                .accessibilityHint(intervalDescription).help(intervalDescription)
                        }
                    }.layoutPriority(1)
                    // Next to a long notice only the time itself still fits.
                    ViewThatFits(in:.horizontal) {
                        ForEach(lead.beside,id:\.self) {Text($0).cardText(.label,colors.sub).fixedSize()}
                        Color.clear.frame(width:0,height:1)
                    }
                }.id(ready).transition(.opacity)
            }.layoutPriority(1)
            Spacer(minLength:0)
            Group {
                let note=Text(status).lineLimit(2).cardText(.label,warning ? colors.warning:colors.sub).multilineTextAlignment(.trailing)
                if tasks.isEmpty {
                    if !status.isEmpty {note}
                } else {
                    // The free time opens what fits into it.
                    let label=orbitText("Sığan görevler","Tasks that fit")
                    Button {if picking {picking=false} else {pick()}} label:{
                        HStack(spacing:4) {
                            if status.isEmpty {Text(orbitText("Görevler","Tasks")).cardText(.label,colors.sub)} else {note}
                            Image(systemName:"checklist").font(.system(size:13,weight:.medium)).foregroundStyle(colors.ink)
                        }.frame(minHeight:32).contentShape(Rectangle())
                    }.accessibilityLabel((status.isEmpty ? title:status)+", "+label).accessibilityHint(intervalDescription)
                        .accessibilityAddTraits(picking ? .isSelected:[]).help(label+" · "+intervalDescription)
                }
                // Before and during a session the topic stands between the buttons.
                if finished,nameable {
                    Button {if naming {naming=false} else {name()}} label:{
                        Image(systemName:topic == nil ? "tag":"tag.fill").font(.system(size:14,weight:.medium))
                            .frame(width:28,height:32).foregroundStyle(topic == nil ? colors.ink:StudyTopicInk.color(slot(topic))).contentShape(Rectangle())
                    }.accessibilityLabel(topicHint).help(topicHint)
                }
                let plansLabel=orbitText("Plan ekle","Add plans"),words=ready && status.isEmpty && tasks.isEmpty
                Button {plans.toggle()} label:{
                    HStack(spacing:6) {
                        if !words || copy != nil {calendarIcon(marked:copy != nil)}
                        if words {Text(plansLabel).cardText(.label,colors.ink)}
                    }.frame(minWidth:22,minHeight:32).contentShape(Rectangle())
                }.accessibilityLabel(words ? plansLabel:orbitText("Planım","My plans"))
                    .accessibilityValue(copy ?? "").help(copy ?? "")
                    .popover(isPresented:$plans) {
                        InkGapSettings(tile:tile,close:{plans=false;refresh()})
                    }
            }.layoutPriority(2)
        }.animation(CardLook.motion(.change,reduced:reduced),value:ready)
    }
    /// Another time, in the place and the size of the old one.
    private var amount:some View {
        HStack(alignment:.firstTextBaseline,spacing:4) {
            TextField("",text:$input)
                .focused($numberFocus).widgetInput().textFieldStyle(.plain)
                .onAppear {DeskPanel.askForKeys();numberFocus=true}.takesCursor()
                .onSubmit {if let typed {choose(typed)}}
                .onExitCommand {typing=false}
                .onChange(of:numberFocus) {_,focus in if !focus {typing=false}}
                .accessibilityLabel(orbitText("Süre","Duration"))
                .cardText(.figure,typed==nil ? colors.warning:colors.text).frame(width:62)
            Text(orbitText("dk","min")).cardText(.label,colors.sub)
        }
    }

    /// The mark lies over the icon, so the row keeps its widths.
    private func calendarIcon(marked:Bool)->some View {
        Image(systemName:"calendar").font(.system(size:15,weight:.medium)).foregroundStyle(colors.sub).overlay(alignment:.topTrailing) {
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
    func axis(mode:GapRibbon.Mode,covered:Bool)->GapAxis {
        let spans=entry?.spans ?? []
        let end=self.end
        let selection=outcome?.selectedEnd ?? end
        let edge=dragging.map{(start.map(plan.fraction) ?? 0)+$0*60/GapPlan.horizon} ?? selection.map(plan.fraction) ?? 0
        return GapAxis(plan:plan,colors:colors,start:start,end:end,edge:edge,spans:spans,
                       position:finished ? (end ?? now):now,finished:finished,
                       ready:ready,mode:mode,active:keyboardFocus && handleFocus,
                       dragging:dragging != nil,early:outcome?.early==true,tint:GapTopicPill.tint(topic,slot(topic)),
                       detail:details,covered:covered,twelveHour:twelveHour)
    }
    private var track:some View {
        let offers=picking ? self.tasks:[]
        // Editors replace the band. Keep the hour labels, and do not animate a needle behind them.
        let covered=naming || !offers.isEmpty || typing || (inspecting && (!details.isEmpty || (start != nil && end != nil)))
        let strip=axis(mode:motion,covered:covered)
        return ZStack(alignment:.top) {
            strip.contentShape(Rectangle()).onTapGesture {inspecting.toggle()}
            if ready,!typing,!naming,offers.isEmpty,!inspecting,start != nil,plan.capacity>=GapPlan.shortest {
                Color.clear.frame(width:32,height:32)
                    // The ribbon draws its own circular focus indicator at the end marker.
                    .contentShape(Rectangle()).focusable().focusEffectDisabled().focused($handleFocus)
                    .accessibilityLabel(orbitText("Süre","Duration")).accessibilityValue(GapLead.length(chosen))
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
                    .position(x:OrbitGapRibbon.trackWidth*strip.edge,y:22)
            }
            if naming {
                // The ruler ends at both sides and must not look out behind the names.
                recent.frame(width:280,height:39).background(colors.card)
            } else if !offers.isEmpty {
                fitting(offers).frame(width:280,height:39).background(colors.card)
            } else if typing {
                HStack(spacing:6) {
                    ForEach(GapLead.choices(plan.capacity),id:\.self) { value in
                        Button {choose(value)} label:{
                            Text(verbatim:String(value)).cardText(.label,value==chosen ? colors.onInk:colors.text)
                                .frame(maxWidth:.infinity).frame(height:36)
                                .modifier(GapPlate(fill:value==chosen ? colors.ink:colors.step))
                        }.accessibilityLabel(OrbitFormat.current.minutes(value))
                            .accessibilityAddTraits(value==chosen ? .isSelected:[])
                            .help(OrbitFormat.current.minutes(value))
                    }
                }.frame(width:280,height:39).background(colors.card)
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
        if names.isEmpty {names.append(GapLead.length(chosen))}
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
                    // After a correction in the history it asks again and names the new time.
                    self.decision=desk.confirmEndGap(tile,request:decision) ? nil:desk.beginEndingGap(tile)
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
                    duration.modifier(places(1))
                    about
                    primary(orbitText("Başlat","Start"),width:GapTopicPill.start,
                            enabled:plan.canStart(chosen) && (!typing || typed != nil)) {
                        let selected=chosen
                        if let typed {choose(typed)}
                        let ok=desk.startGap(tile,minutes:selected,at:desk.focus.now(),expected:plan)
                        if ok {lastStart = .now}
                        changed = !ok
                        inspecting=false
                        refresh()
                    }.keyboardShortcut(armed && !typing ? .defaultAction:nil)
                        .accessibilityHint([topic,GapLead.length(chosen)].compactMap(\.self).joined(separator:", "))
                        .modifier(places(-1))
                }
            } else {
                minor(rush ? orbitText("Şimdi bitir","End now"):orbitText("Bitir","End"),width:GapTopicPill.stepper) {
                    decision=desk.beginEndingGap(tile)
                    refresh()
                }.focused($ending,equals:.end).modifier(places(1))
                if nameable {about} else {Spacer(minLength:0)}
                Group {
                    if tile.timer.running {
                        primary(orbitText("Duraklat","Pause"),width:GapTopicPill.start) {
                            guard lastStart.map({Date().timeIntervalSince($0)>0.24}) ?? true else {return}
                            _=desk.pauseGap(tile)
                            refresh()
                        }
                    } else if changeNotice {
                        primary(orbitText("Kontrol et","Check again"),width:GapTopicPill.start) {
                            changed = !desk.reassessGap(tile,at:desk.focus.now())
                            refresh()
                        }.accessibilityLabel(orbitText("Uygun süreyi yeniden kontrol et","Check available time again"))
                    } else if let fit {
                        primary(orbitText(GapLead.length(fit)+" sürdür","Resume "+GapLead.length(fit)),width:GapTopicPill.start,enabled:desk.saveIssue==nil) {resume(fit)}
                    } else {
                        primary(orbitText("Sürdür","Resume"),width:GapTopicPill.start,
                                enabled:desk.saveIssue==nil && plan.resume(left) == .all) {resume(nil)}
                    }
                }.modifier(places(-1,tile.timer.running ? 1:changeNotice ? 2:fit != nil ? 3:4))
            }
        }.keyboardPass($ending,when:decision==nil) {$0 == .end && decision != nil ? .cancel:$0 == .cancel && decision==nil ? .end:nil}
    }
    private func places(_ side:CGFloat,_ stage:Int=0)->GapPlaces {.init(stage:stage,side:side,moves:visible && !reduced)}
    /// The topic keeps its place from the first look to the end of a session.
    private var about:some View {
        Button {if naming {naming=false} else {name()}} label:{
            GapTopicPill(topic:topic,slot:slot(topic),colors:colors).modifier(GapPlate(fill:colors.step))
        }.accessibilityLabel(topicHint).help(topic ?? topicHint)
    }
    private func visit(_ blocker:GapConflict)->some View {
        primary(blocker.action,link:true) {
            guard visible,let target=desk.gapDestination(from:tile,matching:blocker) else {refresh();return}
            desk.revealInkFocus(target)
            refresh()
        }.help(blocker.hint).accessibilityHint(blocker.hint)
    }
    /// A hidden card loses its view but not the open question. No other button works until it is answered.
    private func askAgain() {
        if let asked=desk.focus.gapDecisions[tile.id],asked.id==tile.timer.runID {decision=asked}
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
                            .foregroundStyle(colors.text).padding(.horizontal,11).frame(height:34).background(colors.step,in:RoundedRectangle(cornerRadius:12,style:.continuous))
                            .overlay(RoundedRectangle(cornerRadius:12,style:.continuous).strokeBorder(marked==task.id ? colors.ink:.clear,lineWidth:2)).contentShape(Capsule())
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
                .onAppear {DeskPanel.askForKeys();pickFocus=true}.allowsHitTesting(false).accessibilityHidden(true)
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
                .foregroundStyle(colors.text).padding(.horizontal,11).frame(height:34).background(colors.step,in:RoundedRectangle(cornerRadius:12,style:.continuous)).contentShape(Rectangle())
        }
    }
    @ViewBuilder private var nameRow:some View {
        HStack(spacing:7) {
            StudyDot(slot:slot(StudyTopic.named(topicInput)),size:9)
            TextField("",text:$topicInput,prompt:Text("CS 301").foregroundStyle(colors.ruler))
                .focused($topicFocus).widgetInput().textFieldStyle(.plain).font(.system(size:15,weight:.medium))
                .onAppear {DeskPanel.askForKeys();topicFocus=true}.takesCursor()
                .onSubmit {apply(topicInput)}
                .onExitCommand {naming=false}
                .onChange(of:topicInput) {_,text in if text.count>72 {topicInput=String(text.prefix(72))}}
                .accessibilityLabel(orbitText("Konu","Topic"))
        }.padding(.horizontal,13).frame(maxWidth:.infinity).frame(height:36).background(colors.step,in:RoundedRectangle(cornerRadius:12,style:.continuous))
        primary(orbitText("Tamam","Done"),width:GapTopicPill.start) {apply(topicInput)}
    }

    private var duration:some View {
        HStack(spacing:0) {
            adjust(-1)
            adjust(1)
        }.frame(width:GapTopicPill.stepper,height:36).modifier(GapPlate(fill:colors.step))
    }
    private func adjust(_ step:Int) -> some View {
        let enabled=(GapPlan.shortest...GapPlan.longest).contains(chosen+step) && chosen+step<=plan.capacity
        return Button {choose(chosen+step)} label:{
            Image(systemName:step<0 ? "minus":"plus").font(.system(size:13,weight:.medium))
                .frame(width:GapTopicPill.step,height:36).contentShape(Rectangle())
                .foregroundStyle(enabled ? colors.sub:colors.ruler.opacity(0.5))
        }.keyboardRest(!enabled,dim:1).accessibilityLabel(step<0 ? orbitText("Bir dakika azalt","Decrease by one minute"):orbitText("Bir dakika artır","Increase by one minute"))
    }

    private func primary(_ text:String,link:Bool=false,width:CGFloat?=nil,enabled:Bool=true,action:@escaping ()->Void) -> some View {
        HStack(spacing:0) {
            if width==nil {Spacer(minLength:0)}
            Button {
                let held=primaryFocus
                action()
                // Its answer often puts the next step in this place, as another button.
                if held {DispatchQueue.main.async {primaryFocus=true}}
            } label:{
                HStack(spacing:4) {
                    Text(text).cardText(text.count>10 ? .label:.title,enabled ? colors.onInk:colors.sub).multilineTextAlignment(.center)
                    if link {Image(systemName:"arrow.up.right").font(.system(size:12,weight:.semibold)).foregroundStyle(colors.onInk).accessibilityHidden(true)}
                }.padding(.horizontal,8).frame(width:width ?? 131,height:36)
                .modifier(GapPlate(fill:enabled ? colors.ink:colors.step))
            }.disabled(!enabled).focused($primaryFocus)
        }
    }
    private func minor(_ text:String,width:CGFloat?=nil,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Text(text).cardText(.label,colors.text).padding(.horizontal,4).frame(width:width ?? 84,height:36)
                .modifier(GapPlate(fill:colors.step))
        }
    }
    private func caption(_ text:String) -> some View {
        Text(text).lineLimit(2).cardText(.label,colors.sub).frame(maxWidth:.infinity,alignment:.leading)
    }
}
