import SwiftUI
import AppKit

// Every face fills the content area of its card size. The desktop zoom and
// the finish never change that area.
struct ClockTile: View {
    typealias C = ClockInk
    @ObservedObject var tile: Tile
    var instant: Date? = nil
    @State var showOptions=false
    @State var monthDelta=0
    @State var selectedDay=Date.now
    @State var lastStep:Int?
    @State var reminder:ClockBreakReminder?
    @State var exportError:String?
    @State var breathStart:Date?
    /// Stands in the place of the header while something can come back.
    @State var notice:WorkNotice?
    @FocusState var spot:ClockSpot?
    @State private var onScreen=false
    @State private var shield=Set<String>()
    var visible:Bool {onScreen && shield.isEmpty}
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var moving:Bool {visible && instant==nil && !reduceMotion && !tile.isPreview}
    var live:Bool {!tile.isPreview && instant==nil && tile.desktop?.writable != false}
    var locale:Locale {ClockInk.locale}
    private var cadence:Int? {
        switch tile.kind {
        case .clock,.flip:return int("seconds",1)==1 ? 1:60
        case .countdown:return ClockMath.timestamp(tile.options["target"])==nil ? nil:1
        case .breaks,.pomodoro:return run.running ? 1:nil
        case .breathe:return breathStart==nil ? 60:1
        case .stopwatch,.stars:return nil
        default:return 60
        }
    }
    var body:some View {
        let room=tile.kind.widgetSize.content
        return ClockPulse(period:visible && instant==nil && !tile.isPreview ? cadence:nil,instant:instant){date in
            face(date)
        }
        .frame(width:room.width,height:room.height)
        .background {
            if instant==nil && !tile.isPreview {
                MeterVisibility(visible:$onScreen)
                    .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)) {_ in shield.insert("sleep")}
                    .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)) {_ in shield.remove("sleep")}
                    .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) {_ in shield.insert("session")}
                    .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)) {_ in shield.remove("session")}
                    .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))) {_ in shield.insert("lock")}
                    .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsUnlocked"))) {_ in shield.remove("lock")}
            }
        }
        .foregroundStyle(C.white).buttonStyle(ClockPressure()).tint(C.ice)
        .environment(\.locale,locale)
        .disabled(tile.desktop?.writable == false || !shield.isEmpty)
        .opacity(shield.isEmpty ? 1:0)
        .accessibilityHidden(!shield.isEmpty)
        .onChange(of:shield.isEmpty){_,ready in if !ready {showOptions=false}}
        .onDisappear {onScreen=false}
    }
    @ViewBuilder private func face(_ date:Date)->some View {
        switch tile.kind {
        case .clock:analog(date)
        case .simpleClock:SimpleClock(tile:tile,text:time(date),twelveHour:twelveHour,moving:moving,choosing:$showOptions)
        case .calendar:month(date)
        case .flip:flip(date)
        case .word:words(date)
        case .world:world(date)
        case .stopwatch:stopwatch()
        case .pomodoro:pomodoro(date)
        case .countdown:countdown(date)
        case .year:progress(date)
        case .day:day(date)
        case .breaks:breaks(date)
        case .breathe:breathe(date)
        case .water:water(date)
        case .map,.moon,.sun:skyCard(date)
        case .stars:StarCard(tile:tile,live:live,visible:visible)
        default:EmptyView()
        }
    }

    func int(_ key:String,_ fallback:Int)->Int {
        guard let value=Int(tile.options[key] ?? ""),(0...Int(Int32.max)).contains(value) else{return fallback}
        return value
    }
    /// The example fills the week of the day it shows, not of the day it was made on.
    func logged(_ day:Date,_ now:Date)->Int {
        tile.showsExample ? CardSamples.count(tile.kind,on:day,at:now):int(ClockMath.dayKey(day),0)
    }
    func value(_ key:String,_ fallback:String)->Binding<String> {
        Binding(get:{tile.options[key] ?? fallback},set:{tile.options[key]=$0})
    }
    func stepper(_ key:String,_ title:String,_ fallback:Int,_ range:ClosedRange<Int>)->some View {
        let v=min(range.upperBound,max(range.lowerBound,int(key,fallback)))
        return Stepper("\(title)   \(v)",value:Binding(get:{v},set:{tile.options[key]=String($0)}),in:range)
            .monospacedDigit().controlSize(.large)
    }
    func button(_ icon:String,_ hint:String,color:Color=C.white,fill:Color=C.plate,
                size:CGFloat=32,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:size>36 ? 16:13,weight:.semibold))
                .foregroundStyle(color).frame(width:size,height:size).background(fill,in:Circle())
                .contentShape(Circle())
        }.accessibilityLabel(hint).help(hint)
    }
    var twelveHour:Bool {OrbitFormat.current.usesTwelveHour(tile.options["12h"])}
    var civilCalendar:Calendar {
        var calendar=Calendar(identifier:.gregorian)
        calendar.locale=locale
        calendar.firstWeekday=OrbitFormat.current.firstWeekday
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }
    func time(_ date:Date,zone:TimeZone = .autoupdatingCurrent,seconds:Bool=false)->String {
        OrbitFormat.current.time(date,zone:zone,twelveHour:twelveHour,seconds:seconds)
    }
    func dateLabel(_ date:Date,zone:TimeZone = .autoupdatingCurrent)->String {
        OrbitFormat.current.date(date,zone:zone)
    }
}

