import SwiftUI

/// Window chrome stays separate from the user's widget finish. It has the greys, the accent and the roles of the cards.
struct ShellStyle {
    let dark:Bool
    init(_ scheme:ColorScheme) {dark=scheme == .dark}
    /// A little above the ground of a card, so that the examples stand out on it.
    var window:Color {.rgb(dark ? 0x141517:0xf5f6f8)}
    var sidebar:Color {.rgb(dark ? CardLook.raised:0xebedf1)}
    var panel:Color {.rgb(dark ? CardLook.track:0xffffff)}
    var input:Color {.rgb(dark ? CardLook.ground:0xffffff)}
    /// A button, the plate of a choice and a row under the pointer. One step above a panel.
    var control:Color {.rgb(dark ? CardLook.active:0xe4e9f1)}
    /// The plate under the open page of the side list. In the light it is white, like the one of the choices on a card.
    var plate:Color {dark ? control:panel}
    var text:Color {.rgb(dark ? CardLook.text:0x151920)}
    var muted:Color {.rgb(dark ? CardLook.quiet:0x505969)}
    var accent:Color {.rgb(dark ? CardLook.accent:0x096b58)}
    var onAccent:Color {.rgb(dark ? CardLook.onAccent:0xffffff)}
    var warning:Color {.rgb(dark ? CardLook.caution:0x904107)}
    var danger:Color {.rgb(dark ? CardLook.critical:0xb62b24)}
    var edge:Color {text.opacity(dark ? 0.10:0.11)}
    var scrim:Color {Color.rgb(dark ? 0x05070a:0x11161f).opacity(dark ? 0.54:0.32)}
    static let heading=CardLook.Role.figure.font
    static let section=CardLook.Role.title.font
    static let action=CardLook.Role.label.font
    static let note=CardLook.Role.note.font
    /// Sentences that are read in a window. A card has no room for them.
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
            let fill=prominent ? style.accent:treatment == .secondary ? style.control:Color.clear
            let shape=RoundedRectangle(cornerRadius:10,style:.continuous)
            configuration.label
                .font(ShellStyle.action)
                .foregroundStyle(prominent ? style.onAccent:treatment == .quiet ? style.accent:style.text)
                .padding(.horizontal,treatment == .icon ? 0:treatment == .quiet ? 8:12)
                .frame(minWidth:32,minHeight:32)
                .background(fill,in:shape)
                .overlay {
                    shape.fill(highlighted ? style.text.opacity(configuration.isPressed ? 0.14:0.08):Color.clear)
                    shape.strokeBorder(focused ? style.accent:Color.clear,lineWidth:2)
                }
                .contentShape(shape)
                .scaleEffect(configuration.isPressed && !reduce ? 0.97:1)
                .opacity(enabled ? 1:0.67)
                .onHover {hover=$0}
                .animation(CardLook.motion(.press,reduced:reduce),value:hover)
                .animation(CardLook.motion(.press,reduced:reduce),value:configuration.isPressed)
        }
    }
}

/// A large part that can be pressed, like a category or a source. It rises by one step under the pointer.
struct ShellPlate:ButtonStyle {
    var radius:CGFloat=12
    /// A row that lies on a panel already has no surface of its own until the pointer comes.
    var bare=false
    func makeBody(configuration:Configuration) -> some View {
        Content(configuration:configuration,radius:radius,bare:bare)
    }

    private struct Content:View {
        let configuration:ButtonStyleConfiguration
        let radius:CGFloat
        let bare:Bool
        @State private var hover=false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduce
        @Environment(\.colorScheme) private var scheme
        var body:some View {
            let style=ShellStyle(scheme)
            let raised=enabled && (hover || configuration.isPressed)
            let rest=bare ? Color.clear:style.panel
            let shape=RoundedRectangle(cornerRadius:radius,style:.continuous)
            configuration.label
                .background(raised ? style.control:rest,in:shape)
                .overlay(shape.strokeBorder(focused ? style.accent:Color.clear,lineWidth:2))
                .contentShape(shape)
                .scaleEffect(configuration.isPressed && !reduce ? 0.97:1)
                .onHover {hover=$0}
                .animation(CardLook.motion(.press,reduced:reduce),value:raised)
                .animation(CardLook.motion(.press,reduced:reduce),value:configuration.isPressed)
        }
    }
}

/// One of several lines that come to a window as a wave. `run` is the one of `Arriving`, so examples and pictures show the end.
struct ShellWave:ViewModifier,Animatable {
    var run:Double
    let index:Int
    let count:Int
    var animatableData:Double {
        get {run}
        set {run=newValue}
    }
    func body(content:Content)->some View {
        let share=CardArrival.share(run,index,of:count)
        return content.opacity(share).offset(y:8*(1-share))
    }
}
