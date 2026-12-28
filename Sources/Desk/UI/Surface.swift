import SwiftUI

/// Material is intentionally neutral. In the desktop panel, the actual
/// wallpaper is visible through the low-alpha layers without a captured copy.
struct WidgetSurface<Content: View>: View {
    let size: CGSize
    let style: Finish
    var bright = false
    var shadow = true
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var density
    private var rim: RoundedRectangle {
        RoundedRectangle(cornerRadius: Metrics.radius(size),style: .continuous)
    }
    var body: some View {
        let mode = opaque ? Finish.dusk : style.surface
        ZStack {
            if shadow && mode != .clear {
                SurfaceShadow(size: size, style:mode)
            }
            ZStack {
                if mode == .dusk {
                    rim.fill(LinearGradient(colors: [.rgb(0x101116),.rgb(0x0d0e12)],startPoint:.top,endPoint:.bottom))
                    rim.strokeBorder(.white.opacity(0.06),lineWidth:1/max(1,density))
                } else if mode == .liquid {
                    satin
                }
                content.frame(width:size.width,height:size.height)
                    .opacity(mode == .clear ? 0.91 : 1)
                    .shadow(color: .black.opacity(mode == .clear ? 0.31 : mode == .liquid ? 0.14 : 0), radius: mode == .clear ? 2.1 : 1.35, y: mode == .clear ? 1.4 : 1)
            }
            .frame(width:size.width,height:size.height)
            .clipShape(rim)
        }
        .frame(width:size.width,height:size.height)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(Metrics.white)
        .tint(Metrics.blue)
        .animation(reduced ? nil : .easeInOut(duration: 0.2),value: mode)
    }
    private var satin: some View {
        let edge = Gradient(stops: [
            .init(color:.white.opacity(bright ? 0.76 : 0.46),location:0),
            .init(color:.white.opacity(0.23),location:0.09),
            .init(color:.white.opacity(0.10),location:0.56),
            .init(color:.white.opacity(0.18),location:0.91),
            .init(color:.white.opacity(bright ? 0.46 : 0.28),location:1)
        ])
        return ZStack {
            rim.fill(LinearGradient(colors: [.white.opacity(bright ? 0.145 : 0.10),.white.opacity(0.03),.white.opacity(0.052)],startPoint:.top,endPoint:.bottom))
            rim.fill(.black.opacity(0.032))
            rim.strokeBorder(LinearGradient(gradient:edge,startPoint:.top,endPoint:.bottom),lineWidth:1)
            rim.strokeBorder(LinearGradient(colors:[.white.opacity(0.16),.white.opacity(0.04),.clear],startPoint:.leading,endPoint:.trailing),lineWidth:1)
            rim.inset(by: 2.2).strokeBorder(LinearGradient(colors: [.white.opacity(bright ? 0.26 : 0.15), .clear, .clear, .black.opacity(0.14)],startPoint:.top,endPoint:.bottom),lineWidth:2).blur(radius:2.2)
            rim.inset(by: 2).strokeBorder(LinearGradient(stops:[.init(color:.clear, location:0.8), .init(color:.white.opacity(0.12),location:1)],startPoint:.top,endPoint:.bottom),lineWidth:1).blur(radius:0.85)
        }.allowsHitTesting(false)
    }
}

struct SurfaceShadow: View {
    let size: CGSize
    let style: Finish
    var body: some View {
        let inset: CGFloat = 28
        Canvas { context, canvasSize in
            let bounds = CGRect(origin: .zero, size: canvasSize)
            let shape = RoundedRectangle(cornerRadius:Metrics.radius(size),style:.continuous)
                .path(in:bounds.insetBy(dx: inset, dy: inset))
            var outside = Path(bounds)
            outside.addPath(shape)
            context.clip(to: outside,style:FillStyle(eoFill:true))
            context.addFilter(.shadow(color: Color.rgb(0x0c0725).opacity(style == .dusk ? 0.32 : 0.235), radius: 9, x:0,y:5))
            context.addFilter(.shadow(color:.black.opacity(0.16), radius: 2.25, x:0,y:2))
            context.fill(shape,with:.color(.black))
        }
        .frame(width: size.width + inset*2, height:size.height + inset*2)
        .frame(width:size.width,height:size.height)
        .allowsHitTesting(false)
    }
}
