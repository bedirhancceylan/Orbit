import SwiftUI
import AppKit

// Keep the desktop foreground and contrast tokens identical across the two
// existing widget families. LegacyFace provides the sole outer background.
typealias WorkInk=ClockInk

// The tool cards share the five roles of CardLook. The room is 288 x 288 or 288 x 136.
// Title: 15 semibold. The quiet name of an object or a place: 13 medium and gray.
// Main value: clockType with 56, 40, 34 or 28. A value never becomes smaller
// than 28, its unit is 17 medium and gray on the same baseline.
// Row: title 15 semibold, detail 12 and faint. Table: 13 medium, the value white and its name gray.
// Running text: 13 medium and gray. Footer and axis: 11 or 12. Nothing is smaller than 11.
// ice: the one main action, focus, selection, drop target and a neutral measure.
// mint: good, running, new. gold: caution and old data. ember: failed or late.
// pink: taken away. violet: reading and quotes.

extension CardLook {
    /// Size makes the order and the weight only follows it: a note is regular, a label medium, a title semibold and a
    /// number medium. Who asks for more in a small size gets medium, and nothing is heavier than a title.
    static func weight(_ wanted:Font.Weight,at size:CGFloat)->Font.Weight {
        let strong:[Font.Weight]=[.semibold,.bold,.heavy,.black]
        if strong.contains(wanted) {return size>=15 && size<20 ? .semibold:.medium}
        return wanted == .medium && size<=12 ? .regular:wanted
    }
    /// The corner of a control for its height: 12 at 36, 9 at 28.
    static func corner(_ height:CGFloat)->RoundedRectangle {
        RoundedRectangle(cornerRadius:(height/3).rounded(),style:.continuous)
    }
}

extension View {
    func workType(_ size:CGFloat,_ color:Color=WorkInk.white,_ weight:Font.Weight = .medium,
                  minimum:CGFloat=0.74)->some View {
        font(.system(size:size,weight:CardLook.weight(weight,at:size))).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(minimum)
    }
    /// The plate of a control with the corner that its height asks for.
    func workPlate(_ fill:Color=WorkInk.plate,height:CGFloat=WidgetSize.buttonHeight,edged:Bool=true)->some View {
        modifier(WorkPlate(fill:fill,height:height,edged:edged))
    }
    func workHideSensitive(_ action:@escaping ()->Void)->some View {
        onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)){_ in action()}
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in action()}
            .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))){_ in action()}
    }
}

/// A calm plate is only a little lighter than the card. Who asked macOS for more contrast also sees its edge.
private struct WorkPlate:ViewModifier {
    let fill:Color
    let height:CGFloat
    let edged:Bool
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content:Content)->some View {
        let shape=CardLook.corner(height)
        content.background(fill,in:shape)
            .overlay {
                if edged,contrast == .increased {shape.strokeBorder(WorkInk.gray,lineWidth:1).allowsHitTesting(false)}
            }
    }
}

