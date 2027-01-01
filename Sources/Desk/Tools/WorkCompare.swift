import SwiftUI

/// Everything the comparison shows. It stays in memory and is never written.
struct WorkCompareState {
    var old = ""
    var new = ""
    var words = false
    var result: WorkDiffResult?
    var tooLong = false
    /// The change that the arrows have reached, counted from 0.
    var index = 0
    /// Unchanged lines are shown as well.
    var all = false

    var empty: Bool { old.isEmpty && new.isEmpty }
    var oneBlank: Bool { old.isEmpty != new.isEmpty }
}

/// Two texts in, one reading column out: how much changed, and each change with
/// its neighbours.
struct WorkCompare: View {
    @State private var state: WorkCompareState
    @State private var request: UUID?
    @State private var slow = false

    init(example: Bool = false) { self.init(WorkCompareState(result: example ? CardSamples.diff : nil)) }
    init(_ state: WorkCompareState) { _state = State(initialValue: state) }

    var body: some View {
        Group {
            if let result = state.result {
                WorkCompareResult(result: result, index: $state.index, all: $state.all, edit: { state.result = nil }, clear: { state = .init(words: state.words) })
            } else {
                input
            }
        }
        .workSlow(request != nil, $slow)
        .onChange(of: [state.old, state.new]) { _, _ in
            request = nil
            state.tooLong = false
        }
        .onChange(of: state.words) { _, _ in
            request = nil
            state.tooLong = false
        }
        .task(id: request) {
            guard let token = request else { return }
            let old = state.old, new = state.new, words = state.words
            let result = await Task.detached(priority: .userInitiated) { WorkDiffResult.compare(old, new, words: words) }.value
            guard !Task.isCancelled, request == token else { return }
            request = nil
            state.tooLong = result == nil
            state.index = 0
            state.all = false
            state.result = result
        }
        .onDisappear { request = nil }
    }

    private var input: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(orbitText("Metin farkı", "Text diff")).cardText(.title, WorkInk.white).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                SystemSegments([orbitText("Satır", "Lines"), orbitText("Sözcük", "Words")],
                               selection: Binding(get: { state.words ? 1 : 0 }, set: { state.words = $0 == 1 }))
                    .frame(width: 140)
            }.frame(height: 32)
            Group {
                field(orbitText("Önce", "Before"), orbitText("Eski metni yapıştır", "Paste the old text"), $state.old)
                field(orbitText("Sonra", "After"), orbitText("Yeni metni yapıştır", "Paste the new text"), $state.new)
            }.disabled(slow)
            HStack(spacing: 8) {
                if state.tooLong {
                    Text(WorkDiffResult.tooLong(words: state.words)).font(.system(size: 12, weight: .medium)).foregroundStyle(WorkInk.ember)
                        .lineLimit(2).minimumScaleFactor(0.92).fixedSize(horizontal: false, vertical: true)
                } else if !state.empty {
                    WorkButton(orbitText("Temizle", "Clear"), size: .regular, quiet: true) { state = .init(words: state.words) }
                }
                Spacer(minLength: 0)
                WorkButton(state.oneBlank && !state.tooLong ? orbitText("Boş metinle karşılaştır", "Compare with empty text") : orbitText("Karşılaştır", "Compare"),
                           WorkInk.ice, symbol: "arrow.left.arrow.right", size: .regular, busy: slow) { if request == nil { request = UUID() } }
                    .fixedSize().disabled(state.empty || state.tooLong).keyboardShortcut(.return, modifiers: .command)
            }.frame(height: 32)
        }
    }
    private func field(_ label: String, _ prompt: String, _ text: Binding<String>) -> some View {
        WorkTextArea(label: label, prompt: prompt, text: text, titled: true, font: .system(size: 14, design: .monospaced)).frame(height: 100)
    }
}

private struct WorkCompareResult: View {
    let result: WorkDiffResult
    @Binding var index: Int
    @Binding var all: Bool
    let edit: () -> Void
    let clear: () -> Void
    /// The entry that has to stand at the top of the list next.
    @State private var target: Int?
    @State private var edges = WorkEdges()
    @Environment(\.workStill) private var still
    private var current: Int { min(max(0, index), max(0, result.count - 1)) }

