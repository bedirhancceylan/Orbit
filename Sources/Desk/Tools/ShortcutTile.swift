import SwiftUI

/// The cards for home shortcuts and for shortcuts. The fewer names there are,
/// the larger their tiles. Every question and every answer stands in the line on
/// top, away from the tiles, so a double click on one can never run it.
struct ShortcutTile: View {
    @ObservedObject var tile: Tile
    @State private var run: WorkShortcutRun
    @State private var typing: Bool
    @State private var draft: String
    @State private var refused: String?
    @State private var notice: WorkNotice?
    /// Shows for a moment where a name is that was there already.
    @State private var mark: String?
    /// The shortcut behind a name when it ran first. Another one under the same
    /// name has to be chosen again.
    @State private var confirmed = [String: UUID]()
    @State private var overSpare = false
    @FocusState private var focus: String?
    @Environment(\.workStill) private var still

    /// The states are given only for the pictures of them.
    init(tile: Tile, run: WorkShortcutRun = .init(), typing: Bool = false, draft: String = "", refused: String? = nil, notice: WorkNotice? = nil) {
        self.tile = tile
        _run = State(initialValue: run)
        _typing = State(initialValue: typing)
        _draft = State(initialValue: draft)
        _refused = State(initialValue: refused)
        _notice = State(initialValue: notice)
    }

    private var home: Bool { tile.kind == .home }
    private var limit: Int { WorkShortcut.limit(home: home) }
    private var addText: String { orbitText("Kestirme ekle", "Add shortcut") }
    private var prompt: String { orbitText("Kestirmenin tam adı", "Exact shortcut name") }
    private var hint: String { orbitText("Adı Kestirmeler’deki gibi yaz.", "Type the name as it appears in Shortcuts.") }