struct WorkButton:View {
    /// Regular: 32 points high. Small: a plate of 24 in a row or a cell. The
    /// first cards still use the classic size.
    enum Size {
        case classic,regular,small
        var side:CGFloat {self == .classic ? 30:self == .regular ? WidgetSize.buttonHeight:28}
        var drawn:CGFloat {self == .small ? 24:side}
        var symbol:CGFloat {self == .regular ? WidgetSize.symbol:13}
    }
    let title:String
    let color:Color?
    let symbol:String?
    let iconOnly:Bool
    let size:Size
    /// Words without a plate, for the rarest action of a card.
    let quiet:Bool
    /// The plate on a tinted block, where the usual one would disappear.
    let plate:Color
    let busy:Bool
    /// Refreshes by itself every 15 minutes.
    let automatic:Bool
    let hint:String?
    let action:()->Void
    @State private var over=false
    @State private var slow=false
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced
    /// A short refresh changes nothing on the button, so nothing flashes. Pictures show the work at once.
    private var waits:Bool {busy && (slow || !live)}
    init(_ title:String,_ color:Color?=nil,symbol:String?=nil,iconOnly:Bool=false,size:Size = .classic,
         quiet:Bool=false,plate:Color=WorkInk.plate,busy:Bool=false,automatic:Bool=false,hint:String?=nil,action:@escaping ()->Void) {
        self.title=title
        self.color=color
        self.symbol=symbol
        self.iconOnly=iconOnly
        self.size=size
        self.quiet=quiet
        self.plate=plate
        self.busy=busy
        self.automatic=automatic
        self.hint=hint
        self.action=action
    }
    private var ink:Color {
        if color != nil {return WorkInk.black}
        return quiet && !over ? WorkInk.gray:WorkInk.white
    }
    private var ground:Color {
        if let color {return color}
        if quiet {return .clear}
        return over ? WorkInk.track:plate
    }
    var body:some View {
        Button {if !busy {action()}} label:{
            HStack(spacing:5) {
                if waits {ProgressView().controlSize(size == .small ? .mini:.small).frame(width:16,height:16)}
                else if let symbol {
                    Image(systemName:symbol).font(.system(size:iconOnly ? size.symbol:13,weight:.medium))
                        .offset(x:iconOnly && symbol=="play.fill" ? 1:0)
                }
                if !iconOnly {Text(title)}
            }.workType(13,ink)
                .padding(.horizontal,iconOnly ? 0:quiet ? 0:size == .classic ? 11:12)
                .frame(minWidth:size.drawn,minHeight:size.drawn)
                // The main action has the brightest plate already. The pointer makes it a little lighter.
                .background(.white.opacity(over && color != nil ? 0.18:0),in:CardLook.corner(size.drawn))
                .workPlate(ground,height:size.drawn,edged:!quiet)
                .overlay(alignment:.topTrailing) {
                    if automatic {Circle().fill(WorkInk.ice).frame(width:6,height:6).padding(3)}
                }
                .frame(minWidth:size.side,minHeight:size.side).contentShape(Rectangle())
                .animation(CardLook.motion(.press,reduced:still || reduced),value:over)
                .animation(CardLook.motion(.change,reduced:still || reduced),value:waits)
        }.buttonStyle(CardPress(dims: true)).keyboardRest(waits).accessibilityLabel(title).workSlow(busy,$slow)
            .help(hint ?? (automatic ? title+" · "+orbitText("15 dakikada bir","every 15 minutes"):title))
            .onHover {over=$0}
    }
}

enum WorkPrivatePasteboard {
    static let blocked:Set<String>=["org.nspasteboard.ConcealedType","org.nspasteboard.TransientType",
        "org.nspasteboard.AutoGeneratedType","com.agilebits.onepassword"]
    static func shouldSkip(_ board:NSPasteboard)->Bool {
        (board.types ?? []).contains{blocked.contains($0.rawValue)}
    }
}

// Key the introduction by a non-sensitive identifier, never by the contents.
// There is no outgoing transition when a photo, clipboard row or mask is hidden.
private struct WorkArrival:ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    @State private var settled=false
    /// Examples and pictures show the end at once.
    private var reduced:Bool {reduceMotion || still || !live}
    func body(content:Content)->some View {
        content.opacity(reduced || settled ? 1:0).offset(y:reduced || settled ? 0:WorkWave.rise)
            .onAppear {
                guard !settled else{return}
                withAnimation(CardLook.motion(.arrive,reduced:reduced || WorkKeys.pressed)) {settled=true}
            }
    }
}

