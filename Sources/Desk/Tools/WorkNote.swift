import SwiftUI

/// Notes stand directly on the card. The first line is the headline, a quiet line
/// at the lower edge names the next note.
struct WorkNote: View {
    @ObservedObject var tile: Tile
    @State private var editing = false
    @State private var confirm = false
    @State private var edges = WorkEdges()
    @State private var keys = WorkPadKeys()
    @State private var over = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.workStill) private var still

    private var notes: [String] {
        let list = tile.workItems
        return list.isEmpty ? [""] : list
    }
    private var selected: Int { WorkNotePage.choice(tile.options["noteIndex"], of: notes.count) }
    private var look: WorkPadLook {
        WorkPadLook(ink: WorkNotePage.choice(tile.options["paper"], of: WorkNotePage.inks.count),
                    font: WorkNotePage.choice(tile.options["font"], of: WorkPadLook.designs.count),
                    size: WorkNotePage.size(tile.options["size"]), dark: scheme == .dark)
    }

    var body: some View {
        let values = notes, index = selected, style = look
        VStack(spacing: 8) {
            WorkPad(text: text(index), page: index, look: style, label: orbitText("Not", "Note") + " \(index + 1) / \(values.count)",
                    keys: keys, editing: $editing, edges: $edges)
                .widgetInput().textEntry()
                .frame(width: 288, height: 248)
                .workFade(edges)
                .overlay(alignment: .topLeading) {
                    if values[index].isEmpty {
                        Text(orbitText("Bir şey yaz…", "Write something…"))
                            .font(.system(size: CGFloat(WorkNotePage.headline(style.size)), weight: .bold, design: WorkPadLook.designs[style.font].text))
                            .foregroundStyle(WorkInk.gray).lineLimit(2).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
            HStack(spacing: 8) {
                if editing {
                    let count = values[index].count
                    Text(OrbitFormat.current.number(Double(count), grouping: true) + orbitText(" karakter", count == 1 ? " character" : " characters"))
                        .cardText(.note, WorkInk.gray)
                } else if values.count > 1 {
                    next(values, index)
                }
                Spacer(minLength: 0)
                Group {
                    if editing {
                        WorkButton(orbitText("Bitti", "Done"), ink(style), symbol: "checkmark", iconOnly: true, size: .regular) { keys.stop() }
                    } else {
                        WorkButton(orbitText("Yeni not", "New note"), symbol: "plus", iconOnly: true, size: .regular, action: add)
                    }
                }.transition(.opacity)
                WorkMenu(orbitText("Not seçenekleri", "Note options"), commands(values, index, style))
            }.frame(height: 32).workChange(editing)
        }
        .alert(WorkNotePage.question(values[index], at: index), isPresented: $confirm) {
            Button(orbitText("Vazgeç", "Cancel"), role: .cancel) {}
            Button(orbitText("Sil", "Delete"), role: .destructive, action: remove)
        }
    }

    /// 1 / 2 Kütüphane →
    private func next(_ values: [String], _ index: Int) -> some View {
        let target = WorkPager.turned(index, by: 1, of: values.count), title = WorkNotePage.title(values[target], at: target)
        return Button { show(target) } label: {
            HStack(spacing: 4) {
                Text(verbatim: "\(index + 1) / \(values.count)").monospacedDigit().fixedSize().padding(.trailing, 4)
                ZStack(alignment: .leading) {
                    // The name of the next note comes in from its side. The last one leaves no picture of a private line.
                    Text(verbatim: title).lineLimit(1).truncationMode(.tail).id(target)
                        .transition(.asymmetric(insertion: .offset(x: 12).combined(with: .opacity), removal: .identity))
                }
                Image(systemName: "arrow.right")
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(over ? WorkInk.white : WorkInk.gray)
                .frame(height: 32).contentShape(Rectangle())
                // A key answers at once.
                .animation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.travel(reduced: still), value: index)
                .animation(CardLook.motion(.press, reduced: still), value: over)
        }
        .buttonStyle(CardPress(dims: true)).onHover { over = $0 }.help(title)
        .accessibilityLabel(orbitText("Sonraki not, ", "Next note, ") + title)
        .accessibilityValue("\(index + 1) / \(values.count)")
        .accessibilityAdjustableAction { show(WorkPager.turned(index, by: $0 == .decrement ? -1 : 1, of: values.count)) }
    }

    private func commands(_ values: [String], _ index: Int, _ look: WorkPadLook) -> [WorkCommand] {
        let colors = [orbitText("Sarı", "Yellow"), orbitText("Mavi", "Blue"), orbitText("Yeşil", "Green"), orbitText("Pembe", "Pink"), orbitText("Gri", "Gray")]
        let fonts = [orbitText("Sistem", "System"), orbitText("Yuvarlak", "Rounded"), "Serif", "Mono"]
        return [
            WorkCommand(orbitText("Notlar", "Notes"), children: values.indices.map { i in
                WorkCommand(WorkNotePage.title(values[i], at: i), checked: i == index) { show(i) }
            }),
            WorkCommand(orbitText("Renk", "Color"), separated: true, children: choices(colors, look.ink, "paper")),
            WorkCommand(orbitText("Yazı tipi", "Font"), children: choices(fonts, look.font, "font")),
            WorkCommand(orbitText("Boyut", "Size"), children: WorkNotePage.sizes.map { size in
                WorkCommand(String(size), checked: size == look.size) { tile.options["size"] = String(size) }
            }),
            WorkCommand(orbitText("Notu sil…", "Delete note…"), "trash", destructive: true, enabled: values.count > 1 || !values[0].isEmpty, separated: true) { confirm = true }
        ]
    }
    private func choices(_ names: [String], _ chosen: Int, _ key: String) -> [WorkCommand] {
        names.indices.map { i in WorkCommand(names[i], checked: i == chosen) { tile.options[key] = String(i) } }
    }
    private func ink(_ look: WorkPadLook) -> Color { .rgb(look.dark ? WorkNotePage.inks[look.ink].dark : WorkNotePage.inks[look.ink].light) }

    private func text(_ index: Int) -> Binding<String> {
        Binding(get: {
            let values = notes
            return values.indices.contains(index) ? values[index] : ""
        }, set: { text in
            var values = notes
            guard values.indices.contains(index), values[index] != text else { return }
            values[index] = text
            tile.workItems = values
        })
    }
    private func show(_ index: Int) { tile.options["noteIndex"] = String(index) }
    private func add() {
        let values = notes
        tile.workItems = values + [""]
        show(values.count)
        keys.start()
    }
    private func remove() {
        let rest = WorkNotePage.removing(selected, from: notes)
        tile.workItems = rest.notes
        show(rest.index)
    }
}
