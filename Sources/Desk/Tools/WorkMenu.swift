import AppKit
import SwiftUI

/// Something a person can do with a card or with one item on it. The same list
/// feeds the three-dot button, the right click and the actions of VoiceOver.
struct WorkCommand {
    var title: String
    var symbol: String?
    /// Set for a choice that is on or off.
    var checked: Bool?
    var destructive = false
    var enabled = true
    /// A line stands above it.
    var separated = false
    var children: [WorkCommand] = []
    var action: () -> Void = {}

    init(_ title: String, _ symbol: String? = nil, checked: Bool? = nil, destructive: Bool = false, enabled: Bool = true,
         separated: Bool = false, children: [WorkCommand] = [], action: @escaping () -> Void = {}) {
        self.title = title
        self.symbol = symbol
        self.checked = checked
        self.destructive = destructive
        self.enabled = enabled
        self.separated = separated
        self.children = children
        self.action = action
    }
}

struct WorkCommandList: View {
    let commands: [WorkCommand]
    var body: some View {
        ForEach(Array(commands.enumerated()), id: \.offset) { _, command in
            if command.separated { Divider() }
            if !command.children.isEmpty {
                Menu(command.title) { WorkCommandList(commands: command.children) }.disabled(!command.enabled)
            } else if let checked = command.checked {
                Toggle(command.title, isOn: Binding(get: { checked }, set: { _ in command.action() })).disabled(!command.enabled)
            } else {
                Button(role: command.destructive ? .destructive : nil, action: command.action) {
                    if let symbol = command.symbol { Label(command.title, systemImage: symbol) } else { Text(command.title) }
                }.disabled(!command.enabled)
            }
        }
    }
}

/// The three-dot button. It stands at the right end of a header, or in a row
/// while the pointer or the keyboard is there.
struct WorkMenu: View {
    let label: String
    var size: WorkButton.Size = .regular
    /// False hides it from the eye only. Tab and VoiceOver always find it.
    var shown = true
    let commands: [WorkCommand]
    @State private var over = false
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(_ label: String, size: WorkButton.Size = .regular, shown: Bool = true, _ commands: [WorkCommand]) {
        self.label = label
        self.size = size
        self.shown = shown
        self.commands = commands
    }
    var body: some View {
        Menu { WorkCommandList(commands: commands) } label: { Color.clear.frame(width: size.side, height: size.side).contentShape(Rectangle()) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: size.side, height: size.side)
            .focused($focused)
            .overlay {
                Image(systemName: "ellipsis").font(.system(size: size.symbol, weight: .medium)).foregroundStyle(WorkInk.white)
                    .frame(width: size.drawn, height: size.drawn).workPlate(over ? WorkInk.track : WorkInk.plate, height: size.drawn)
                    .opacity(shown || over || focused ? 1 : 0)
                    .animation(CardLook.motion(.press, reduced: still || reduced || WorkKeys.pressed), value: [shown, over])
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .widgetInput().onHover { over = $0 }
            .accessibilityLabel(label).help(label)
    }
}

/// A card whose name chooses what it shows. The native menu lies under the words,
/// because a menu draws its own label too small.
struct WorkTitleMenu: View {
    let title: String
    /// What the choice is about, for the help and for VoiceOver.
    let label: String
    var detail: String?
    var enabled = true
    let commands: [WorkCommand]
    @State private var over = false
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(verbatim: title).workType(15, WorkInk.white, .semibold, minimum: 0.85)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium)).foregroundStyle(over ? WorkInk.white : WorkInk.gray)
                    .animation(CardLook.motion(.press, reduced: still || reduced), value: over)
            }
            if let detail { Text(verbatim: detail).workType(12, WorkInk.faint) }
        }
        .frame(height: detail == nil ? 32 : 36).accessibilityHidden(true)
        .overlay {
            GeometryReader { room in
                Menu { WorkCommandList(commands: commands) } label: {
                    Color.clear.frame(width: room.size.width, height: room.size.height).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: room.size.width, height: room.size.height)
                .disabled(!enabled).accessibilityLabel(label).accessibilityValue(title).help(label)
            }
        }
        .widgetInput().onHover { over = $0 }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Right click

/// The desktop panel answers every right click with the menu of the card, so a
/// context menu of SwiftUI never opens there. This marker lies under one item and
/// puts its commands at the top of that menu.
final class WorkCommandArea: NSView {
    var commands: [WorkCommand] = []
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        (window as? DeskPanel)?.commandAreas.add(self)
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        (window as? DeskPanel)?.commandAreas.remove(self)
        super.viewWillMove(toWindow: newWindow)
    }
    func contains(_ point: CGPoint) -> Bool {
        guard !commands.isEmpty, !isHiddenOrHasHiddenAncestor, !bounds.isEmpty else { return false }
        return bounds.intersection(visibleRect).contains(convert(point, from: nil))
    }
}

private struct WorkCommandMarker: NSViewRepresentable {
    let commands: [WorkCommand]
    func makeNSView(context: Context) -> WorkCommandArea { WorkCommandArea() }
    func updateNSView(_ view: WorkCommandArea, context: Context) { view.commands = commands }
}

extension NSMenu {
    func add(_ commands: [WorkCommand]) {
        for command in commands {
            if command.separated, numberOfItems > 0 { addItem(.separator()) }
            if command.children.isEmpty {
                self.command(command.title, checked: command.checked == true, symbol: command.symbol, action: command.action).isEnabled = command.enabled
            } else {
                let more = child(command.title)
                more.autoenablesItems = false
                more.add(command.children)
            }
        }
    }
}

extension View {
    /// The commands of one item for the right click and for VoiceOver.
    func workCommands(_ commands: [WorkCommand]) -> some View {
        background { WorkCommandMarker(commands: commands).allowsHitTesting(false).accessibilityHidden(true) }
            .accessibilityActions { WorkCommandList(commands: commands.filter { $0.children.isEmpty && $0.enabled }) }
    }
}