/// One part of a group that arrives once, in the order of the group. The group says when it is there.
struct WorkWave:ViewModifier {
    /// From below to the place.
    static let rise:CGFloat=6
    let there:Bool
    let index:Int
    let count:Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    func body(content:Content)->some View {
        let reduced=reduceMotion || still || !live,shown=there || reduced
        content.opacity(shown ? 1:0).offset(y:shown ? 0:Self.rise)
            .animation(CardLook.motion(.arrive,reduced:reduced)?.delay(CardLook.wave(index,of:count)),value:there)
    }
}

extension View {
    func workArrival()->some View {
        modifier(WorkArrival())
    }
    /// For the parts of a group: rows, cells or bars. `there` turns true once, with the first data.
    func workWave(_ there:Bool,_ index:Int,of count:Int)->some View {
        modifier(WorkWave(there:there,index:index,count:count))
    }
}

// Scope motion to the result. An editor, a secret and the surrounding controls
// must never be retained by a transition on their container.
private struct WorkReadingChange<Value:Equatable>:ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workStill) private var still
    private var reduced:Bool {reduceMotion || still}
    let value:Value
    let numeric:Bool

    func body(content:Content)->some View {
        content.contentTransition(reduced ? .identity:(numeric ? .number:.opacity))
            .animation(reduced ? nil:.brief(0.18),value:value)
    }
}

extension View {
    func workReading<Value:Equatable>(_ value:Value,numeric:Bool=true)->some View {
        modifier(WorkReadingChange(value:value,numeric:numeric))
    }
}

// The empty state describes the object the user can provide, in graphite with one
// lit mark on what the user brings. No file, counter, permission or successful check
// is implied. The picture draws itself once. After that its only moving part follows
// an actual drag target. It never anticipates successful access or import.
struct WorkInputDrawing:View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    @State private var drawn=false
    private var reduced:Bool {reduceMotion || still}
    let kind:Kind
    var active=false
    var height:CGFloat=96

    var body:some View {
        WorkInputArt(kind:kind,amount:active ? 1:0,run:drawn || reduced || !live ? 1:0)
            .aspectRatio(1.6,contentMode:.fit)
            .frame(height:height)
            .animation(CardLook.motion(.change,reduced:reduced),value:active)
            .onAppear {
                guard !drawn else{return}
                withAnimation(reduced || !live ? nil:.linear(duration:CardArrival.length)) {drawn=true}
            }
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}

private struct WorkInputArt:View,Animatable {
    let kind:Kind
    var amount:CGFloat
    /// How far the picture has drawn itself.
    var run:Double
    var animatableData:AnimatablePair<CGFloat,Double> {
        get {AnimatablePair(amount,run)}
        set {amount=newValue.first;run=newValue.second}
    }

