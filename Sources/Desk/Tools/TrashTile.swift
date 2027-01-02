import SwiftUI

/// The last answer of Finder. A number stays with its time until a new one
/// comes, also when Finder does not answer in between.
struct TrashCount: Equatable {
    enum Trouble { case refused, silent, failed }
    enum Answer: Equatable { case items(Int), trouble(Trouble) }
    private(set) var items: Int?
    private(set) var date: Date?
    private(set) var trouble: Trouble?

    init(items: Int? = nil, date: Date? = nil, trouble: Trouble? = nil) {
        self.items = items
        self.date = date
        self.trouble = trouble
    }
    static func number(ok: Bool, text: String) -> Int? {
        guard ok, let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)), value >= 0 else { return nil }
        return value
    }
    /// AppleScript ends a message with its number. A run that took too long says nothing.
    static func answer(ok: Bool, text: String) -> Answer {
        if let items = number(ok: ok, text: text) { return .items(items) }
        if text.contains("-1743") { return .trouble(.refused) }
        return .trouble(text.isEmpty || text.contains("-1712") ? .silent : .failed)
    }
    mutating func take(_ answer: Answer, at now: Date) {
        switch answer {
        case .items(let count): self = Self(items: count, date: now)
        case .trouble(let reason): trouble = reason
        }
    }

    /// The person has emptied the Trash since the number before. A first count that finds nothing tells no such thing.
    static func emptied(_ before: Int?, _ now: Int?) -> Bool { (before ?? 0) > 0 && now == 0 }

    /// Nil while nobody knows it. An unread Trash is not an empty one.
    var full: Bool? { items.map { $0 > 0 } }
    var amount: String { items.map { OrbitFormat.current.number(Double($0), grouping: true) } ?? "" }
    /// A very long number stands alone.
    var unit: String? {
        guard let items, items > 0, items < 100_000 else { return nil }
        return orbitText("öğe", items == 1 ? "item" : "items")
    }
    var spoken: String {
        guard let items else { return reason ?? "" }
        return items == 0 ? orbitText("Boş", "Empty") : amount + " " + orbitText("öğe", items == 1 ? "item" : "items")
    }
    var reason: String? {
        switch trouble {
        case .refused: return orbitText("Finder izni kapalı", "Finder access is off")
        case .silent: return orbitText("Finder yanıt vermedi", "Finder didn’t answer")
        case .failed: return orbitText("Sayılamadı", "Couldn’t count")
        case nil: return nil
        }
    }
}

/// How much lies in the Trash. Finder is asked after a press, never before. The
/// card cannot empty the Trash.
struct WorkTrash: View {
    private let example: Bool
    /// An example and a picture of a running count never ask Finder.
    private let live: Bool
    @State private var count: TrashCount
    @State private var request: UUID?
    /// The Trash did not open. The line says so for a while.
    @State private var closed: Bool

    init(example: Bool = false, count: TrashCount = .init(), counting: Bool = false, closed: Bool = false) {
        self.example = example
        live = !example && !counting
        _count = State(initialValue: example ? TrashCount(items: 12) : count)
        _request = State(initialValue: counting ? UUID() : nil)
        _closed = State(initialValue: closed)
    }
    private var counting: Bool { request != nil }
    private enum Step: Hashable { case count, again }
    @FocusState private var focused: Step?
    /// How far the check beside “Empty” is drawn. It comes once, when a new count finds that the Trash was emptied.
    @State private var check = 0.0
    /// The bin gives way for a moment and comes back, as if the last bag had just left it.
    @State private var light = false
    @Environment(\.workStill) private var still

