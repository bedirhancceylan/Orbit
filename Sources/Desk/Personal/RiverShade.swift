import SwiftUI

/// Fixed contrast beds. In the wide catalog the labels are farther apart.
struct RiverShade: View {
    var compact = false
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let enhanced = opaque || contrast == .increased
        let ink = Color(red: 0.01, green: 0.03, blue: 0.09)
        LinearGradient(stops: [
            .init(color: ink.opacity(enhanced ? 1 : 0.83), location: 0),
            .init(color: ink.opacity(enhanced ? 0.94 : 0.71), location: compact ? 0.16 : 0.12),
            .init(color: .clear, location: compact ? 0.29 : 0.22),
            .init(color: .clear, location: 0.63),
            .init(color: ink.opacity(enhanced ? 0.98 : 0.83), location: compact ? 0.79 : 0.76),
            .init(color: ink.opacity(0.97), location: 1)
        ], startPoint: .top, endPoint: .bottom)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