    /// How much changed comes first, then the changes, then the way through them.
    var body: some View {
        Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 0) {
                answer.workPart(run, 0, of: 3)
                list.frame(width: 288, height: 184).padding(.top, 10).workPart(run, 1, of: 3)
                steps.workPart(run, 2, of: 3)
            }
        }
    }
    private var answer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(result.answer).cardText(.figure, result.count == 0 ? WorkInk.mint : WorkInk.white).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                WorkMenu(orbitText("Karşılaştırma seçenekleri", "Comparison options"), [
                    WorkCommand(orbitText("Değişmeyenleri göster", "Show unchanged"), checked: all, enabled: result.count > 0 && result.same > 0) {
                        all.toggle()
                        target = place(current)
                    },
                    WorkCommand(orbitText("Metinleri temizle", "Clear both texts"), "trash", destructive: true, separated: true, action: clear)
                ])
            }.frame(height: 34)
            Text(result.summary).cardText(.label, WorkInk.gray, minimum: 0.85).frame(height: 18).padding(.top, 2).help(result.summary)
        }
    }
    private var steps: some View {
        HStack(spacing: 0) {
            WorkButton(orbitText("Düzenle", "Edit"), symbol: "pencil", size: .regular, action: edit)
            Spacer(minLength: 8)
            if result.count > 1 {
                WorkButton(orbitText("Önceki fark", "Previous change"), symbol: "chevron.up", iconOnly: true, size: .regular) { go(-1) }
                Text(verbatim: "\(current + 1) / \(result.count)").cardText(.label, WorkInk.gray, minimum: 0.85)
                    .workReading(current).frame(width: 52)
                    .accessibilityLabel(orbitText("Fark \(current + 1) / \(result.count)", "Change \(current + 1) of \(result.count)"))
                WorkButton(orbitText("Sonraki fark", "Next change"), symbol: "chevron.down", iconOnly: true, size: .regular) { go(1) }
            }
        }.frame(height: 32).padding(.top, 8)
    }

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if result.words {
                        ForEach(result.phrases(all: all)) { WorkPhraseRow(phrase: $0, changed: result.count > 0, current: $0.id == current) }
                    } else {
                        ForEach(result.lines(all: all)) { line in
                            if line.folded > 0 {
                                WorkFoldRow(count: line.folded) {
                                    all = true
                                    // The place of the fold becomes the first of its lines.
                                    target = -1 - line.id
                                }
                            } else {
                                WorkLineRow(line: line, current: line.group == current)
                            }
                        }
                    }
                }.workChange(current)
            }
            .onScrollGeometryChange(for: WorkEdges.self) { WorkEdges($0) } action: { _, now in edges = now }
            // An arrow puts a line at the upper edge, so the fade there is short.
            .workFade(edges, top: 4)
            .widgetInput(scrollOnly: true)
            .onChange(of: target) { _, id in
                guard let id else { return }
                target = nil
                withAnimation(CardLook.motion(.change, reduced: still || NSApp?.currentEvent?.type == .keyDown)) { reader.scrollTo(id, anchor: .top) }
            }
        }
    }
    private func go(_ step: Int) {
        index = WorkPager.turned(current, by: step, of: result.count)
        target = place(index)
    }
    private func place(_ change: Int) -> Int? {
        result.words ? change : result.lines(all: all).first { $0.group == change }?.id
    }
}

/// One line. The sign, the colour and the spoken word say the same.
private struct WorkLineRow: View {
    let line: WorkDiffLine
    let current: Bool
    private var tone: Color { line.change < 0 ? WorkInk.pink : WorkInk.mint }
    private var words: AttributedString {
        var mark = AttributedString(line.text.mark)
        mark.backgroundColor = tone.opacity(0.45)
        return AttributedString(line.text.start) + mark + AttributedString(line.text.end)
    }

    var body: some View {
        let blank = line.text.whole.isEmpty, same = line.change == 0
        HStack(alignment: .top, spacing: 0) {
            Text(verbatim: same ? "" : line.change < 0 ? "−" : "+").font(.system(size: 14, weight: .semibold, design: .monospaced)).foregroundStyle(tone)
                .frame(width: 18, alignment: .leading)
            Group {
                if blank { Text(orbitText("Boş satır", "Blank line")).font(.system(size: 14).italic()) }
                else { Text(words).font(.system(size: 14, design: .monospaced)) }
            }.foregroundStyle(same || blank ? WorkInk.gray : WorkInk.white)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled).widgetInput().takesKeys().frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8).padding(.vertical, 5).frame(minHeight: 27)
        .background(same ? Color.clear : tone.opacity(current ? 0.24 : 0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken(blank))
    }
    private func spoken(_ blank: Bool) -> String {
        let text = blank ? orbitText("Boş satır", "Blank line") : line.text.whole
        guard line.change != 0 else { return text }
        return (line.change < 0 ? orbitText("Silindi: ", "Removed: ") : orbitText("Eklendi: ", "Added: ")) + text
    }
}

private struct WorkFoldRow: View {
    let count: Int
    let open: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: open) {
            Text(WorkDiffResult.fold(count)).workType(12, over ? WorkInk.white : WorkInk.gray).monospacedDigit()
                .frame(maxWidth: .infinity).frame(height: 22).contentShape(Rectangle())
        }.buttonStyle(ClockPressure()).onHover { over = $0 }.accessibilityHint(orbitText("Bu satırları gösterir", "Shows these lines"))
    }
}

/// One change inside its sentence. What is gone is struck out, what is new is bold.
private struct WorkPhraseRow: View {
    let phrase: WorkDiffPhrase
    let changed: Bool
    let current: Bool
    private var sentence: Text {
        var parts: [Text] = []
        if !phrase.before.isEmpty { parts.append(Text(verbatim: phrase.before)) }
        if !phrase.removed.isEmpty { parts.append(Text(verbatim: phrase.removed).strikethrough().foregroundColor(WorkInk.pink)) }
        if !phrase.added.isEmpty { parts.append(Text(verbatim: phrase.added).fontWeight(.semibold).foregroundColor(WorkInk.mint)) }
        if !phrase.after.isEmpty { parts.append(Text(verbatim: phrase.after)) }
        guard let first = parts.first else { return Text(verbatim: "") }
        return parts.dropFirst().reduce(first) { $0 + Text(verbatim: " ") + $1 }
    }

    var body: some View {
        sentence.font(.system(size: 15)).foregroundStyle(changed ? WorkInk.white : WorkInk.gray).lineSpacing(2)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).widgetInput().takesKeys()
            .frame(maxWidth: .infinity, alignment: .leading).padding(8)
            .background(!changed ? Color.clear : current ? WorkInk.track : WorkInk.plate, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
    private var spoken: String {
        var parts: [String] = [phrase.before]
        if !phrase.removed.isEmpty { parts.append(orbitText("Silindi: ", "Removed: ") + phrase.removed + ".") }
        if !phrase.added.isEmpty { parts.append(orbitText("Eklendi: ", "Added: ") + phrase.added + ".") }
        parts.append(phrase.after)
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }
}
