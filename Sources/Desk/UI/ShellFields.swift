import SwiftUI

struct ShellHeading<Trailing:View>:View {
    let title:String
    @ViewBuilder var trailing:Trailing
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        HStack(spacing:14) {
            Text(title).font(.system(size:23,weight:.bold)).tracking(-0.4)
                .fixedSize(horizontal:false,vertical:true)
                .foregroundStyle(ShellStyle(scheme).text)
            Spacer(minLength:0)
            trailing.fixedSize()
        }
        .padding(.horizontal,22).padding(.top,19).padding(.bottom,14)
    }
}

struct ShellGroup<Content:View>:View {
    let title:String
    @ViewBuilder var content:Content
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let style=ShellStyle(scheme)
        VStack(alignment:.leading,spacing:9) {
            if !title.isEmpty {
                Text(title).font(.system(size:15,weight:.semibold))
                    .foregroundStyle(style.text).accessibilityAddTraits(.isHeader)
            }
            VStack(alignment:.leading,spacing:12) {content}
                .font(ShellStyle.body)
                .frame(maxWidth:.infinity,alignment:.leading)
                .padding(14)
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
            HStack(spacing:10) {
                Text(title).fixedSize()
                Spacer(minLength:0)
                content.fixedSize()
            }
            VStack(alignment:.leading,spacing:7) {
                Text(title).fixedSize(horizontal:false,vertical:true)
                content
            }
        }.frame(maxWidth:.infinity,minHeight:28,alignment:.leading)
    }
}

struct ShellFinishPicker:View {
    @Binding var selection:Finish
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body:some View {
        let style=ShellStyle(scheme)
        HStack(spacing:10) {
            ForEach(Finish.surfaces,id:\.self) {finish in
                let chosen=selection.surface==finish
                Button {selection=finish} label:{
                    VStack(spacing:7) {
                        specimen(finish)
                            .overlay(RoundedRectangle(cornerRadius:13,style:.continuous)
                                .strokeBorder(chosen ? style.accent:style.edge,lineWidth:chosen ? 2:1))
                        HStack(spacing:4) {
                            if chosen {Image(systemName:"checkmark").font(.system(size:10,weight:.bold))}
                            Text(finish.surfaceName).lineLimit(1).minimumScaleFactor(0.88)
                        }
                        .font(.system(size:12,weight:chosen ? .semibold:.medium))
                        .foregroundStyle(chosen ? style.accent:style.text)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(finish.surfaceName)
                .accessibilityAddTraits(chosen ? .isSelected:[])
            }
        }.accessibilityElement(children:.contain)
    }

    private func specimen(_ finish:Finish)->some View {
        let shape=RoundedRectangle(cornerRadius:11,style:.continuous)
        return ZStack {
            LinearGradient(colors:[.rgb(0x50456d),.rgb(0x274954),.rgb(0x1f3346)],
                           startPoint:.bottomLeading,endPoint:.topTrailing)
            HStack(spacing:6) {
                Image(systemName:"timer").font(.system(size:13,weight:.medium))
                Text("25:00").monospacedDigit().font(.system(size:18,weight:.semibold,design:.rounded))
            }
            .foregroundStyle(.white).minimumScaleFactor(0.8).lineLimit(1)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(finish == .dusk || opaque ? Color.rgb(CardLook.ground):
                        finish == .clear ? .clear:Color.white.opacity(0.13),in:shape)
            .overlay(shape.strokeBorder(finish == .liquid && !opaque ? .white.opacity(0.25):.clear))
            .padding(7)
        }.frame(height:57).clipShape(RoundedRectangle(cornerRadius:13,style:.continuous))
    }
}