    var body: some View {
        Arriving(ready: true) { face($0) }.workChange(count).workChange(counting).workChange(closed)
        .onChange(of: count.items) { old, now in if TrashCount.emptied(old, now) { finish() } else { check = 0 } }
        .task(id: request) { await ask() }
        .task(id: closed) {
            guard closed else { return }
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            closed = false
        }
        .onDisappear { request = nil }
    }
    private func finish() {
        guard !still else { return }
        check = 0
        withAnimation(.timingCurve(0.77, 0, 0.175, 1, duration: 0.3)) { check = 1 }
        withAnimation(CardLook.motion(.press, reduced: false)) { light = true } completion: {
            withAnimation(CardLook.travel(reduced: false)) { light = false }
        }
    }
    private func face(_ run: Double) -> some View {
        HStack(alignment: .top, spacing: 12) {
            picture.scaleEffect(x: light ? 1.05 : 1, y: light ? 0.94 : 1, anchor: .bottom).padding(.top, 16).fileArrival(run, 1, of: 2)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(orbitText("Çöp Sepeti", "Trash")).cardText(.label, WorkInk.gray).frame(height: 18)
                    answer.frame(width: 164, height: 78, alignment: .topLeading)
                }.accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                buttons
            }.fileArrival(run, 0, of: 2)
        }
        // With the edge of the tool cards 20 points to the letters, the picture and the buttons.
        .padding(.horizontal, 4).padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Picture

    private var picture: some View {
        Button { open() } label: { TrashPicture(full: count.full ?? false, known: count.full != nil).frame(width: 104, height: 104).contentShape(Rectangle()) }
            .buttonStyle(CardPress(dims: true)).focusable(false).help(orbitText("Finder’da aç", "Open in Finder"))
            // The button beside it does the same and is read instead.
            .accessibilityHidden(true)
    }

    // MARK: Number

    @ViewBuilder private var answer: some View {
        if let items = count.items {
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if items == 0 {
                        Text(orbitText("Boş", "Empty")).cardText(.figure, WorkInk.white).overlay(alignment: .trailing) { done }
                    } else {
                        amount(items)
                    }
                }.frame(height: 52)
                line.frame(height: 16)
            }
        } else if counting {
            VStack(alignment: .leading, spacing: 2) {
                ProgressView().controlSize(.small).frame(height: 52)
                note(orbitText("Finder sayıyor…", "Finder is counting…"))
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: count.reason ?? orbitText("Henüz sayılmadı", "Not counted yet")).cardText(.title, WorkInk.white)
                    .frame(height: 26)
                Text(verbatim: closed ? unopened : explanation).font(CardLook.Role.note.font).foregroundStyle(closed ? WorkInk.ember : WorkInk.gray)
                    .lineLimit(3).minimumScaleFactor(0.92).frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
    /// Only the digits that differ roll on. A number that needs the whole line becomes a little smaller and changes at once.
    @ViewBuilder private func amount(_ items: Int) -> some View {
        if items < 1_000 {
            CardNumber(value: Double(items), unit: count.unit ?? "", color: WorkInk.white, quiet: WorkInk.gray) { OrbitFormat.current.number($0) }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: count.amount).cardText(.hero, WorkInk.white, minimum: 0.7)
                if let unit = count.unit { Text(verbatim: unit).workType(17, WorkInk.gray).fixedSize() }
            }
        }
    }
    private var done: some View {
        CheckMark().trim(from: 0, to: check).stroke(WorkInk.mint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .frame(width: 15, height: 12).offset(x: 25).accessibilityHidden(true)
    }
    private var explanation: String {
        switch count.trouble {
        case .refused: return orbitText("Otomasyon ayarlarında Orbit için Finder’ı aç.", "Turn on Finder for Orbit in the Automation settings.")
        case .silent, .failed: return orbitText("Finder meşgul olabilir. Biraz sonra yeniden dene.", "Finder may be busy. Try again in a moment.")
        case nil: return orbitText("Orbit sayıyı Finder’dan alır. macOS bir kez izin sorar.", "Orbit asks Finder for the number. macOS asks you once.")
        }
    }
    private var unopened: String { orbitText("Çöp Sepeti açılamadı", "Couldn’t open Trash") }
    private var age: WorkAge {
        WorkAge(kind: .counted, date: count.date, failed: count.trouble != nil, reason: count.reason, example: example)
    }
    /// The time of the number, or what went wrong with the last try.
    @ViewBuilder private var line: some View {
        if closed {
            note(unopened, WorkInk.ember)
        } else if count.trouble == .refused {
            Button { allow() } label: { warning(orbitText("Finder izni kapalı", "Finder access is off")) }
                .buttonStyle(CardPress(dims: true)).help(orbitText("İzni aç", "Open Settings") + "\n" + age.help())
                .accessibilityHint(orbitText("İzni aç", "Open Settings"))
        } else {
            TimelineView(.everyMinute) { now in
                let text = age.text(now.date, short: true)
                ZStack(alignment: .leading) { if count.trouble != nil { warning(text) } else { note(text) } }.help(age.help(now.date))
            }
        }
    }
    private func note(_ text: String, _ color: Color = WorkInk.gray) -> some View {
        Text(verbatim: text).workType(12, color, minimum: 0.92).monospacedDigit()
    }
    private func warning(_ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(WorkInk.gold).accessibilityHidden(true)
            note(text, WorkInk.gold)
        }
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: 8) {
            if count.items != nil {
                WorkButton(orbitText("Finder’da aç", "Open in Finder"), size: .regular) { open() }
                WorkButton(orbitText("Yeniden say", "Count again"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: counting) { request = UUID() }
                    .focused($focused, equals: .again)
            } else {
                if count.trouble == .refused, !counting {
                    WorkButton(orbitText("İzni aç", "Open Settings"), WorkInk.ice, size: .regular) { allow() }
                    WorkButton(orbitText("Yeniden say", "Count again"), symbol: "arrow.clockwise", iconOnly: true, size: .regular) { request = UUID() }
                        .focused($focused, equals: .again)
                } else {
                    WorkButton(count.trouble == nil ? orbitText("Öğeleri say", "Count items") : orbitText("Tekrar dene", "Retry"), WorkInk.ice, size: .regular) { if !counting { request = UUID() } }
                        .keyboardRest(counting).focused($focused, equals: .count)
                    WorkButton(orbitText("Finder’da aç", "Open in Finder"), symbol: "folder", iconOnly: true, size: .regular) { open() }
                }
            }
        }
        // The first count makes room for the button that counts again.
        .keyboardPass($focused, when: counting) { $0 == .count && !counting && (count.items != nil || count.trouble == .refused) ? .again : nil }
    }
    private func open() {
        guard live else { return }
        let trash = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")
        closed = !NSWorkspace.shared.open(trash)
    }
    private func allow() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
    }
    private func ask() async {
        guard live, let token = request else { return }
        closed = false
        let response = await WorkOutput.run("/usr/bin/osascript", ["-e", "tell application \"Finder\" to count items of trash"], seconds: 45)
        guard !Task.isCancelled, token == request else { return }
        count.take(TrashCount.answer(ok: response.ok && !response.truncated, text: response.text), at: .now)
        request = nil
        AccessibilityNotification.Announcement(orbitText("Çöp Sepeti", "Trash") + ", " + (count.reason ?? count.spoken)).post()
    }
}

