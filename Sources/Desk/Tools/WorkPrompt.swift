import SwiftUI

/// Starts one of the nine fixed commands and reads what it prints.
private final class WorkCommandRun: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var stopped = false

    private func stop() {
        lock.lock()
        defer { lock.unlock() }
        stopped = true
        if process.isRunning { process.terminate() }
    }
    func run(_ command: WorkLocalCommand) async -> String? {
        await withTaskCancellationHandler {
            await Task.detached(priority: .utility) { [self] in execute(command) }.value
        } onCancel: { stop() }
    }
    private func execute(_ command: WorkLocalCommand) -> String? {
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: command.executable)
        process.arguments = command.rawValue.split(separator: " ").dropFirst().map(String.init)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        // The answers are read from the English output. Another language would change it.
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
        lock.lock()
        guard !stopped else { lock.unlock(); return nil }
        do { try process.run() } catch { lock.unlock(); return nil }
        lock.unlock()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 12) { [weak self] in self?.stop() }
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, bytes.count <= 262_144 else { return nil }
        return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .newlines)
    }
}

/// What the card shows. None of it is ever saved.
struct WorkPromptState {
    enum Result { case empty, output(String), failed, cleared }
    var command: WorkLocalCommand?
    var result = Result.empty
    /// The end of the last run that gave an answer.
    var date: Date?
    /// Seconds between two runs, 0 for one run at a time.
    var interval = 0
    /// Shows exactly what the command has printed.
    var raw = false
    var output: String? {
        if case .output(let text) = result { return text }
        return nil
    }
}

/// Asks this Mac one of nine questions. The answer comes first, the exact output of
/// the command is one step away in the menu.
struct WorkPrompt: View {
    private struct Run: Equatable {
        var id: UUID?
        var awake: Bool
    }
    @ObservedObject var tile: Tile
    @State private var state: WorkPromptState
    /// The run that the person has asked for. It stays while it repeats.
    @State private var request: UUID?
    @State private var running: UUID?
    @State private var slow = false
    @State private var visible = false
    @State private var over = false
    @State private var edges = WorkEdges()
    @FocusState private var focused: Step?
    @Environment(\.workStill) private var still

    init(tile: Tile) {
        self.init(tile: tile, tile.showsExample ? WorkPromptState(command: .calendar, result: .output(CardSamples.calendar)) : WorkPromptState())
    }
    init(tile: Tile, _ state: WorkPromptState, running: Bool = false) {
        self.tile = tile
        _state = State(initialValue: state)
        let id = running ? UUID() : nil
        _request = State(initialValue: id)
        _running = State(initialValue: id)
    }
    private var repeats: Bool { request != nil && state.interval > 0 }

