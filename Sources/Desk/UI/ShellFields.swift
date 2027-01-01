import SwiftUI

struct ShellHeading<Trailing:View>:View {
    let title:String
    @ViewBuilder var trailing:Trailing
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        HStack(spacing:12) {
            Text(title).font(ShellStyle.heading).tracking(CardLook.Role.figure.tracking)
                .fixedSize(horizontal:false,vertical:true)
                .foregroundStyle(ShellStyle(scheme).text)
            Spacer(minLength:0)
            trailing.fixedSize()
        }
        .padding(.horizontal,CardLook.inset).padding(.top,16).padding(.bottom,12)
    }
}

struct ShellGroup<Content:View>:View {
    let title:String
    @ViewBuilder var content:Content
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let style=ShellStyle(scheme)
        VStack(alignment:.leading,spacing:8) {
            if !title.isEmpty {
                Text(title).font(ShellStyle.section)
                    .foregroundStyle(style.text).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment:.leading,spacing:12) {content}
                .font(ShellStyle.body)
                .frame(maxWidth:.infinity,alignment:.leading)
                .padding(16)
                .background(style.panel,in:RoundedRectangle(cornerRadius:16,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:16,style:.continuous).strokeBorder(style.edge))
        }
    }
}

struct ShellRow<Content:View>:View {
    let title:String
    @ViewBuilder var content:Content
    var body:some View {
        ViewThatFits(in:.horizontal) {
            HStack(spacing:12) {
                Text(title).fixedSize()
                Spacer(minLength:0)
                content.fixedSize()
            }
            VStack(alignment:.leading,spacing:8) {
                Text(title).fixedSize(horizontal:false,vertical:true)
                content
            }
        }.frame(maxWidth:.infinity,minHeight:28,alignment:.leading)
    }
}

/// Every scale is in sight and one click away. The plate slides to the chosen one.
struct ShellScalePicker:View {
    let selection:Double
    let choose:(Double)->Void
    @Environment(\.isEnabled) private var enabled
    var body:some View {
        let format=OrbitFormat.current,name=orbitText("Ölçek","Scale")
        // A card can have a scale of its own, which is then one of the choices.
        let options=Array(Set(Metrics.scales+[selection])).sorted()
        VStack(alignment:.leading,spacing:8) {
            Text(name+" (%)")
            ViewThatFits(in:.horizontal) {
                CardSegments(options:options,selection:selection,title:{format.number($0*100)},spoken:{format.percent($0*100)},choose:choose)
                    .opacity(enabled ? 1:0.5)
                Picker(name,selection:Binding(get:{selection},set:choose)) {
                    ForEach(options,id:\.self) {Text(format.percent($0*100)).tag($0)}
                }.labelsHidden()
            }
        }.accessibilityElement(children:.contain).accessibilityLabel(name)
    }
}

/// The ring of the chosen style travels to the next one and can change its way at any time.
struct ShellFinishPicker:View {
    @Binding var selection:Finish
    @Namespace private var rings
    @State private var over:Finish?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        HStack(spacing:12) {
            ForEach(Finish.surfaces,id:\.self) {finish in
                Button {selection=finish} label:{choice(finish)}
                    .buttonStyle(CardPress()).onHover {over=$0 ? finish:over == finish ? nil:over}
                    .accessibilityLabel(finish.surfaceName)
                    .accessibilityAddTraits(selection.surface==finish ? .isSelected:[])
            }
        }
        // A key answers at once, only a click lets the ring travel.
        .animation(NSApp?.currentEvent?.type == .keyDown ? nil:CardLook.travel(reduced:reduced),value:selection.surface)
        .animation(CardLook.motion(.press,reduced:reduced),value:over)
        .accessibilityElement(children:.contain)
    }

    private func choice(_ finish:Finish)->some View {
        let style=ShellStyle(scheme),chosen=selection.surface==finish
        let shape=RoundedRectangle(cornerRadius:12,style:.continuous)
        return VStack(spacing:8) {
            specimen(finish)
                .overlay(shape.strokeBorder(over==finish ? style.muted:style.edge))
                .overlay {
                    if chosen {shape.strokeBorder(style.accent,lineWidth:2).matchedGeometryEffect(id:"ring",in:rings)}
                }
            Text(finish.surfaceName).font(ShellStyle.action).lineLimit(1).minimumScaleFactor(0.88)
                .foregroundStyle(chosen || over==finish ? style.text:style.muted)
        }.contentShape(Rectangle())
    }

    private func specimen(_ finish:Finish)->some View {
        let shape=RoundedRectangle(cornerRadius:8,style:.continuous)
        return ZStack {
            LinearGradient(colors:[.rgb(0x50456d),.rgb(0x274954),.rgb(0x1f3346)],
                           startPoint:.bottomLeading,endPoint:.topTrailing)
            HStack(spacing:6) {
                Image(systemName:"timer").font(.system(size:13,weight:.medium))
                Text("25:00").monospacedDigit().font(.system(size:17,weight:.medium))
            }
            .foregroundStyle(.white).minimumScaleFactor(0.8).lineLimit(1)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(finish == .dusk || opaque ? Color.rgb(CardLook.ground):
                        finish == .clear ? .clear:Color.white.opacity(0.13),in:shape)
            .overlay(shape.strokeBorder(finish == .liquid && !opaque ? .white.opacity(0.25):.clear))
            .padding(8)
        }.frame(height:60).clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))
    }
}
