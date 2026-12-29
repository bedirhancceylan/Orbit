import SwiftUI

/// Window chrome stays separate from the user's widget finish.
struct ShellStyle {
    let dark:Bool
    init(_ scheme:ColorScheme) {dark=scheme == .dark}
    var window:Color {.rgb(dark ? 0x17191e:0xf5f6f8)}
    var sidebar:Color {.rgb(dark ? 0x20232a:0xebedf1)}
    var panel:Color {.rgb(dark ? 0x252932:0xffffff)}
    var input:Color {.rgb(dark ? 0x14161b:0xffffff)}
    var text:Color {.rgb(dark ? 0xf7f9fc:0x151920)}
    var muted:Color {.rgb(dark ? 0xbbc2cf:0x505969)}
    var accent:Color {.rgb(dark ? 0x91f5d2:0x096b58)}
    var onAccent:Color {.rgb(dark ? 0x0d211c:0xffffff)}
    var cyan:Color {.rgb(dark ? 0x65e7e1:0x006d72)}
    var violet:Color {.rgb(dark ? 0xc0a8ff:0x6b42b9)}
    var gold:Color {.rgb(dark ? 0xffc872:0x915000)}
    var warning:Color {.rgb(dark ? 0xffb565:0x904107)}
    var danger:Color {.rgb(dark ? 0xff958d:0xb62b24)}
    var edge:Color {text.opacity(dark ? 0.13:0.11)}
    var hover:Color {text.opacity(dark ? 0.08:0.06)}
    var scrim:Color {Color.rgb(dark ? 0x05070a:0x11161f).opacity(dark ? 0.54:0.32)}
    static let heading=Font.system(size:28,weight:.bold)
    static let section=Font.system(size:18,weight:.semibold)
    static let action=Font.system(size:13,weight:.semibold)
    static let body=Font.system(size:13)
}

struct ShellButton:ButtonStyle {
    enum Treatment {case primary,secondary,quiet,icon}
    var treatment:Treatment
    init(_ treatment:Treatment = .secondary) {self.treatment=treatment}
    func makeBody(configuration:Configuration) -> some View {
        Content(configuration:configuration,treatment:treatment)
    }

    private struct Content:View {
        let configuration:ButtonStyleConfiguration
        let treatment:Treatment
        @State private var hover=false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduce
        @Environment(\.colorScheme) private var scheme
        var body:some View {
            let style=ShellStyle(scheme)
            let prominent=treatment == .primary
            let highlighted=enabled && (hover || configuration.isPressed)
            let fill=prominent ? style.accent:treatment == .secondary ? style.hover:Color.clear
            let shape=RoundedRectangle(cornerRadius:10,style:.continuous)
            configuration.label
                .font(ShellStyle.action)
                .foregroundStyle(prominent ? style.onAccent:treatment == .quiet ? style.accent:style.text)
                .padding(.horizontal,treatment == .icon ? 0:treatment == .quiet ? 6:12)
                .frame(minWidth:32,minHeight:32)
                .background(fill,in:shape)
                .overlay {
                    shape.fill(highlighted ? style.text.opacity(configuration.isPressed ? 0.15:0.07):Color.clear)
                    shape.strokeBorder(focused ? style.accent:Color.clear,lineWidth:2)
                }
                .contentShape(shape)
                .opacity(enabled ? 1:0.67)
                .onHover {hover=$0}
                .animation(reduce ? nil:.easeOut(duration:0.13),value:hover)
                .animation(reduce ? nil:.easeOut(duration:0.09),value:configuration.isPressed)
        }
    }
}