    var body:some View {
        Canvas {ctx,size in
            ctx.scaleBy(x:size.width/160,y:size.height/100)
            let edge=WorkInk.gray,paper=WorkInk.white,ink=WorkInk.black,mark=WorkInk.ice
            let a=amount
            // One part after the other, in the order in which they are drawn below.
            var part=0
            func share()->Double {run<1 ? CardArrival.share(run,part,of:10):1}
            func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->Path {
                Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r,style:.continuous)
            }
            func stroke(_ p:Path,_ c:Color,_ width:CGFloat=3) {
                let way=share()
                part += 1
                ctx.stroke(way<1 ? p.trimmedPath(from:0,to:way):p,with:.color(c.opacity(way)),
                           style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
            }
            func line(_ points:[CGPoint],_ c:Color,_ width:CGFloat=3) {
                var p=Path()
                p.addLines(points)
                stroke(p,c,width)
            }
            func dot(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ c:Color) {
                ctx.fill(Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2)),with:.color(c.opacity(share())))
            }
            func plate(_ p:Path,_ tint:Color) {
                ctx.fill(p,with:.color(WorkInk.plate.opacity(share())))
                stroke(p,tint,2.6)
            }
            func at(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:y)}
            switch kind {
            case .dropZone,.dropTools,.folder:
                if kind == .folder {
                    var tab=Path()
                    tab.move(to:at(26,63))
                    tab.addLine(to:at(26,23))
                    tab.addQuadCurve(to:at(36,13),control:at(26,13))
                    for point in [at(62,13),at(75,24),at(125,24)] {tab.addLine(to:point)}
                    tab.addQuadCurve(to:at(133,32),control:at(133,24))
                    tab.addLine(to:at(133,63))
                    tab.closeSubpath()
                    plate(tab,edge)
                    plate(box(40,32,80,41,6),paper)
                } else {
                    let shift=12*a
                    plate(box(54,6+shift,52,59,9),paper)
                    if kind == .dropTools {
                        line([at(65,43+shift),at(76,31+shift),at(85,39+shift),at(94,27+shift)],mark)
                        dot(70,20+shift,4,mark)
                    } else {
                        line([at(80,18+shift),at(80,39+shift)],mark,4)
                        line([at(70,30+shift),at(80,40+shift),at(90,30+shift)],mark,4)
                    }
                }
                var tray=Path()
                tray.move(to:at(21,57))
                tray.addQuadCurve(to:at(30,48),control:at(18,48))
                for point in [at(60,48),at(69,58),at(91,58),at(100,48),at(130,48)] {tray.addLine(to:point)}
                tray.addQuadCurve(to:at(139,57),control:at(142,48))
                tray.addLine(to:at(133,82))
                tray.addQuadCurve(to:at(123,90),control:at(131,90))
                tray.addLine(to:at(37,90))
                tray.addQuadCurve(to:at(27,82),control:at(29,90))
                tray.closeSubpath()
                plate(tray,edge)
                line([at(65,74),at(95,74)],kind == .folder ? mark:edge,4)
            case .apps:
                for i in 0..<4 {
                    let dx:CGFloat=i%2==0 ? -1:1
                    let dy:CGFloat=i<2 ? -1:1
                    let x=80+dx*(22+4*a),y=50+dy*(22+4*a)
                    let tone=i==3 ? mark:edge
                    if i==3 {
                        let side=16-3*a
                        stroke(box(x-side,y-side,side*2,side*2,9),tone.opacity(0.7))
                        line([at(x,y-7),at(x,y+7)],tone)
                        line([at(x-5,y+2),at(x,y+7),at(x+5,y+2)],tone)
                    } else {
                        plate(box(x-17,y-17,34,34,10),tone)
                        if i==0 {dot(x,y,7,paper)}
                        if i==1 {line([at(x-5,y-7),at(x+6,y),at(x-5,y+7),at(x-5,y-7)],paper)}
                        if i==2 {for j in -1...1 {let h:CGFloat=j==0 ? 8:4;let px=x+CGFloat(j)*6;line([at(px,y-h),at(px,y+h)],paper)}}
                    }
                }
            case .revenue:
                plate(box(22,12,116,76,11),edge)
                for y:CGFloat in [31,50,69] {
                    line([at(23,y),at(137,y)],edge,2)
                }
                for x:CGFloat in [70,105] {
                    line([at(x,13),at(x,87)],edge,2)
                }
                for x:CGFloat in [46,88,121] {dot(x,21.5,3,paper)}
                // The cell with the sum.
                line([at(115,78.5),at(128,78.5)],mark,4)
            case .photos:
                let rotation=CGAffineTransform(translationX:78,y:46).rotated(by:-0.16).translatedBy(x:-78,y:-46)
                plate(box(27,14,94,64,11).applying(rotation),edge)
                plate(box(40,24,94,64,11),edge)
                line([at(49,72),at(71,46),at(89,66),at(97,59),at(119,77)],paper,4)
                dot(108,43,9,mark)
            case .clipboard,.reminders:
                plate(box(42,13,76,79,13),edge)
                if kind == .clipboard {plate(box(63,6,34,16,5),edge)}
                else {for x:CGFloat in [60,80,100] {line([at(x,7),at(x,22)],edge,5)}}
                for n in 0..<3 {
                    let y=36+CGFloat(n)*19
                    if kind == .reminders {
                        stroke(Path(ellipseIn:CGRect(x:54,y:y-4,width:8,height:8)),edge,2)
                    }
                    line([at(kind == .reminders ? 70:57,y),at(n==2 ? 80:100,y)],paper,3)
                }
                var shackle=Path()
                shackle.addArc(center:at(111,64),radius:8,startAngle:.degrees(180),endAngle:.zero,clockwise:false)
                shackle.addLine(to:at(119,70))
                stroke(shackle,mark,4)
                plate(box(95,65,32,24,7),mark)
                dot(111,76,3,mark)
            case .reading:
                for sign:CGFloat in [-1,1] {
                    var page=Path()
                    page.move(to:at(80,30))
                    page.addQuadCurve(to:at(80+sign*58,17),control:at(80+sign*24,12))
                    page.addLine(to:at(80+sign*58,78))
                    page.addQuadCurve(to:at(80,90),control:at(80+sign*22,72))
                    page.closeSubpath()
                    plate(page,edge)
                    for y:CGFloat in [38,52,66] {
                        var rule=Path()
                        rule.move(to:at(80+sign*12,y+4))
                        rule.addQuadCurve(to:at(80+sign*43,y-2),control:at(80+sign*23,y-3))
                        stroke(rule,paper,2)
                    }
                }
                let y=8+16*a
                var ribbon=Path()
                ribbon.addLines([at(99,y),at(114,y),at(114,y+36),at(106.5,y+28),at(99,y+36)])
                ribbon.closeSubpath()
                ctx.fill(ribbon,with:.color(mark.opacity(share())))
            case .home:
                plate(box(41,38,78,50,9),edge)
                line([at(24,52),at(80,10),at(136,52)],paper,6)
                plate(box(68,54,24,34,4),mark)
                dot(85,72,2,mark)
            case .shortcut:
                for n in (0...2).reversed() {
                    let y=26+CGFloat(n)*(20+3*a)
                    var layer=Path()
                    layer.addLines([at(27,y),at(80,y-21),at(133,y),at(80,y+21)])
                    layer.closeSubpath()
                    plate(layer,n==0 ? mark:edge)
                }
            case .git,.github,.pulls:
                var branch=Path()
                branch.move(to:at(46,79))
                branch.addCurve(to:at(116,20),control1:at(47,35),control2:at(116,67))
                stroke(branch,mark,6)
                line([at(46,20),at(46,79)],paper,6)
                if kind == .github {line([at(46,20),at(80,20)],paper,6)}
                for point in [at(46,20),at(46,79),at(116,20)] {
                    let c=point.x>80 ? mark:paper
                    dot(point.x,point.y,13,c)
                    dot(point.x,point.y,7,ink)
                }
                if kind == .pulls {line([at(98,64),at(115,79),at(132,64)],mark,6)}
            case .news:
                dot(46,80,10,mark)
                for i in 1...2 {
                    var arc=Path()
                    arc.addArc(center:at(46,80),radius:CGFloat(i)*34,startAngle:.degrees(-90),endAngle:.zero,clockwise:false)
                    stroke(arc,edge,10)
                }
            case .web:
                plate(box(21,9,118,82,12),edge)
                line([at(23,34),at(137,34)],edge,3)
                for x:CGFloat in [36,50,64] {dot(x,22,3.5,edge)}
                line([at(50,63),at(110,63)],mark,5)
                line([at(94,48),at(110,63),at(94,78)],mark,5)
            case .uptime:
                for i in [0,1] {
                    let y=11+CGFloat(i)*44
                    plate(box(21,y,118,34,10),edge)
                    for x:CGFloat in [38,51,64] {dot(x,y+17,4,x==38 ? mark:edge)}
                    line([at(92,y+17),at(119,y+17)],paper,5)
                }
            default:break
            }
        }
    }
}
