import SwiftUI
import Metal

struct SceneMotion: Equatable {
    let visible: Bool
    let awake: Bool
    let reduced: Bool
    let lowPower: Bool
    let paused: Bool
    var canAnimate: Bool { visible && awake && !reduced && !lowPower && !paused }
    static let supports3D = MTLCreateSystemDefaultDevice() != nil
}

/// Static equivalent when no Metal device is available. The SwiftUI controls
/// and the actual clock/player remain mounted outside the illustration.
struct SceneStill: View {
    let kind: Kind
    var diameter: CGFloat = 152
    private var symbol: String {
        switch kind {
        case .landscape: return "house.and.flag.fill"
        case .mac: return "laptopcomputer"
        case .hourglass: return "hourglass"
        default: return "hifispeaker.2.fill"
        }
    }
    var body: some View {
        ZStack {
            Circle().fill(.primary.opacity(0.05)).frame(width:diameter,height:diameter)
            Image(systemName:symbol).font(.system(size:diameter*74/152,weight:.medium))
                .symbolRenderingMode(.hierarchical)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).accessibilityHidden(true)
    }
}