/// The picture that macOS itself draws for a full and an empty Trash. Until it
/// arrives, and if it never does, a symbol says the same.
private struct TrashPicture: View {
    let full: Bool
    /// Without an answer the picture steps back behind a question mark.
    let known: Bool
    /// Fine enough for a card at twice its size on a Retina display.
    private static let pixels = 512
    @State private var pictures = [Bool: CGImage]()

    init(full: Bool, known: Bool) {
        self.full = full
        self.known = known
        var known = [Bool: CGImage]()
        for full in [false, true] { known[full] = FileIcons.cached("system.\(Self.name(full)).\(Self.pixels)") }
        _pictures = State(initialValue: known)
    }
    private static func name(_ full: Bool) -> NSImage.Name { full ? NSImage.trashFullName : NSImage.trashEmptyName }

    var body: some View {
        ZStack {
            Group {
                if let picture = pictures[full] {
                    Image(decorative: picture, scale: 1).resizable().interpolation(.high).id(full).transition(.opacity)
                } else {
                    Image(systemName: full ? "trash.fill" : "trash").font(.system(size: 56, weight: .light)).foregroundStyle(WorkInk.gray).transition(.opacity)
                }
            }.opacity(known ? 1 : 0.42)
            if !known { Image(systemName: "questionmark").font(.system(size: 34, weight: .semibold)).foregroundStyle(WorkInk.white).transition(.opacity) }
        }
        .workChange(pictures.count).workChange(known)
        .task {
            for full in [self.full, !self.full] where pictures[full] == nil {
                let picture = await FileIcons.system(Self.name(full), pixels: Self.pixels)
                guard !Task.isCancelled else { return }
                pictures[full] = picture
            }
        }
    }
}
