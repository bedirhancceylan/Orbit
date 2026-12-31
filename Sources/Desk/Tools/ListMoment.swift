import SwiftUI

/// Reads the time again when a word of the card changes its meaning: on a new
/// day and at the one moment that the card names. Nothing repeats. A card that
/// is out of sight waits and catches up when it returns.
private struct ListMoment: ViewModifier {
    @Binding var now: Date
    let next: Date?
    let live: Bool
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .background { if live { MeterVisibility(visible: $visible) } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                if live { now = .now }
            }
            .task(id: live && visible ? next : nil) {
                guard live, visible else { return }
                now = .now
                guard let next else { return }
                while next > .now {
                    // A date can lie far beyond what a clock can wait for in one go.
                    do { try await Task.sleep(for: .seconds(min(86_400, next.timeIntervalSinceNow + 0.5))) } catch { return }
                }
                now = .now
            }
    }
}

extension View {
    /// `next` is the moment at which something on the card becomes late or old.
    func listMoment(_ now: Binding<Date>, next: Date?, live: Bool) -> some View { modifier(ListMoment(now: now, next: next, live: live)) }
}