// One cancellable, wall-clock aligned sleep. The display link is only used
// inside the small moving graphics, never as a minute or second timer.
private struct ClockPulse<Content:View>:View {
    let period:Int?
    let instant:Date?
    @ViewBuilder let content:(Date)->Content
    @State private var tick=Date.now
    @State private var alignment=UUID()
    private struct Pulse:Equatable {let id:UUID;let period:Int?}
    private func reload() {
        guard period != nil else{return}
        tick = .now
        alignment=UUID()
    }
    private var displayed:Date {
        let now=Date.now
        guard let period else{return now}
        let stride=Double(period)
        return floor(now.timeIntervalSinceReferenceDate/stride)==floor(tick.timeIntervalSinceReferenceDate/stride) ? tick:now
    }
    var body:some View {
        content(instant ?? displayed)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)) {_ in reload()}
        .onReceive(NotificationCenter.default.publisher(for:.NSSystemTimeZoneDidChange)) {_ in reload()}
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) {_ in reload()}
        .onReceive(NotificationCenter.default.publisher(for:.NSSystemClockDidChange)) {_ in reload()}
        .task(id:Pulse(id:alignment,period:period)) {
            guard let period else{return}
            while !Task.isCancelled {
                tick = .now
                let value=tick.timeIntervalSinceReferenceDate
                let delay=Double(period)-value.truncatingRemainder(dividingBy:Double(period))
                do {try await Task.sleep(for:.seconds(max(0.005,delay)))} catch{return}
            }
        }
    }
}

enum ClockInk {
    static var locale:Locale {OrbitFormat.current.locale}
    /// A colour with a second value for the light finish.
    static func ink(_ dark:Int,_ light:Int)->Color {
        Color(nsColor:NSColor(name:nil){appearance in
            let n=appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark:light
            return NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
        })
    }
    // One accent for every card. What is good and what can be pressed do not compete in two greens.
    static let black=ink(CardLook.ground,CardLook.Light.onAccent),white=ink(CardLook.text,CardLook.Light.text),gray=ink(CardLook.quiet,CardLook.Light.quiet)
    static let plate=ink(CardLook.raised,CardLook.Light.raised),track=ink(CardLook.active,CardLook.Light.active),mint=ink(CardLook.accent,CardLook.Light.accent)
    static let ember=ink(CardLook.critical,CardLook.Light.critical),gold=ink(CardLook.caution,CardLook.Light.caution),ice=ink(CardLook.accent,CardLook.Light.accent)
    static let violet=ink(0xc0a8ff,0x6b42b9),lime=ink(0xc3ef78,0x486d09),pink=ink(0xff96be,0xb23a70)
    /// Details and footers, one step behind the gray of a label.
    static let faint=ink(CardLook.faint,CardLook.Light.faint)
    static func percent(_ value:Double)->String {
        let tenths=min(999,Int((min(1,max(0,value))*1000).rounded()))
        return OrbitFormat.current.percent(Double(tenths)/10,digits:1)
    }
    static func duration(_ minutes:Int)->String {
        OrbitFormat.current.duration(minutes:minutes)
    }
}

/// Where the keyboard is on a clock card, as far as that control can go away by its own press.
enum ClockSpot:Hashable {
    case start,reset,undo,add,city(String)
    func stopwatch(canReset:Bool,_ notice:WorkNotice?)->Self? {
        switch self {
        case .reset where !canReset:notice?.button==nil ? .start:.undo
        case .undo where notice==nil:.start
        default:nil
        }
    }
    func world(_ cities:[String],_ notice:WorkNotice?)->Self? {
        switch self {
        case .city(let code) where !cities.contains(code):notice?.button==nil ? .add:.undo
        case .undo where notice==nil:.add
        default:nil
        }
    }
}

/// The press of every clock and tool card, the same as `CardPress`. What cannot be pressed now is dim.
struct ClockPressure:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.opacity(!enabled ? 0.42:configuration.isPressed && reduced ? 0.74:1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.97:1)
            .animation(CardLook.motion(.press,reduced:reduced),value:configuration.isPressed)
    }
}

extension View {
    func clockType(_ size:CGFloat,_ color:Color=ClockInk.white,_ weight:Font.Weight = .semibold,
                   minimum:CGFloat=0.73)->some View {
        font(.system(size:size,weight:CardLook.weight(weight,at:size))).tracking(size>26 ? -size*0.02:0)
            .monospacedDigit().lineLimit(1).minimumScaleFactor(minimum).foregroundStyle(color)
    }
    func clockPanel(width:CGFloat=272)->some View {
        buttonStyle(.automatic).padding(17).frame(width:width).fixedSize(horizontal:false,vertical:true)
            .environment(\.colorScheme,.dark)
    }
    @ViewBuilder func clockInput(_ active:Bool)->some View {
        if active {widgetInput()} else {self}
    }
}

struct ClockRail:View,Animatable {
    var fraction:Double
    var tint:Color
    var count:Int=38
    var animatableData:Double {get{fraction} set{fraction=newValue}}
    var body:some View {
        Canvas {ctx,size in
            let step=size.width/Double(count)
            for index in 0..<count {
                let x=Double(index)*step
                let active=min(1,max(0,fraction*Double(count)-Double(index)))
                let area=CGRect(x:x,y:0,width:step*0.64,height:size.height)
                let shape=Path(roundedRect:area,cornerRadius:min(2,step/3))
                ctx.fill(shape,with:.color(ClockInk.track))
                if active>0 {
                    var fill=ctx
                    fill.clip(to:Path(CGRect(x:x,y:0,width:area.width*active,height:size.height)))
                    fill.fill(shape,with:.color(tint.opacity(0.54+0.46*Double(index)/Double(count))))
                }
            }
        }.accessibilityHidden(true)
    }
}
