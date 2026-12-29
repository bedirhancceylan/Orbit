import SwiftUI

/// Optional, scalable mark. OrbitHub already supplies OrbitMark.icon.
struct OrbitSymbol: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.withCGContext { c in
                c.translateBy(x: (size.width - side) / 2, y: (size.height + side) / 2)
                c.scaleBy(x: side / 1024, y: -side / 1024)
                OrbitMark.draw(c, small: side <= 64)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Orbit")
    }
}