    var body: some View {
        Group {
            if let command = state.command { page(command).workArrival() } else { questions }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
        .workSlow(running != nil, $slow)
        .workHideSensitive(clear)
        .onDisappear { request = nil }
        // A repetition rests while nobody can see the card and goes on at once afterwards.
        .task(id: Run(id: request, awake: visible || state.interval == 0)) { await ask() }
    }

    // MARK: Questions

    private var questions: some View {
        Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 8) {
                Text(orbitText("Mac’inden ne öğrenelim?", "What should we check?")).cardText(.title, WorkInk.white).frame(height: 32)
                    .accessibilityAddTraits(.isHeader)
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<3, id: \.self) { row in
                        GridRow {
                            ForEach(WorkLocalCommand.allCases[row * 3..<row * 3 + 3], id: \.self) { command in
                                // From one corner to the other, so a row does not wait for the one above it.
                                WorkQuestionButton(command: command) { choose(command) }.arrives(run, row + place(command) % 3, of: 5)
                            }
                        }
                    }
                }
            }
        }
    }
    private func place(_ command: WorkLocalCommand) -> Int { WorkLocalCommand.allCases.firstIndex(of: command) ?? 0 }
    private func choose(_ command: WorkLocalCommand) {
        // The answer to another question must not stand under the new name.
        if state.command != command {
            state.result = .empty
            state.date = nil
        }
        state.command = command
        request = UUID()
    }

    // MARK: Runs

    private func ask() async {
        guard let id = request, let command = state.command, !tile.isPreview, visible || state.interval == 0 else { return }
        while !Task.isCancelled, id == request {
            let turn = UUID()
            running = turn
            let text = await WorkCommandRun().run(command)
            if running == turn { running = nil }
            guard !Task.isCancelled, id == request else { return }
            if let text { state.result = .output(text) } else { state.result = .failed }
            state.date = text == nil ? nil : .now
            guard text != nil, state.interval > 0 else { request = nil; return }
            do { try await Task.sleep(for: .seconds(state.interval)) } catch { return }
        }
    }
    /// The Mac locks, sleeps or changes its user.
    private func clear() {
        // The example in the catalog holds nothing private.
        guard !tile.isPreview else { return }
        request = nil
        guard state.command != nil else { return }
        state.result = .cleared
        state.date = nil
    }

    // MARK: Answer

    private func page(_ command: WorkLocalCommand) -> some View {
        let output = state.output, answer = output.flatMap { WorkAnswer.read(command, $0) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                name(command)
                Spacer(minLength: 0)
                WorkMenu(orbitText("Komut seçenekleri", "Command options"), options(command, answer != nil))
            }.frame(height: 32)
            Group {
                switch state.result {
                case .empty: waiting
                case .failed:
                    message(orbitText("Yanıt alınamadı", "No answer"), WorkInk.ember,
                            orbitText("Komut tamamlanmadı. Tekrar dene ya da başka bir soru seç.", "The command didn’t finish. Try again or choose another question."))
                case .cleared:
                    message(orbitText("Çıktı temizlendi", "Output cleared"), WorkInk.white,
                            orbitText("Ekran kilitlenince veya Mac uyuyunca sonuç silinir.", "Results are removed when the Mac locks or sleeps."))
                case .output(let text):
                    if text.isEmpty { message(orbitText("Çıktı yok", "No output"), WorkInk.gray, nil) }
                    else if let answer, !state.raw { WorkAnswerView(answer: answer) }
                    else { exact(WorkOutputPage(text)) }
                }
            }.frame(width: 288, height: 208)
            footer
        }
    }

    private func name(_ command: WorkLocalCommand) -> some View {
        HStack(spacing: 6) {
            Text(command.name).cardText(.title, WorkInk.white)
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(over ? WorkInk.white : WorkInk.gray)
        }
        .frame(height: 32).accessibilityHidden(true)
        .overlay {
            // A menu draws its own label too small, so the words lie under a clear one.
            GeometryReader { room in
                Menu { WorkCommandList(commands: choices(command)) } label: {
                    Color.clear.frame(width: room.size.width, height: room.size.height).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: room.size.width, height: room.size.height)
                .disabled(running != nil).accessibilityLabel(command.name)
                .accessibilityHint(orbitText("Başka bir soru seçer", "Chooses another question")).help(command.rawValue)
            }
        }
        .widgetInput().onHover { over = $0 }
    }
    private func choices(_ chosen: WorkLocalCommand) -> [WorkCommand] {
        WorkLocalCommand.allCases.map { command in
            WorkCommand(command.name + " (" + command.rawValue + ")", checked: command == chosen) { choose(command) }
        }
    }
    private func options(_ command: WorkLocalCommand, _ answered: Bool) -> [WorkCommand] {
        let exact = state.raw || (state.output != nil && !answered)
        let pauses: [WorkCommand] = [0, 5, 15, 60].map { (seconds: Int) -> WorkCommand in
            let name = seconds == 0 ? orbitText("Elle", "Manual") : orbitText("\(seconds) sn", "\(seconds) s")
            return WorkCommand(name, checked: seconds == state.interval) { state.interval = seconds }
        }
        return [
            WorkCommand(orbitText("Komutun çıktısını göster", "Show command output"), checked: exact, enabled: answered) { state.raw.toggle() },
            WorkCommand(orbitText("Tekrar", "Repeat"), enabled: request == nil, children: pauses),
            WorkCommand(orbitText("Çalışan komut: ", "Command: ") + command.rawValue, enabled: false, separated: true)
        ]
    }

    /// Nothing is there yet, or the first run was stopped.
    @ViewBuilder private var waiting: some View {
        if request == nil {
            message(orbitText("Henüz yanıt yok", "No answer yet"), WorkInk.white,
                    orbitText("Yanıtı görmek için çalıştır.", "Run it to see the answer."))
        } else if slow {
            spinner(.regular)
        } else {
            Color.clear
        }
    }
    @ViewBuilder private func spinner(_ size: ControlSize) -> some View {
        if still {
            Image(systemName: "hourglass").font(.system(size: size == .regular ? 28 : 11)).foregroundStyle(WorkInk.gray)
        } else {
            ProgressView().controlSize(size)
        }
    }
    private func message(_ title: String, _ color: Color, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).cardText(.figure, color)
            if let text {
                Text(text).font(.system(size: 13, weight: .medium)).lineSpacing(1.5).foregroundStyle(WorkInk.gray).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func exact(_ output: WorkOutputPage) -> some View {
        let text = Text(verbatim: output.text).font(.system(size: output.points, design: .monospaced)).foregroundStyle(WorkInk.white)
        if output.fits {
            text.fixedSize().textSelection(.enabled).widgetInput().takesKeys()
        } else {
            ScrollView([.vertical, .horizontal]) {
                text.fixedSize().textSelection(.enabled).widgetInput().takesKeys().frame(minWidth: 288, minHeight: 208, alignment: .topLeading)
            }
            .onScrollGeometryChange(for: WorkEdges.self) { WorkEdges($0) } action: { _, now in edges = now }
            .workFade(edges).widgetInput(scrollOnly: true)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 6) {
            if slow, state.output != nil { spinner(.mini).frame(width: 14, height: 14) }
            Text(verbatim: status).workType(11, WorkInk.gray, minimum: 1).monospacedDigit()
            Spacer(minLength: 0)
            // Short work leaves the button as it is, so nothing flickers.
            switch step {
            case .stop:
                WorkButton(orbitText("Durdur", "Stop"), symbol: "stop.fill", size: .regular) { request = nil }
                    .fixedSize().keyboardShortcut(".", modifiers: .command).focused($focused, equals: .stop)
            case .retry:
                WorkButton(orbitText("Tekrar dene", "Try again"), WorkInk.ice, symbol: "arrow.clockwise", size: .regular, action: run).fixedSize()
                    .focused($focused, equals: .retry)
            case .run:
                WorkButton(orbitText("Çalıştır", "Run"), WorkInk.ice, symbol: "play.fill", size: .regular, action: run).fixedSize()
                    .focused($focused, equals: .run)
            }
        }.frame(height: 32).keyboardPass($focused, when: step) { $0 == step ? nil : step }
    }
    private enum Step: Hashable { case run, stop, retry }
    private var step: Step {
        if repeats || (slow && request != nil) { return .stop }
        if case .failed = state.result { return .retry }
        return .run
    }
    private func run() { if running == nil { request = UUID() } }
    private var status: String {
        if tile.showsExample { return orbitText("Örnek veri", "Example data") }
        if slow, request != nil { return orbitText("Çalışıyor…", "Running…") }
        guard let date = state.date else { return "" }
        let time = OrbitFormat.current.time(date, seconds: true)
        return repeats ? orbitText("\(state.interval) sn’de bir · ", "Every \(state.interval) s · ") + time : orbitText("Çalıştı · ", "Ran at ") + time
    }
}

