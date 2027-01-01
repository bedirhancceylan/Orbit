import SwiftUI

/// The one view for the first start, an empty card, waiting without data, a
/// missing permission and a failure without data. It fills a square card.
struct WorkIntro<Slot: View>: View {
    enum Art { case drawing(Kind, active: Bool), symbol(String, Color) }
    enum Style { case setup, answer, failure }
    typealias Command = (title: String, symbol: String?, perform: () -> Void)

    let art: Art
    let title: String
    let text: String
    var style = Style.setup
    var label: String?
    var error: String?
    var primary: Command?
    var enabled = true
    var secondary: Command?
    var busy = false
    var menu: [WorkCommand] = []
    @ViewBuilder var slot: () -> Slot
    @State private var slow = false
    @Environment(\.cardIsLive) private var live
    private var hasSlot: Bool { Slot.self != EmptyView.self }
    /// Short work changes no word and no button, so nothing flashes. Pictures show the work at once.
    private var waits: Bool { busy && (slow || !live) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                if !hasSlot { Spacer(minLength: 0) }
                picture.frame(height: 76).overlay(alignment: .topTrailing) {
                    if !menu.isEmpty { WorkMenu(orbitText("Seçenekler", "Options"), menu).offset(x: 0) }
                }
                // As large as every other title, so a long one need not shrink. An answer is the figure of its card.
                Text(verbatim: title).workType(style == .answer ? 28 : 15, WorkInk.white, .semibold, minimum: 0.8)
                    .frame(height: style == .answer ? 34 : 20).padding(.top, style == .answer ? 4 : 12)
                    .accessibilityAddTraits(.isHeader)
                if hasSlot {
                    if let label { Text(verbatim: label).workType(13, WorkInk.gray).frame(maxWidth: .infinity, alignment: .leading).frame(height: 20) }
                    slot().frame(minHeight: WidgetSize.buttonHeight).padding(.top, label == nil ? 14 : 2)
                }
                // The word for the wait stands in the room of the text, so the picture and the title keep their places.
                words(text).opacity(waits && !hasSlot ? 0 : 1).overlay(alignment: .top) {
                    if waits, !hasSlot { words(orbitText("Veri alınıyor…", "Loading data…")).fixedSize().transition(.opacity) }
                }
                .frame(maxWidth: 272).padding(.top, hasSlot ? 10 : 6)
                Spacer(minLength: 0)
            }.frame(maxHeight: .infinity)
            if let error {
                Text(verbatim: error).workType(12, WorkInk.ember, minimum: 0.86).frame(height: 16).padding(.bottom, 8).help(error)
            }
            if primary != nil || secondary != nil {
                HStack(spacing: 8) {
                    if let secondary { button(secondary, nil) }
                    if let primary { button((primary.title, primary.symbol, { if enabled, !busy { primary.perform() } }), WorkInk.ice).keyboardRest(!enabled || waits) }
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .workSlow(busy, $slow).workChange(waits).workChange(error)
    }
    private func words(_ text: String) -> some View {
        Text(verbatim: text).font(.system(size: 13, weight: .medium)).lineSpacing(1.5).foregroundStyle(WorkInk.gray).multilineTextAlignment(.center)
            .lineLimit(hasSlot ? 3 : 4).minimumScaleFactor(0.9)
    }
    /// It stands on the symbol or before the words, and the words stay where they are.
    private var spinner: some View { ProgressView().controlSize(.small).environment(\.colorScheme, .light).transition(.opacity) }
    private func button(_ command: Command, _ color: Color?) -> some View {
        let works = waits && color != nil
        return Button(action: command.perform) {
            HStack(spacing: 6) {
                if let symbol = command.symbol { Image(systemName: symbol).opacity(works ? 0 : 1).overlay { if works { spinner } } }
                Text(verbatim: command.title).overlay(alignment: .leading) { if works, command.symbol == nil { spinner.offset(x: -22) } }
            }.workType(13, color == nil ? WorkInk.white : WorkInk.black)
                .frame(maxWidth: .infinity).frame(height: WidgetSize.buttonHeight)
                .background(color ?? WorkInk.plate, in: CardLook.corner(WidgetSize.buttonHeight)).contentShape(Rectangle())
        }.buttonStyle(ClockPressure()).accessibilityLabel(command.title)
    }
    @ViewBuilder private var picture: some View {
        switch art {
        case .drawing(let kind, let active): WorkInputDrawing(kind: kind, active: active, height: 76).frame(maxWidth: .infinity)
        case .symbol(let name, let color):
            Image(systemName: name).font(.system(size: style == .failure ? 34 : 40, weight: style == .failure ? .medium : .light))
                .foregroundStyle(style == .failure ? WorkInk.ember : color).frame(maxWidth: .infinity).frame(height: 76).workArrival().accessibilityHidden(true)
        }
    }
}

extension WorkIntro where Slot == EmptyView {
    init(art: Art, title: String, text: String, style: Style = .setup, error: String? = nil, primary: Command? = nil, enabled: Bool = true, secondary: Command? = nil,
         busy: Bool = false, menu: [WorkCommand] = []) {
        self.init(art: art, title: title, text: text, style: style, label: nil, error: error, primary: primary, enabled: enabled, secondary: secondary, busy: busy, menu: menu) { EmptyView() }
    }
}

/// The popover of a card that fetches data: what it fetches, how often, how old
/// it is and the way to end it.
struct WorkSourcePanel<Content: View>: View {
    let title: String
    @Binding var automatic: Bool
    let connected: Bool
    var age: WorkAge?
    var issue: String?
    let close: () -> Void
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(verbatim: title).font(.system(size: 15, weight: .semibold))
            content()
            Toggle(orbitText("15 dakikada bir yenile", "Refresh every 15 minutes"), isOn: $automatic).disabled(!connected)
            if let date = age?.date { Text(verbatim: orbitText("Son veri", "Last data") + " · " + WorkWhen.exact(date)).foregroundStyle(.secondary).monospacedDigit() }
            if let issue { Text(verbatim: issue).foregroundStyle(WorkInk.ember).fixedSize(horizontal: false, vertical: true) }
            if connected { Button(orbitText("Bağlantıyı kes", "Disconnect"), action: close) }
        }.font(.system(size: 13)).clockPanel()
    }
}
