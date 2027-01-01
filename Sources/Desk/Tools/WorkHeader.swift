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
    /// The row that left had the keyboard. The button that brings it back takes it.
    let keyboard: Bool
    let action: () -> Void

    private init(_ text: String, _ tone: Tone, _ seconds: Double, button: String? = nil, keyboard: Bool = false, action: @escaping () -> Void = {}) {
        self.text = text
        self.tone = tone
        self.seconds = seconds
        self.button = button
        self.keyboard = keyboard
        self.action = action
    }
    /// Something was taken away and can come back.
    static func undo(_ text: String, keyboard: Bool = false, _ action: @escaping () -> Void) -> WorkNotice {
        .init(text, .plain, 6, button: orbitText("Geri al", "Undo"), keyboard: keyboard, action: action)
    }
    var undoes: Bool { tone == .plain && button != nil }
    static func done(_ text: String) -> WorkNotice { .init(text, .good, 3) }
    /// Something that goes on and will have another message or none at its end.
    static func note(_ text: String) -> WorkNotice { .init(text, .plain, 10) }
    static func failed(_ text: String, button: String? = nil, action: @escaping () -> Void = {}) -> WorkNotice {
        .init(text, .bad, 10, button: button, action: action)
    }
    /// Seconds until it leaves. The time stands still while the pointer reaches for it. The keyboard can come to its
    /// button by itself and stay there when nobody is at the Mac, so it only gives ten times as long.
    func stay(pointer: Bool, keyboard: Bool) -> Double? { pointer ? nil : keyboard ? seconds * 10 : seconds }
}

/// Where the keyboard is at the top of a tool card. The controls make room for a message and the message for them. Its
/// button takes the keyboard, and without one the words hold it until they go.
enum WorkHeaderSpot: Hashable {
    case controls, notice
    func next(_ notice: WorkNotice?) -> Self? {
        switch self {
        case .controls: notice == nil ? nil : .notice
        case .notice: notice == nil ? .controls : nil
        }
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
    /// For a name that is a result. Such a sentence may become a little smaller than a name.
    var ink: Color?
    /// The whole name opens something, for example the choice of a place.
    var open: (() -> Void)?
    var opened = false
    var hint: String?
    @Binding var notice: WorkNotice?
    @ViewBuilder var trailing: () -> Trailing
    @FocusState private var spot: WorkHeaderSpot?
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workWide) private var wide

    init(_ title: String, detail: Text? = nil, role: Role = .title, middle: Bool = false, symbol: String? = nil, tint: Color = WorkInk.white, ink: Color? = nil, hint: String? = nil,
         open: (() -> Void)? = nil, opened: Bool = false, notice: Binding<WorkNotice?> = .constant(nil), @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.detail = detail
        self.role = role
        self.middle = middle
        self.symbol = symbol
        self.tint = tint
        self.ink = ink
        self.hint = hint
        self.open = open
        self.opened = opened
        _notice = notice
        self.trailing = trailing
    }
    private var height: CGFloat { detail != nil ? 36 : Trailing.self == EmptyView.self && wide ? 28 : 32 }

