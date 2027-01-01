import SwiftUI

/// The shared field with the keyboard in it from the start. It opens only after
/// a press, so it never takes the keyboard from the app a person works in.
struct WorkTypingField: View {
    let prompt: String
    @Binding var text: String
    /// Shown at the right end, for example to forget a saved address.
    var clear: (title: String, action: () -> Void)?
    let submit: () -> Void
    let cancel: () -> Void
    @FocusState private var focused: Bool
    @State private var ring = false

    var body: some View {
        HStack(spacing: 6) {
            TextField(prompt, text: $text).textFieldStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(WorkInk.white)
                .disableAutocorrection(true).focused($focused).keyboardMark($ring, focused: focused).onAppear {
                    DeskPanel.askForKeys()
                    focused = true
                }.takesCursor()
                .onSubmit(submit).onExitCommand(perform: cancel).accessibilityLabel(prompt)
            if let clear {
                Button(action: clear.action) { Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(WorkInk.gray).frame(width: 24, height: 24) }
                    .buttonStyle(ClockPressure()).help(clear.title).accessibilityLabel(clear.title)
            }
        }
        .padding(.leading, 12).padding(.trailing, clear == nil ? 12 : 4).frame(height: WidgetSize.buttonHeight)
        .background(WorkInk.plate, in: CardLook.corner(WidgetSize.buttonHeight))
        .overlay { CardLook.corner(WidgetSize.buttonHeight).strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0) }
        .widgetInput().textEntry()
    }
}

/// One new entry, typed in the place of the header.
struct WorkTypingLine: View {
    let prompt: String
    @Binding var text: String
    let submit: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            WorkTypingField(prompt: prompt, text: $text, submit: submit, cancel: cancel)
            WorkButton(orbitText("Ekle", "Add"), WorkInk.ice, size: .regular, action: submit).disabled(text.isBlank)
            WorkButton(orbitText("Vazgeç", "Cancel"), symbol: "xmark", iconOnly: true, size: .regular, action: cancel).keyboardShortcut(.cancelAction)
        }.frame(height: 32)
    }
}

/// Hangs under the field, above what the card shows, so nothing moves for it.
struct WorkTypingHint: View {
    let text: String
    let failed: Bool

    var body: some View {
        Text(verbatim: text).font(.system(size: 13, weight: .medium)).foregroundStyle(failed ? WorkInk.ember : WorkInk.gray)
            .lineLimit(2).multilineTextAlignment(.leading).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(WorkInk.plate, in: CardLook.corner(36))
    }
}

/// The card before its first entry. The same view takes the first one, and it
/// still offers the way back after the last one has left.
struct WorkTypingIntro: View {
    let kind: Kind
    /// Something hangs over the card and may be dropped.
    var active = false
    let title: String
    let text: String
    let button: String
    let prompt: String
    let hint: String
    let refused: String?
    @Binding var draft: String
    @Binding var typing: Bool
    @Binding var notice: WorkNotice?
    let submit: () -> Void
    let cancel: () -> Void
    /// The picture has drawn itself. It does not do so again on the way to the field and back.
    @State private var met = false
    @Environment(\.cardIsLive) private var live

    var body: some View {
        ZStack(alignment: .top) {
            if typing {
                WorkIntro(art: .drawing(kind, active: active), title: title, text: hint, error: refused,
                          primary: (orbitText("Ekle", "Add"), "plus", submit), enabled: !draft.isBlank,
                          secondary: (orbitText("Vazgeç", "Cancel"), nil, cancel)) {
                    WorkTypingField(prompt: prompt, text: $draft, submit: submit, cancel: cancel)
                }.transition(.opacity)
            } else {
                WorkIntro(art: .drawing(kind, active: active), title: title, text: text, primary: (button, "plus", open)).transition(.opacity)
                if let notice {
                    WorkNoticeLine(notice: notice) { self.notice = nil }.frame(height: 32).id(notice.id).transition(.opacity)
                }
            }
        }.environment(\.cardIsLive, live && !met).workChange(typing).workChange(notice?.id)
    }
    private func open() {
        notice = nil
        met = true
        typing = true
    }
}

private extension String {
    /// Nothing but spaces, or nothing at all.
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