    var body: some View {
        let names = tile.workItems
        Group {
            if names.isEmpty {
                WorkTypingIntro(kind: tile.kind,
                                title: home ? orbitText("Ev sahnelerini buradan çalıştır", "Run your home scenes here") : orbitText("Kestirmelerini buradan çalıştır", "Run your shortcuts here"),
                                text: home ? orbitText("Kestirmeler uygulamasında hazırladığın bir kestirmenin adını ekle.", "Add the name of a shortcut you made in the Shortcuts app.")
                                    : orbitText("Kestirmeler uygulamasındaki adını yazarak ekle.", "Add one by the name shown in the Shortcuts app."),
                                button: addText, prompt: prompt, hint: hint, refused: refused, draft: $draft, typing: $typing, notice: $notice, submit: add, cancel: endTyping)
            } else {
                VStack(spacing: 8) {
                    line(names).frame(height: 32)
                    grid(names)
                }.frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .onChange(of: draft) { refused = nil }
        // The mark on a tile lasts as long as the words that explain it.
        .onChange(of: notice?.id) { _, id in if id == nil { run.settle() } }
        .task(id: run.running) { await perform() }
        .task(id: mark) {
            guard mark != nil else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { mark = nil }
        }
        .workHideSensitive(clear)
        .onDisappear(perform: clear)
    }

    // MARK: The line on top

    private func line(_ names: [String]) -> some View {
        ZStack {
            if let name = run.asked {
                // Return is the press on Run and Escape the one on Cancel.
                WorkQuestion(text: "“\(name)”", action: orbitText("Çalıştır", "Run"), confirm: confirm) { run.cancel() }
                    .keyboardShortcut(.defaultAction).transition(.opacity)
            } else if typing {
                WorkTypingLine(prompt: prompt, text: $draft, submit: add, cancel: endTyping).transition(.opacity)
            } else {
                WorkHeader(home ? orbitText("Ev kestirmeleri", "Home shortcuts") : orbitText("Kestirmeler", "Shortcuts"), notice: $notice) {
                    WorkMenu(orbitText("Kart seçenekleri", "Card options"), commands(names))
                }.transition(.opacity)
            }
        }.workChange(run.asked).workChange(typing)
    }
    private func commands(_ names: [String]) -> [WorkCommand] {
        let full = names.count >= limit, idle = run.running == nil
        return [
            WorkCommand(full ? orbitText("En fazla \(limit) kestirme", "Up to \(limit) shortcuts") : addText, "plus", enabled: !full && idle, action: startTyping),
            WorkCommand(orbitText("Kaldır", "Remove"), enabled: idle, separated: true, children: names.map { name in WorkCommand(name) { remove(name) } })
        ]
    }

    // MARK: The tiles

    private func grid(_ names: [String]) -> some View {
        let plan = WorkSceneGrid(names.count), idle = run.running == nil
        // The tiles arrive once, one after the other. Later a new one comes and the others make room for it.
        return Arriving(ready: true) { part in
            ZStack(alignment: .topLeading) {
                ForEach(Array(names.prefix(plan.count).enumerated()), id: \.element) { index, name in
                    let place = plan.frame(index)
                    scene(name, plan)
                        .disabled(!idle && run.running != name)
                        .opacity(run.asked != nil && run.asked != name ? 0.42 : 1)
                        .frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY)
                        .workPart(part, index, of: plan.count).transition(.opacity)
                }
                if let place = plan.spare {
                    spare(plan).disabled(!idle).opacity(run.asked != nil ? 0.42 : 1)
                        .frame(width: place.width, height: place.height).offset(x: place.minX, y: place.minY)
                        .workPart(part, plan.count, of: plan.count).transition(.opacity)
                }
            }
        }
        .frame(width: WorkSceneGrid.room.width, height: WorkSceneGrid.room.height, alignment: .topLeading)
        .disabled(typing).animation(CardLook.travel(reduced: still), value: names).workChange(run)
        .onMoveCommand { way in
            guard let name = focus, let index = names.firstIndex(of: name) else { return }
            let step: WorkSceneGrid.Way = way == .left ? .left : way == .right ? .right : way == .up ? .up : .down
            focus = names[plan.next(index, step)]
        }
        .overlay(alignment: .top) {
            if typing { WorkTypingHint(text: refused ?? hint, failed: refused != nil).transition(.opacity) }
        }.workChange(typing)
    }
    private func scene(_ name: String, _ plan: WorkSceneGrid) -> some View {
        WorkScene(name: name, glyph: .pick(name, home: home), plan: plan, running: run.running == name,
                  answer: run.answer?.name == name ? run.answer?.good : nil, ringed: run.asked == name || mark == name || focus == name) { ask(name) }
            .focused($focus, equals: name).focusEffectDisabled()
            .onKeyPress(.return) {
                if run.asked == name { confirm() } else { ask(name) }
                return .handled
            }
            .onDeleteCommand { remove(name) }
            .workCommands([WorkCommand(orbitText("Çalıştır…", "Run…"), "play.fill", enabled: run.running == nil) { ask(name) },
                           WorkCommand(orbitText("Kaldır", "Remove"), "trash", destructive: true, enabled: run.running == nil, separated: true) { remove(name) }])
    }
    /// The menu holds the same command, so the keyboard and VoiceOver skip it.
    private func spare(_ plan: WorkSceneGrid) -> some View {
        let shape = RoundedRectangle(cornerRadius: plan.radius, style: .continuous)
        return Button(action: startTyping) {
            Label(orbitText("Ekle", "Add"), systemImage: "plus").workType(14, WorkInk.gray, .semibold)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { shape.strokeBorder(WorkInk.track, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(ClockPressure()).workHover($overSpare, inset: 0, radius: plan.radius).help(addText)
        .focusable(false).accessibilityHidden(true)
    }

    // MARK: What a press does

    private func ask(_ name: String) {
        guard !tile.isPreview, run.running == nil, run.asked != name else { return }
        endTyping()
        notice = nil
        // The keyboard follows a click, so that Return means the name on top.
        if focus != nil { focus = name }
        run.ask(name)
        AccessibilityNotification.Announcement(orbitText("“\(name)” çalıştırılsın mı?", "Run “\(name)”?")).post()
    }
    private func confirm() {
        if let event = NSApp.currentEvent, event.type == .keyDown {
            // A Return that is still held after it chose the tile must not run it too.
            if event.isARepeat { return }
            // With the keyboard on another tile it chooses that one.
            if let focus, focus != run.asked {
                ask(focus)
                return
            }
        }
        run.confirm()
    }
    private func perform() async {
        guard let name = run.running, !tile.isPreview else { return }
        let target = await WorkShortcut.find(name)
        guard !Task.isCancelled, run.running == name else { return }
        guard tile.workItems.contains(name) else {
            run.clear()
            return
        }
        guard let target, confirmed[name] == nil || confirmed[name] == target else {
            run.finish(name, good: false)
            notice = .failed(orbitText("Kestirme eşleşmedi. Yeniden seç.", "No unique match. Choose again."))
            return
        }
        confirmed[name] = target
        let good = await WorkShortcut.run(target)
        guard !Task.isCancelled, run.running == name else { return }
        run.finish(name, good: good)
        notice = good ? .done(orbitText("Kestirme çalıştırıldı.", "Shortcut ran."))
            : .failed(orbitText("Kestirme çalışmadı. Yeniden dene.", "Shortcut didn’t run. Try again."))
    }

    private func startTyping() {
        guard !tile.isPreview else { return }
        notice = nil
        run.cancel()
        typing = true
    }
    private func endTyping() {
        typing = false
        draft = ""
        refused = nil
    }
    private func add() {
        let name = draft.trimmingCharacters(in: .whitespacesAndNewlines), names = tile.workItems
        guard !name.isEmpty, !tile.isPreview else { return }
        guard names.contains(name) || WorkShortcut.allowed(name, count: names.count, home: home) else {
            refused = names.count < limit ? hint : orbitText("Liste dolu.", "List is full.")
            AccessibilityNotification.Announcement(refused ?? "").post()
            return
        }
        if names.contains(name) { mark = name } else { tile.workItems = names + [name] }
        endTyping()
    }
    private func remove(_ name: String) {
        var names = tile.workItems
        guard !tile.isPreview, run.running == nil, let index = names.firstIndex(of: name) else { return }
        let removal = WorkReadingQueue.Removal(url: name, index: index)
        names.remove(at: index)
        tile.workItems = names
        confirmed.removeValue(forKey: name)
        endTyping()
        run.clear()
        notice = .undo(orbitText("“\(name)” kaldırıldı", "“\(name)” removed"), keyboard: focus == name) { tile.workItems = removal.restoring(tile.workItems) }
    }
    private func clear() {
        endTyping()
        run.clear()
        notice = nil
        mark = nil
    }
}

/// One scene in one of three sizes. The picture gives its place to the progress
/// and then to the result, so the name never moves.
private struct WorkScene: View {
    let name: String
    let glyph: WorkGlyph
    let plan: WorkSceneGrid
    let running: Bool
    /// True after a run that went well, false after one that did not.
    let answer: Bool?
    let ringed: Bool
    let action: () -> Void
    @State private var over = false
    @Environment(\.workStill) private var still

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: plan.radius, style: .continuous)
        Button(action: action) {
            content.background(over ? WorkInk.track : WorkInk.plate, in: shape)
                .overlay { shape.strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ringed ? 1 : 0) }
                .contentShape(shape).animation(still ? nil : .easeOut(duration: 0.12), value: over)
        }
        .buttonStyle(ClockPressure()).onHover { over = $0 }.help(name)
        .accessibilityLabel(name).accessibilityValue(state).accessibilityHint(orbitText("Onay ister", "Asks before running"))
    }
    @ViewBuilder private var content: some View {
        switch plan.size {
        case .large:
            VStack(alignment: .leading, spacing: 6) {
                mark(28).frame(height: 28)
                Spacer(minLength: 0)
                title(17, minimum: 0.82)
            }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .medium:
            HStack(spacing: 9) {
                mark(22).frame(width: 24, height: 24)
                title(15, minimum: 0.87)
            }.padding(.leading, 11).padding(.trailing, 10).frame(maxHeight: .infinity)
        case .small:
            HStack(spacing: 5) {
                mark(15).frame(width: 20, height: 20)
                title(14, minimum: 0.86)
            }.padding(.leading, 9).padding(.trailing, 10).frame(maxHeight: .infinity)
        }
    }
    private func title(_ size: CGFloat, minimum: CGFloat) -> some View {
        Text(verbatim: name).font(.system(size: size, weight: .semibold)).foregroundStyle(WorkInk.white)
            .lineLimit(plan.lines).minimumScaleFactor(minimum).truncationMode(.tail).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func mark(_ size: CGFloat) -> some View {
        ZStack {
            if running {
                ProgressView().controlSize(.small).transition(.opacity)
            } else if answer == true {
                SceneCheck(side: size).transition(.opacity)
            } else {
                Image(systemName: symbol).font(.system(size: size, weight: size > 20 ? .medium : .semibold)).foregroundStyle(ink).id(symbol).transition(.opacity)
            }
        }
    }
    private var symbol: String { answer == false ? "exclamationmark.circle.fill" : glyph.symbol }
    private var ink: Color { answer == false ? WorkInk.ember : glyph.tint.color }
    private var state: String {
        if running { return orbitText("Çalışıyor", "Running") }
        guard let answer else { return "" }
        return answer ? orbitText("Kestirme çalıştırıldı.", "Shortcut ran.") : orbitText("Kestirme çalışmadı.", "Shortcut didn’t run.")
    }
}

/// A shortcut that ran well closes its ring and draws its check, once for each run.
private struct SceneCheck: View {
    let side: CGFloat
    var body: some View {
        let pen = StrokeStyle(lineWidth: max(1.5, side * 0.09), lineCap: .round, lineJoin: .round)
        Arriving(ready: true) { run in
            ZStack {
                Circle().trim(from: 0, to: run).stroke(WorkInk.mint, style: pen).rotationEffect(.degrees(-90)).padding(pen.lineWidth / 2)
                CheckMark().trim(from: 0, to: run).stroke(WorkInk.mint, style: pen).frame(width: side * 0.4, height: side * 0.32)
            }.frame(width: side, height: side)
        }.accessibilityHidden(true)
    }
}

extension WorkGlyph.Tint {
    var color: Color {
        switch self {
        case .mint: return WorkInk.mint
        case .violet: return WorkInk.violet
        case .ice: return WorkInk.ice
        case .gold: return WorkInk.gold
        case .pink: return WorkInk.pink
        case .lime: return WorkInk.lime
        case .ember: return WorkInk.ember
        }
    }
}