    var body: some View {
        // A message pushes the name up, and the name comes back the same way.
        ZStack {
            if let notice {
                WorkNoticeLine(notice: notice) { self.notice = nil }.id(notice.id).focused($spot, equals: .notice)
                    .transition(AnyTransition.offset(y: WorkWave.rise).combined(with: .opacity))
            } else {
                HStack(spacing: 8) {
                    if let open {
                        Button(action: open) { name }.buttonStyle(ClockPressure()).help(hint ?? title).accessibilityLabel(hint ?? title)
                    } else {
                        name.help(hint ?? title).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                    }
                    trailing()
                }.focused($spot, equals: .controls).transition(AnyTransition.offset(y: -WorkWave.rise).combined(with: .opacity))
            }
        }
        .frame(height: height)
        .animation(CardLook.motion(.change, reduced: still || reduced || WorkKeys.pressed), value: notice?.id)
        .keyboardPass($spot, when: notice?.id) { $0.next(notice) }
    }
    private var name: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(tint) }
                Text(verbatim: title).workType(role == .label ? 13 : 15, ink ?? (role == .label && symbol == nil ? WorkInk.gray : WorkInk.white), role == .label ? .medium : .semibold, minimum: ink == nil ? 0.9 : 0.78)
                    .truncationMode(middle ? .middle : .tail)
                if open != nil {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium)).foregroundStyle(WorkInk.gray).rotationEffect(.degrees(opened ? 180 : 0))
                        .animation(CardLook.motion(.change, reduced: still || reduced), value: opened)
                }
            }
            if let detail { detail.workType(12, WorkInk.faint, minimum: 0.92).monospacedDigit() }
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
    private var stay: Double? { notice.stay(pointer: held, keyboard: focused) }

    var body: some View {
        Group {
            // The time of a message that only holds the keyboard goes on. Nothing happens on a press.
            if notice.button == nil { line.focusable(true, interactions: .activate) } else { line }
        }
        .contentShape(Rectangle()).onHover { held = $0 }
        .task(id: stay) {
            guard let stay else { return }
            try? await Task.sleep(for: .seconds(stay))
            if !Task.isCancelled { end() }
        }
        .workHideSensitive(end)
        .onAppear {
            AccessibilityNotification.Announcement(notice.text).post()
            if notice.keyboard { DispatchQueue.main.async { focused = true } }
        }
    }
    private var line: some View {
        HStack(spacing: 10) {
            if notice.tone == .good { WorkCheck() }
            Text(verbatim: notice.text).font(.system(size: 13, weight: .medium)).foregroundStyle(color)
                .lineLimit(2).minimumScaleFactor(0.9).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(notice.text)
            if let button = notice.button {
                WorkButton(button, size: .regular) { notice.action(); end() }.focused($focused)
            }
        }
    }
    private var color: Color { notice.tone == .good ? WorkInk.mint : notice.tone == .bad ? WorkInk.ember : WorkInk.white }
}

/// Something worked. The check draws itself once.
struct WorkCheck: View {
    var color = WorkInk.mint
    @State private var drawn = false
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let quiet = still || reduced || !live
        CheckMark().trim(from: 0, to: drawn || quiet ? 1 : 0).stroke(color, style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: 11, height: 9).accessibilityHidden(true)
            .onAppear { withAnimation(CardLook.motion(.arrive, reduced: quiet)?.delay(0.08)) { drawn = true } }
    }
}

/// Asks once before something runs. It stands in the place of the header too.
struct WorkQuestion: View {
    let text: String
    let action: String
    let confirm: () -> Void
    let cancel: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: text).font(.system(size: 13, weight: .medium)).foregroundStyle(WorkInk.white)
                .lineLimit(2).minimumScaleFactor(0.86).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(text)
            WorkButton(orbitText("Vazgeç", "Cancel"), size: .regular, action: cancel).keyboardShortcut(.cancelAction)
            WorkButton(action, WorkInk.ice, size: .regular, action: confirm)
        }.frame(minHeight: 32)
    }
}

/// One line to type in: a plate of 32 points, with a ring when a key and not a click led there.
struct WorkField: View {
    let prompt: String
    @Binding var text: String
    var label: String?
    /// Shown at the right end, for example to forget a saved address.
    var clear: (title: String, action: () -> Void)?
    var submit: () -> Void = {}
    @FocusState private var focused: Bool
    @State private var ring = false
    var body: some View {
        HStack(spacing: 6) {
            TextField(prompt, text: $text).textFieldStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(WorkInk.white)
                .disableAutocorrection(true).focused($focused).keyboardMark($ring, focused: focused).onSubmit(submit).accessibilityLabel(label ?? prompt)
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
