import SwiftUI

// Parts that only the text cards share: note, quote, comparison and command output.

/// The sides behind which a text goes on.
struct WorkEdges: Equatable {
    var top = false
    var bottom = false
    var leading = false
    var trailing = false
}

extension WorkEdges {
    init(_ place: ScrollGeometry) {
        let x = place.contentOffset.x + place.contentInsets.leading, y = place.contentOffset.y + place.contentInsets.top
        self.init(top: y > 1, bottom: y + place.containerSize.height < place.contentSize.height - 1,
                  leading: x > 1, trailing: x + place.containerSize.width < place.contentSize.width - 1)
    }
}

/// `workEdgeFade` serves one SwiftUI scroll view with two equal edges. The text view
/// of a note, a list that jumps to a line at its upper edge and an output that is
/// also too wide each need a little more. The look is the same.
private struct WorkFade: ViewModifier {
    let edges: WorkEdges
    let top: CGFloat
    func body(content: Content) -> some View {
        content.mask {
            VStack(spacing: 0) {
                strip(edges.top, .bottom, .top).frame(height: top)
                Rectangle()
                strip(edges.bottom, .top, .bottom).frame(height: 16)
            }.mask {
                HStack(spacing: 0) {
                    strip(edges.leading, .trailing, .leading).frame(width: 16)
                    Rectangle()
                    strip(edges.trailing, .leading, .trailing).frame(width: 16)
                }
            }
        }
    }
    private func strip(_ on: Bool, _ inner: UnitPoint, _ outer: UnitPoint) -> LinearGradient {
        LinearGradient(colors: [.black, .black.opacity(on ? 0 : 1)], startPoint: inner, endPoint: outer)
    }
}

/// Short work shows no spinner and changes no button, so nothing flickers.
private struct WorkSlow: ViewModifier {
    let busy: Bool
    @Binding var slow: Bool
    func body(content: Content) -> some View {
        content.task(id: busy) {
            guard busy else { slow = false; return }
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { slow = true }
        }
    }
}

extension View {
    func workFade(_ edges: WorkEdges, top: CGFloat = 16) -> some View { modifier(WorkFade(edges: edges, top: top)) }
    /// `slow` turns on once the work has taken longer than 0.2 seconds.
    func workSlow(_ busy: Bool, _ slow: Binding<Bool>) -> some View { modifier(WorkSlow(busy: busy, slow: slow)) }
}

/// A field for several lines: a quiet plate, a prompt while it is empty and a ring
/// while it has the keyboard.
struct WorkTextArea: View {
    /// Always spoken. With `titled` it also stands above the text.
    let label: String
    let prompt: String
    @Binding var text: String
    var titled = false
    var font = Font.system(size: 15)
    /// Takes the keyboard as soon as it appears.
    var opens = false
    /// Escape leaves the field. This happens in addition.
    var leave: () -> Void = {}
    @FocusState private var focused: Bool
    @State private var ring = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if titled { Text(verbatim: label).workType(12, WorkInk.gray, .semibold).padding(.leading, 4).accessibilityHidden(true) }
            TextEditor(text: $text).scrollContentBackground(.hidden).font(font).foregroundStyle(WorkInk.white)
                .focused($focused).keyboardMark($ring, focused: focused).takesCursor(opens).widgetInput().takesKeys().textEntry()
                .onExitCommand { focused = false; leave() }
                .accessibilityLabel(label).accessibilityHint(prompt)
                .overlay(alignment: .topLeading) {
                    // The text of the editor starts five points inside its frame.
                    if text.isEmpty {
                        Text(verbatim: prompt).font(font).foregroundStyle(WorkInk.gray).lineLimit(2).padding(.leading, 5)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
        }
        .padding(8).background(WorkInk.plate, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0).allowsHitTesting(false) }
        .onAppear {
            guard opens else { return }
            DeskPanel.askForKeys()
            focused = true
        }
    }
}
