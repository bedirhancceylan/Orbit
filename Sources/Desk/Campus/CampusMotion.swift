import SwiftUI

/// One part of a card that comes with a wave: it appears and rises a little. The lead is the first part.
private struct PartArrival:ViewModifier,Animatable {
    var run:Double
    let index:Int
    let count:Int
    var animatableData:Double { get {run} set {run=newValue} }
    func body(content:Content) -> some View {
        let share=CardArrival.share(run,index,of:count)
        content.opacity(share).offset(y:CGFloat(8*(1-share)))
    }
}

extension EnvironmentValues {
    /// Where the arrival of a card stands, for a face that is drawn by a surface between both.
    @Entry var campusRun = 1.0
}

extension View {
    /// `run` is where the arrival of the card stands.
    func arrives(_ run:Double,_ index:Int,of count:Int) -> some View {modifier(PartArrival(run:run,index:index,count:count))}
}

/// Everything up to a share of the width, or the rest of it. As a mask it lets something draw itself from left to right.
struct PartShape:Shape {
    var share:Double
    var rest=false
    var animatableData:Double { get {share} set {share=newValue} }
    func path(in rect:CGRect) -> Path {
        let cut=rect.minX+rect.width*CGFloat(min(1,max(0,share)))
        return Path(rest ? CGRect(x:cut,y:rect.minY,width:rect.maxX-cut,height:rect.height)
                         : CGRect(x:rect.minX,y:rect.minY,width:cut-rect.minX,height:rect.height))
    }
}

/// A button with words on a card: a quiet plate, or the accent for the one main action. White that is nearly clear gives
/// the plate its tone on the dark face and on glass.
struct PlateButton:ButtonStyle {
    var main=false
    var height:CGFloat=28
    func makeBody(configuration:Configuration) -> some View {Plate(configuration:configuration,main:main,height:height)}

    private struct Plate:View {
        let configuration:ButtonStyleConfiguration
        let main:Bool
        let height:CGFloat
        @State private var over=false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduced
        private var ground:Color {
            if main {return InkColor.hex(CardLook.accent).opacity(over ? 0.88:1)}
            return .white.opacity(over ? 0.14:0.07)
        }
        var body:some View {
            let pressed=configuration.isPressed
            configuration.label.font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.85)
                .foregroundStyle(InkColor.hex(main ? CardLook.onAccent:CardLook.text))
                .padding(.horizontal,12).frame(height:height)
                .background(ground,in:RoundedRectangle(cornerRadius:height<32 ? 9:12,style:.continuous))
                .contentShape(Rectangle()).opacity(!enabled ? 0.42:pressed && reduced ? 0.74:1)
                .scaleEffect(pressed && !reduced ? 0.97:1)
                .animation(CardLook.motion(.press,reduced:reduced),value:pressed)
                .animation(CardLook.motion(.press,reduced:reduced),value:over)
                .onHover {over=$0}
        }
    }
}

/// The circle of a task. Its check draws itself, and goes back the same way.
struct TaskMark:View {
    let done:Bool
    var side:CGFloat=22
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let p=SystemPalette(scheme)
        ZStack {
            Circle().strokeBorder(Color.primary.opacity(0.62),lineWidth:1.5).opacity(done ? 0:1)
            Circle().fill(p.mint).scaleEffect(done ? 1:0.96).opacity(done ? 1:0)
            CheckMark().trim(from:0,to:done ? 1:0)
                .stroke(p.onMint,style:.init(lineWidth:side/11,lineCap:.round,lineJoin:.round))
                .frame(width:side*0.44,height:side*0.34)
        }.frame(width:side,height:side).animation(CardLook.motion(.change,reduced:reduced),value:done).accessibilityHidden(true)
    }
}

/// The words of a task. The line of a finished one runs through them right after the check, over all their lines at once.
struct TaskTitle:View {
    let text:String
    let done:Bool
    var lines=2
    @Environment(\.accessibilityReduceMotion) private var reduced
    private func words(_ struck:Bool) -> some View {
        Text(text).font(CardLook.Role.title.font).strikethrough(struck).lineLimit(lines).minimumScaleFactor(0.9)
            .multilineTextAlignment(.leading).foregroundStyle(InkColor.hex(struck ? CardLook.quiet:CardLook.text))
    }
    var body:some View {
        ZStack(alignment:.topLeading) {
            words(false).mask {PartShape(share:done ? 1:0,rest:true).fill(.black)}
            words(true).mask {PartShape(share:done ? 1:0).fill(.black)}.accessibilityHidden(true)
        }.animation(CardLook.motion(.arrive,reduced:reduced)?.delay(0.08),value:done)
    }
}

/// One step for every task, filled for each finished one. They fill one after the other.
struct TaskSteps:Shape {
    static let gap:CGFloat=4
    var done:Double
    var run=1.0
    let count:Int
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(done,run)}
        set {(done,run)=(newValue.first,newValue.second)}
    }
    func path(in rect:CGRect) -> Path {
        var path=Path()
        guard count>0 else {return path}
        let width=(rect.width-Self.gap*CGFloat(count-1))/CGFloat(count)
        for i in 0..<count {
            let share=min(1,max(0,done-Double(i)))*CardArrival.share(run,i,of:count)
            guard share>0 else {continue}
            let box=CGRect(x:rect.minX+CGFloat(i)*(width+Self.gap),y:rect.minY,width:width,height:rect.height)
            let step=Path(roundedRect:box,cornerRadius:rect.height/2)
            path.addPath(share<1 ? step.intersection(Path(CGRect(x:box.minX,y:box.minY,width:width*CGFloat(share),height:box.height))):step)
        }
        return path
    }
}