/// One question of the first page.
private struct WorkQuestionButton: View {
    let command: WorkLocalCommand
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: command.symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(over ? WorkInk.white : WorkInk.gray).frame(height: 24)
                Text(command.name).font(.system(size: 12, weight: .medium)).foregroundStyle(WorkInk.white).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.92).frame(height: 30, alignment: .top)
            }
            .padding(.horizontal, 6).padding(.top, 5).frame(maxWidth: .infinity).frame(height: 77)
            .background(over ? WorkInk.track : WorkInk.plate, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(CardPress(dims: true)).onHover { over = $0 }.help(command.rawValue)
        .accessibilityLabel(command.name).accessibilityHint(orbitText("Komutu çalıştırır", "Runs the command"))
    }
}

/// The answer in one large value with a few facts, or in large rows if there is no
/// single value.
private struct WorkAnswerView: View {
    let answer: WorkAnswer
    private var large: Bool { answer.value.isEmpty }

    var body: some View {
        // The first answer comes as a wave. One that repeats only changes its values.
        Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 0) {
                if !large {
                    amount(answer.value, answer.unit, 34).arrives(run, 0, of: count)
                    if !answer.caption.isEmpty {
                        Text(answer.caption).workType(13, WorkInk.gray, minimum: 0.85).frame(height: 18).arrives(run, 1, of: count)
                    }
                }
                ForEach(answer.rows.indices, id: \.self) { index in
                    if index > 0 { Rectangle().fill(WorkInk.track).frame(height: 1) }
                    line(answer.rows[index]).padding(.top, index == 0 && !large ? 14 : 0).arrives(run, index + (large ? 0 : 2), of: count)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    /// All parts of the wave: the large value, its caption and the rows.
    private var count: Int { answer.rows.count + (large ? 0 : 2) }
    private func line(_ row: WorkAnswer.Row) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(row.label).workType(large ? 15 : 13, WorkInk.gray).layoutPriority(1)
            Spacer(minLength: 0)
            if large {
                amount(row.value, row.unit, 28)
            } else {
                Text(verbatim: row.unit.isEmpty ? row.value : row.value + " " + row.unit).workType(15, WorkInk.white, .semibold, minimum: 0.9)
                    .monospacedDigit().truncationMode(.tail).help(row.value)
            }
        }
        .frame(height: large ? 48 : 32).accessibilityElement(children: .combine)
    }
    private func amount(_ value: String, _ unit: String, _ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value).clockType(size, WorkInk.white, .medium, minimum: size > 28 ? 0.82 : 1).workReading(value)
            if !unit.isEmpty { Text(unit).workType(17, WorkInk.gray) }
        }
    }
}
