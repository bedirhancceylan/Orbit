import SwiftUI
import QuartzCore

/// One finite, silent sequence. Only the overlay subscribes to frame updates.
struct OrbitOpening: View {
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: CFTimeInterval?
    var body: some View {
        Group {
            if reduceMotion {
                Color.clear.onAppear(perform: finish)
            } else {
                TimelineView(.animation) { _ in
                    OrbitLaunchFrame(elapsed: start.map { CACurrentMediaTime() - $0 } ?? 0)
                }
                .task {
                    start = CACurrentMediaTime()
                    do { try await Task.sleep(for:.seconds(OrbitLaunchFrame.duration)) }
                    catch { return }
                    if !Task.isCancelled { finish() }
                }
            }
        }
        .accessibilityHidden(true)
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
    }
}

struct OrbitLaunchFrame: View {
    static let duration = 0.82
    let elapsed: Double

    private func ramp(_ from: Double, _ to: Double) -> Double {
        let f = min(1,max(0,(elapsed-from)/(to-from)))
        return f*f*(3-2*f)
    }
    var body: some View {
        let reveal=ramp(0.54,Self.duration)
        let arrive=ramp(0,0.37)
        let word=ramp(0.12,0.43)
        ZStack {
            Color.rgb(0x14161e)
            VStack(spacing:9) {
                OrbitSymbol().frame(width:144,height:144)
                    .rotationEffect(.degrees(-11*(1-arrive)))
                    .scaleEffect(0.74+0.26*arrive)
                    .opacity(arrive)
                Text("Orbit").font(.system(size:41,weight:.bold,design:.rounded))
                    .foregroundStyle(.white).opacity(word).offset(y:8*(1-word))
            }.scaleEffect(1+0.04*reveal)
        }.opacity(1-reveal)
    }
}
