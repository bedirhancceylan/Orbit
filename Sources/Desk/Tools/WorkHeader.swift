import SwiftUI

/// One short message of a card. It takes the place of the header for a while,
/// so nothing below it moves.
struct WorkNotice: Identifiable {
    enum Tone { case plain, good, bad }
    let id = UUID()
    let text: String
    let tone: Tone
    let button: String?
    let seconds: Double
    let action: () -> Void

    private init(_ text: String, _ tone: Tone, _ seconds: Double, button: String? = nil, action: @escaping () -> Void = {}) {
        self.text = text
        self.tone = tone
        self.seconds = seconds
        self.button = button
        self.action = action
    }
    /// Something was taken away and can come back.
    static func undo(_ text: String, _ action: @escaping () -> Void) -> WorkNotice {
        .init(text, .plain, 6, button: orbitText("Geri al", "Undo"), action: action)
    }
    static func done(_ text: String) -> WorkNotice { .init(text, .good, 3) }
    static func failed(_ text: String, button: String? = nil, action: @escaping () -> Void = {}) -> WorkNotice {
        .init(text, .bad, 10, button: button, action: action)
    }
}

/// The top of a tool card: a name, a detail and at most two round buttons.
/// 32 points high, with a detail 36, on a wide card without buttons 28.
struct WorkHeader<Trailing: View>: View {
    enum Role { case title, label }
    let title: String
    var detail: Text?
    var role = Role.title
    var middle = false
    var symbol: String?
    var tint = WorkInk.white
    /// The whole name opens something, for example the choice of a place.
    var open: (() -> Void)?
    var hint: String?
    @Binding var notice: WorkNotice?
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workWide) private var wide

    init(_ title: String, detail: Text? = nil, role: Role = .title, middle: Bool = false, symbol: String? = nil, tint: Color = WorkInk.white, hint: String? = nil,
         open: (() -> Void)? = nil, notice: Binding<WorkNotice?> = .constant(nil), @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.detail = detail
        self.role = role
        self.middle = middle
        self.symbol = symbol
        self.tint = tint
        self.hint = hint
        self.open = open
        _notice = notice
        self.trailing = trailing
    }
    private var height: CGFloat { detail != nil ? 36 : Trailing.self == EmptyView.self && wide ? 28 : 32 }

    var body: some View {
        ZStack {
            if let notice {
                WorkNoticeLine(notice: notice) { self.notice = nil }.id(notice.id).transition(.opacity)
            } else {
                HStack(spacing: 8) {
                    if let open {
                        Button(action: open) { name }.buttonStyle(ClockPressure()).help(hint ?? title).accessibilityLabel(hint ?? title)
                    } else {
                        name.help(hint ?? title).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    }
                    trailing()
                }.transition(.opacity)
            }
        }
        .frame(height: height)
        .animation(still || reduced ? nil : .easeOut(duration: 0.18), value: notice?.id)
    }
    private var name: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint) }
                Text(verbatim: title).workType(role == .label ? 15 : wide ? 16 : 17, role == .label && symbol == nil ? WorkInk.gray : WorkInk.white, role == .label ? .semibold : .bold, minimum: 0.9)
                    .truncationMode(middle ? .middle : .tail)
                if open != nil { Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(WorkInk.gray) }
            }
            if let detail { detail.workType(12, WorkInk.gray, minimum: 0.92).monospacedDigit() }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}

extension WorkHeader where Trailing == EmptyView {
    init(_ title: String, detail: Text? = nil, role: Role = .title, middle: Bool = false, symbol: String? = nil, tint: Color = WorkInk.white, hint: String? = nil,
         open: (() -> Void)? = nil, notice: Binding<WorkNotice?> = .constant(nil)) {
        self.init(title, detail: detail, role: role, middle: middle, symbol: symbol, tint: tint, hint: hint, open: open, notice: notice) { EmptyView() }
    }
}

private struct WorkWideKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Set by the wide tool cards. Their titles are a little smaller.
    var workWide: Bool {
        get { self[WorkWideKey.self] }
        set { self[WorkWideKey.self] = newValue }
    }
}

struct WorkNoticeLine: View {
    let notice: WorkNotice
    let end: () -> Void
    @State private var held = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: notice.text).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
                .lineLimit(2).minimumScaleFactor(0.9).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(notice.text)
            if let button = notice.button {
                WorkButton(button, size: .regular) { notice.action(); end() }.focused($focused)
            }
        }
        .contentShape(Rectangle()).onHover { held = $0 }
        .task(id: held || focused) {
            // The time stands still while someone reads it or reaches for it.
            guard !held, !focused else { return }
            try? await Task.sleep(for: .seconds(notice.seconds))
            if !Task.isCancelled { end() }
        }
        .workHideSensitive(end)
        .onAppear { AccessibilityNotification.Announcement(notice.text).post() }
    }
    private var color: Color { notice.tone == .good ? WorkInk.mint : notice.tone == .bad ? WorkInk.ember : WorkInk.white }
}

/// Asks once before something runs. It stands in the place of the header too.
struct WorkQuestion: View {
    let text: String
    let action: String
    let confirm: () -> Void
    let cancel: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: text).font(.system(size: 14, weight: .semibold)).foregroundStyle(WorkInk.white)
                .lineLimit(2).minimumScaleFactor(0.86).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(text)
            WorkButton(orbitText("Vazgeç", "Cancel"), size: .regular, action: cancel).keyboardShortcut(.cancelAction)
            WorkButton(action, WorkInk.ice, size: .regular, action: confirm)
        }.frame(minHeight: 32)
    }
}

/// One line to type in: a capsule of 32 points with a ring while it has the keyboard.
struct WorkField: View {
    let prompt: String
    @Binding var text: String
    var label: String?
    /// Shown at the right end, for example to forget a saved address.
    var clear: (title: String, action: () -> Void)?
    var submit: () -> Void = {}
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 6) {
            TextField(prompt, text: $text).textFieldStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(WorkInk.white)
                .disableAutocorrection(true).focused($focused).onSubmit(submit).accessibilityLabel(label ?? prompt)
            if let clear {
                Button(action: clear.action) { Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(WorkInk.gray).frame(width: 24, height: 24) }
                    .buttonStyle(ClockPressure()).help(clear.title).accessibilityLabel(clear.title)
            }
        }
        .padding(.leading, 12).padding(.trailing, clear == nil ? 12 : 4).frame(height: WidgetSize.buttonHeight)
        .background(WorkInk.plate, in: Capsule())
        .overlay { Capsule().strokeBorder(WorkInk.ice, lineWidth: 2).opacity(focused ? 1 : 0) }
        .widgetInput().textEntry()
    }
}

/// The way to type one new entry in the place of the header.
struct WorkEntry: View {
    let prompt: String
    @Binding var text: String
    var action = orbitText("Ekle", "Add")
    let submit: () -> Void
    let cancel: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            WorkField(prompt: prompt, text: $text, submit: submit)
            WorkButton(action, WorkInk.ice, size: .regular, action: submit).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            WorkButton(orbitText("Vazgeç", "Cancel"), symbol: "xmark", iconOnly: true, size: .regular, action: cancel).keyboardShortcut(.cancelAction)
        }.frame(height: 32)
    }
}
