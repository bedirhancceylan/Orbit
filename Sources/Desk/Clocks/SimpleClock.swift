import SwiftUI

/// Nothing but the time. A click opens the sixteen typefaces.
struct SimpleClock: View {
    @ObservedObject var tile: Tile
    /// The time as the format writes it.
    let text: String
    let twelveHour: Bool
    /// The card is in sight and numbers may roll.
    let moving: Bool
    @Binding var choosing: Bool
    /// The pointer is on the card.
    @State var over = false
    @State private var returns = false
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still
    private var title: String { orbitText("Yazı biçimini değiştir", "Change typeface") }

    var body: some View {
        let index = ClockTypeChoice.index(tile.options["design"]), shown = over || focused || choosing
        ZStack(alignment: .bottomTrailing) {
            Button(action: open) {
                Arriving(ready: moving) { run in
                    ZStack {
                        ClockWriting(text: text, index: index, twelveHour: twelveHour, moving: moving && !still).id(index).transition(.opacity)
                    }
                    .animation(CardLook.motion(.change, reduced: !moving || still), value: index)
                    .opacity(run).scaleEffect(0.96 + 0.04 * run)
                    .animation(CardLook.motion(.arrive, reduced: !moving), value: run)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(CardPress()).focused($focused).help(title)
            .accessibilityLabel(title).accessibilityValue(text)
            .popover(isPresented: $choosing) { TypefacePanel(tile: tile) { choosing = false } }
            // The pointer sees that the time opens something. The keyboard has the time itself.
            WorkButton(title, symbol: "textformat.size", iconOnly: true, size: .small, action: open)
                .focusable(false).accessibilityHidden(true).allowsHitTesting(shown)
                .opacity(shown ? 1 : 0).animation(CardLook.motion(.press, reduced: still), value: shown)
        }
        .onHover { over = $0 }
        .onChange(of: choosing) { _, open in
            guard !open else { return }
            if returns { focused = true }
            returns = false
        }
    }

    private func open() {
        guard !tile.isPreview, !choosing else { return }
        returns = focused
        choosing = true
    }
}

/// The time in one typeface. The day period is small and stands on the same line.
struct ClockWriting: View {
    let text: String
    let index: Int
    let twelveHour: Bool
    var moving = false

    var body: some View {
        let reading = ClockDigits(text)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let before = reading.before { period(before) }
            Text(verbatim: reading.digits)
                .font(.system(size: ClockTypeChoice.size(index, twelveHour: twelveHour), weight: ClockTypeChoice.weight(index).font, design: ClockTypeChoice.design(index).font))
                .tracking(-3).padding(.trailing, 3).lineLimit(1).minimumScaleFactor(0.6).monospacedDigit().foregroundStyle(ClockInk.white)
                .contentTransition(moving ? .number : .identity)
                .animation(CardLook.motion(.change, reduced: !moving), value: reading.digits)
            if let after = reading.after { period(after) }
        }
    }
    private func period(_ name: String) -> some View {
        Text(verbatim: name).font(.system(size: 17, weight: .medium)).foregroundStyle(ClockInk.gray).fixedSize()
    }
}

extension ClockTypeChoice.Design {
    var font: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospaced: return .monospaced
        case .plain: return .default
        }
    }
}
extension ClockTypeChoice.Weight {
    var font: Font.Weight {
        switch self {
        case .ultralight: return .ultraLight
        case .light: return .light
        case .medium: return .medium
        case .heavy: return .heavy
        }
    }
}

/// Designs stand side by side, weights below each other. A choice applies at
/// once and the panel stays open to compare.
struct TypefacePanel: View {
    @ObservedObject var tile: Tile
    let close: () -> Void
    @FocusState private var focused: Bool
    private var chosen: Int { ClockTypeChoice.index(tile.options["design"]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(orbitText("Yazı biçimi", "Typeface")).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
            grid
            Divider()
            Toggle(orbitText("12 saat", "12-hour time"), isOn: Binding(
                get: { OrbitFormat.current.usesTwelveHour(tile.options["12h"]) },
                set: { tile.options["12h"] = $0 ? "1" : "0" }))
                .toggleStyle(.switch).controlSize(.small).font(.system(size: 13))
            Button(orbitText("Varsayılana dön", "Restore default")) { tile.options["design"] = nil }
                .buttonStyle(.plain).font(.system(size: 13, weight: .medium)).foregroundStyle(tile.options["design"] == nil ? WorkInk.gray : WorkInk.ice)
                .disabled(tile.options["design"] == nil)
        }
        .clockPanel()
        .onAppear { focused = true }
        .onExitCommand(perform: close)
    }

    private var grid: some View {
        VStack(spacing: 7) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 7) {
                    ForEach(0..<4, id: \.self) { column in cell(row * 4 + column) }
                }
            }
        }
        // One stop for the keyboard. The arrows choose, as in a group of radio buttons.
        .focusable().focusEffectDisabled().focused($focused)
        .onMoveCommand { way in
            switch way {
            case .left: choose(ClockTypeChoice.moved(chosen, .left))
            case .right: choose(ClockTypeChoice.moved(chosen, .right))
            case .up: choose(ClockTypeChoice.moved(chosen, .up))
            case .down: choose(ClockTypeChoice.moved(chosen, .down))
            @unknown default: break
            }
        }
    }

    private func choose(_ index: Int) {
        guard index != chosen else { return }
        tile.options["design"] = String(index)
    }

    private func cell(_ index: Int) -> some View {
        let selected = index == chosen, shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { choose(index) } label: {
            Text(verbatim: "12").font(.system(size: 21, weight: ClockTypeChoice.weight(index).font, design: ClockTypeChoice.design(index).font))
                .foregroundStyle(WorkInk.white).frame(width: 54, height: 40).background(WorkInk.plate, in: shape)
                .overlay { shape.strokeBorder(WorkInk.ice, lineWidth: 2).opacity(selected ? 1 : 0) }.contentShape(shape)
        }
        .buttonStyle(CardPress(dims: true)).focusable(false)
        .help(ClockTypeChoice.title(index)).accessibilityLabel(ClockTypeChoice.title(index)).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
