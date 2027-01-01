import AppKit
import Combine
import SwiftUI

/// What a removed card leaves at its place for a moment: one line that brings it back. The menu of Orbit keeps the same
/// way afterwards. The line never names the card, because its name can be a private one.
@MainActor final class ReturnLine {
    /// Long enough to read it and to reach it. It waits for as long as the pointer is on it.
    static let stay = 6.0
    private(set) static var shown: ReturnLine?
    private let window: NSPanel
    private var watch: [AnyCancellable] = []
    private var end: DispatchWorkItem?

    static func offer(at place: CGRect, on desk: Desktop) {
        shown?.leave()
        guard let undo = desk.board.undo, !desk.preferences.hidden else { return }
        shown = ReturnLine(place, desk, undo)
    }

    private init(_ place: CGRect, _ desk: Desktop, _ undo: OrbitProfile) {
        let size = CGSize(width: min(320, max(280, place.width)), height: 64)
        window = NSPanel(contentRect: CGRect(x: place.midX - size.width / 2, y: place.minY, width: size.width, height: size.height),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.becomesKeyOnlyIfNeeded = true
        window.level = DeskPanel.desktopLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = ReturnHost(rootView: ReturnFace(back: { [weak self, weak desk] in
            self?.leave()
            // Another change has its own step back. This line only takes back the removal that it belongs to.
            guard let desk, desk.board.undo == undo else { return }
            desk.undoLayout()
        }, hover: { [weak self] inside in self?.wait(inside ? nil : 2) }))
        view.sizingOptions = []
        window.contentView = view
        window.orderFrontRegardless()
        watch = [
            desk.$board.dropFirst().sink { [weak self] board in if board.undo != undo { self?.leave() } },
            desk.$preferences.dropFirst().sink { [weak self] choice in if choice.hidden { self?.leave() } }
        ]
        wait(Self.stay)
    }

    private func wait(_ seconds: Double?) {
        end?.cancel()
        end = nil
        guard let seconds, !watch.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.leave() } }
        end = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
    private func leave() {
        guard !watch.isEmpty else { return }
        watch = []
        end?.cancel()
        end = nil
        if Self.shown === self { Self.shown = nil }
        let window = window, length = CardHand.moves() ? CardLook.Pace.press.rawValue : 0
        window.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = length
            window.animator().alphaValue = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + length) {
            MainActor.assumeIsolated {
                window.orderOut(nil)
                window.contentView = nil
                window.close()
            }
        }
    }
}

/// Orbit is hardly ever the active app, and the first click already counts.
private final class ReturnHost: NSHostingView<ReturnFace> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isOpaque: Bool { false }
}

private struct ReturnFace: View {
    let back: () -> Void
    let hover: (Bool) -> Void
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var action: some View {
        Button(action: back) {
            Text(orbitText("Geri getir", "Bring back")).cardText(.label, InkColor.hex(CardLook.onAccent))
                .padding(.horizontal, 12).frame(height: 28)
                .background(InkColor.hex(CardLook.accent), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .contentShape(Rectangle())
        }.buttonStyle(CardPress())
    }
    var body: some View {
        HStack(spacing: 12) {
            Text(orbitText("Kart kaldırıldı", "Card removed")).cardText(.label, InkColor.hex(CardLook.text))
            action
        }
        .padding(.leading, 14).padding(.trailing, 6).frame(height: 40)
        .background(InkColor.hex(CardLook.raised), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false))
        .onHover(perform: hover)
        .opacity(here ? 1 : 0).offset(y: here || reduced ? 0 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            // The card leaves first, then the line comes into the free place.
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: CardLook.Pace.arrive.rawValue).delay(0.12)) { here = true }
        }
    }
}
