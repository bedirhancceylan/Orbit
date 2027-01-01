import SwiftUI

/// The surface owns one clip. Its detached shadow only draws outside it.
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
        RoundedRectangle(cornerRadius: WidgetSize.radius,style: .continuous)
    }
    var body: some View {
        let mode = opaque ? Finish.dusk : style.surface
        ZStack {
            if shadow && mode != .clear {
                SurfaceShadow(size: size, style:mode)
            }
            ZStack {
                if mode == .dusk {
                    Color.rgb(CardLook.ground)
                } else if mode == .liquid {
                    DesktopTint()
                    rim.strokeBorder(.white.opacity(bright ? 0.20 : 0.16),lineWidth:1/max(1,density))
                }
                content.frame(width:size.width,height:size.height)
                    .shadow(color: .black.opacity(mode == .clear ? 0.67 : 0), radius: mode == .clear ? 2.1 : 1.35, y: mode == .clear ? 1.4 : 1)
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
}

/// The edge of a card for somebody who asked macOS for more contrast. Without it a dark card ends nowhere on a dark desktop.
struct CardEdge: View {
    @ObservedObject var tile: Tile
    @Environment(\.colorSchemeContrast) private var contrast
    /// Only a card without a panel and without a black face can have the light finish.
    nonisolated static func ink(light: Bool) -> Int { light ? CardLook.Light.quiet : CardLook.quiet }
    var body: some View {
        if contrast == .increased {
            RoundedRectangle(cornerRadius: tile.cardRadius, style: .continuous)
                .strokeBorder(InkColor.hex(Self.ink(light: tile.finish == .pearl && tile.panel == nil && tile.inkDesign == nil)), lineWidth: 1)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct SurfaceShadow: View {
    let size: CGSize
    let style: Finish
    var body: some View {
        let inset: CGFloat = 28
        Canvas { context, canvasSize in
            let bounds = CGRect(origin: .zero, size: canvasSize)
            let shape = RoundedRectangle(cornerRadius:WidgetSize.radius,style:.continuous)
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
