import SwiftUI

/// A number that changes every second. Only the digits that differ move, for a moment.
/// The numeric transition of the system blurs them and runs on long after they rest,
/// which costs more than everything else on such a card.
struct RollingDigits: View {
    let text: String
    let height: CGFloat
    var down = true
    var still = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(text.enumerated()), id: \.offset) { _, digit in
                ZStack {
                    Text(String(digit)).id(digit)
                        .transition(.asymmetric(insertion: .offset(y: (down ? -0.45 : 0.45) * height).combined(with: .opacity),
                                                removal: .offset(y: (down ? 0.45 : -0.45) * height).combined(with: .opacity)))
                }
                .animation(still ? nil : .easeOut(duration: 0.14), value: digit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}
