import SwiftUI
import Combine

/// Only charge intervals whose foreground app was observed, never a window
/// title. Gaps, idle time and old calendar days are not carried forward.
struct UsageDay: Codable, Equatable {
    var date: Date
    var values: [String: Double] = [:]
    var total: Double { values.values.reduce(0, +) }
    var top: [(key: String, value: Double)] {
        Array(values.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(3))
    }
    init(now: Date, calendar: Calendar = .current) { date = calendar.startOfDay(for: now) }
    init(raw: String?, now: Date, calendar: Calendar = .current) {
        self.init(now: now, calendar: calendar)
        guard let raw, let day = try? JSONDecoder().decode(Self.self, from: Data(raw.utf8)),
              day.date == date else { return }
        values = day.values.filter { !$0.key.isEmpty && $0.value.isFinite && (0...90_000).contains($0.value) }
    }
    mutating func record(_ app: String?, from previous: Date?, to now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        if today != date { date = today; values.removeAll() }
        guard let previous, let app, !app.isEmpty else { return }
        let elapsed = now.timeIntervalSince(previous)
        guard elapsed > 0 && elapsed < 10 else { return }
        let seconds = min(elapsed, now.timeIntervalSince(today))
        if seconds > 0 { values[app, default: 0] += seconds }
    }
}

@MainActor final class ApplicationUsage: ObservableObject {
    // No persistent "enabled" flag. Reopening Orbit always requires a new
    // explicit start. Hosts of the same tile share one timer.
    private static let active = NSMapTable<Tile, ApplicationUsage>(keyOptions: [.weakMemory, .objectPointerPersonality],
                                                                  valueOptions: .strongMemory)
    static func session(for tile: Tile) -> ApplicationUsage {
        if let current = active.object(forKey: tile) { return current }
        let session = ApplicationUsage(tile: tile)
        active.setObject(session, forKey: tile)
        return session
    }

    @Published private(set) var day: UsageDay
    @Published private(set) var tracking = false
    @Published private(set) var idle = false
    @Published private(set) var stopped = false
    private weak var tile: Tile?
    private var previous: Date?
    private var foreground: String?
    private var clients: Set<UUID> = []
    private var loop: Task<Void, Never>?
    private var activation: AnyCancellable?
    private var gateToken: AnyCancellable?
    private var suspended = false

    private var calendarToken: AnyCancellable?
    private let now: () -> Date
    private let sample: () -> (inactive: Bool, name: String?)
    private let activations: NotificationCenter?

    init(tile: Tile, gate: MeterPowerGate? = nil, now: @escaping () -> Date = { .now },
         sample: (() -> (inactive: Bool, name: String?))? = nil,
         activations: NotificationCenter? = nil, changes: NotificationCenter = .default) {
        self.tile = tile
        self.now = now
        self.day = UsageDay(now: now())
        self.sample = sample ?? Self.foregroundSample
        self.activations = activations
        // A visible, stopped card has no sampling timer. It must still stop
        // offering yesterday's total and the "Clear today" action at midnight.
        calendarToken = changes.publisher(for: .NSCalendarDayChanged)
            .merge(with: changes.publisher(for: .NSSystemTimeZoneDidChange))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if self.tracking { self.tick() }
                else { self.update() }
            }
        gateToken = (gate ?? MeterPowerGate.shared).$suspended.sink { [weak self] paused in
            self?.suspended = paused
            self?.update()
        }
    }

    func observe(_ id: UUID, visible: Bool) {
        if visible { clients.insert(id) } else { clients.remove(id) }
        update()
    }

    func start() {
        guard !tracking, !suspended, !clients.isEmpty, let tile, !tile.isPreview else { return }
        tile.options.removeValue(forKey: "usageEnabled")
        day = UsageDay(raw: tile.options["usageTimes"], now: now())
        tracking = true
        stopped = false
        update()
    }

    func stop() {
        guard tracking else { return }
        if !suspended { tick() }
        tracking = false
        stopped = true
        tile?.options.removeValue(forKey: "usageEnabled")
        update()
    }

    func clear() {
        day = UsageDay(now: now())
        tile?.options.removeValue(forKey: "usageTimes")
        previous = nil
        foreground = nil
        if tracking, !suspended { tick() }
    }

    private func update() {
        if !tracking && !suspended && !clients.isEmpty && day.date != Calendar.current.startOfDay(for: now()) {
            day = .init(now: now())
            tile?.options.removeValue(forKey: "usageTimes")
        }
        guard tracking, !suspended, !clients.isEmpty, tile != nil else {
            loop?.cancel()
            loop = nil
            activation = nil
            previous = nil
            foreground = nil
            return
        }
        guard loop == nil else { return }
        tick()
        activation = (activations ?? NSWorkspace.shared.notificationCenter)
            .publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.tick() }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { break }
                guard let self, self.tile != nil else { return }
                self.tick()
            }
        }
    }

    private static func foregroundSample() -> (inactive: Bool, name: String?) {
        let inactive = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                            eventType: .init(rawValue: UInt32.max) ?? .keyDown) > 300
        return (inactive, inactive ? nil : NSWorkspace.shared.frontmostApplication?.localizedName)
    }

    private func tick() {
        guard tracking, !suspended, !clients.isEmpty, let tile else { return }
        let now = now()
        let (inactive, name) = sample()
        day.record(name == nil ? nil : foreground, from: previous, to: now)
        previous = now
        foreground = name
        if idle != inactive { idle = inactive }
        if let data = try? JSONEncoder().encode(day), !day.values.isEmpty {
            tile.options["usageTimes"] = String(decoding: data, as: UTF8.self)
        } else if day.values.isEmpty {
            tile.options.removeValue(forKey: "usageTimes")
        }
    }

    deinit { loop?.cancel() }
}

/// How long today, then with what. Stopping and clearing are rare, so they wait in the menu.
/// Starting again is the one thing to do on a card that stands still, so it has a button there.
struct SensorUsageFace: View {
    let day: UsageDay
    var tracking = false
    var idle = false
    var stopped = false
    var start: () -> Void = {}
    var stop: () -> Void = {}
    var clear: () -> Void = {}
    /// Where the arrival of the card stands. The card that hides this face keeps it.
    var run = 1.0
    @Environment(\.colorScheme) private var scheme
    @State private var confirm = false

    /// The word after the number: what it counts, and whether it goes on.
    static func state(tracking: Bool, idle: Bool) -> String {
        guard tracking else { return orbitText("takip kapalı", "tracking off") }
        return idle ? orbitText("bugün, şu an boşta", "today, idle now") : orbitText("bugün", "today")
    }

    var body: some View {
        let p = SystemPalette(scheme)
        let title = orbitText("Uygulama süresi", "App usage")
        let go = orbitText("Takibi başlat", "Start tracking")
        let clearText = orbitText("Bugünü temizle", "Clear today")
        let paused = orbitText("Takip kapalı", "Tracking off")
        Group {
            if !tracking && day.values.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).cardText(.label, p.sub)
                    Text(stopped ? paused : orbitText("Henüz başlamadı", "Not started yet")).cardText(.title, p.text).padding(.top, 6)
                    Text(orbitText("Öndeki uygulamanın adı ve süresi bu Mac’te tutulur", "The active app’s name and time stay on this Mac"))
                        .cardText(.note, p.faint).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    Spacer(minLength: 8)
                    Button(action: start) {
                        Text(go).cardText(.title, p.onMint).frame(maxWidth: .infinity).frame(height: 36)
                            .background(p.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(CardPress()).padding(.bottom, CardLook.inset - WidgetSize.inset)
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(title + " · " + Self.state(tracking: tracking, idle: idle)).cardText(.label, p.sub)
                            UsageTotal(seconds: day.total, run: run, color: tracking && !idle ? p.text : p.sub, quiet: p.sub)
                        }.accessibilityElement(children: .combine)
                        Spacer(minLength: 0)
                        if !tracking {
                            Button(action: start) {
                                Image(systemName: "play.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.onMint)
                                    .frame(width: 28, height: 28).background(p.mint, in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
                            }.buttonStyle(CardPress()).padding(.top, 3).accessibilityLabel(go).help(go)
                        }
                        WorkMenu(orbitText("Seçenekler", "Options"), size: .small, [
                            WorkCommand(tracking ? orbitText("Takibi durdur", "Stop tracking") : go, tracking ? "stop.fill" : "play.fill", action: tracking ? stop : start),
                            WorkCommand(clearText + "…", "trash", destructive: true, enabled: !day.values.isEmpty, separated: true) { confirm = true }
                        ]).padding(.top, 3)
                    }
                    .confirmationDialog(clearText, isPresented: $confirm) {
                        Button(clearText, role: .destructive, action: clear)
                        Button(SystemText.cancel, role: .cancel) {}
                    }
                    Spacer(minLength: 0)
                    let rows = day.top
                    if rows.isEmpty { Text(SystemText.wait).cardText(.note, p.faint) }
                    VStack(spacing: 5) {
                        ForEach(rows.indices, id: \.self) { index in
                            let row = rows[index]
                            HStack(spacing: 8) {
                                SystemProgramIcon(name: row.key, side: 20)
                                Text(row.key).cardText(.label, p.text, minimum: 1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                SystemBar(value: row.value / max(1, rows.first?.value ?? 1), color: p.lilac, height: 6, run: run).frame(width: 64).id(row.key)
                                Text(SystemText.duration(row.value)).cardText(.note, p.sub).frame(width: 64, alignment: .trailing)
                            }.frame(height: 20).help(row.key).accessibilityElement(children: .combine)
                        }
                    }.padding(.bottom, CardLook.inset - WidgetSize.inset)
                }
            }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).foregroundStyle(p.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Hours and minutes of the day. They count up while the card arrives, later only the digits that differ roll on.
private struct UsageTotal: View, Animatable {
    let seconds: Double
    var run: Double
    let color: Color, quiet: Color
    @Environment(\.accessibilityReduceMotion) private var reduced
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    var body: some View {
        let parts = StudyTime.figures(run < 1 ? (seconds * CardArrival.share(run) / 60).rounded(.down) * 60 : seconds)
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            ForEach(parts.indices, id: \.self) { index in
                RollingDigits(text: parts[index].figure, height: 28, down: false, still: reduced || run < 1)
                Text(verbatim: parts[index].unit).font(.system(size: 14, weight: .medium)).tracking(0).foregroundStyle(quiet).padding(.trailing, 5)
            }
        }.font(CardLook.Role.figure.font).tracking(CardLook.Role.figure.tracking).monospacedDigit().lineLimit(1).fixedSize()
            .foregroundStyle(color).frame(height: 28)
    }
}

struct SystemAppTime: View {
    @ObservedObject private var usage: ApplicationUsage
    @ObservedObject private var gate = MeterPowerGate.shared
    @State private var client = UUID()
    @State private var visible = false
    init(tile: Tile) { usage = .session(for: tile) }
    var body: some View {
        let shown = visible && !gate.suspended
        // Outside of the face, which goes away while the card is covered. So it arrives only once.
        Arriving(ready: shown) { run in
            ZStack {
                Color.clear
                if shown {
                    SensorUsageFace(day: usage.day, tracking: usage.tracking, idle: usage.idle, stopped: usage.stopped,
                                    start: usage.start, stop: usage.stop, clear: usage.clear, run: run)
                }
            }
        }.background(MeterVisibility(visible: $visible))
            .onChange(of: visible, initial: true) { _, on in usage.observe(client, visible: on) }
            .onDisappear { usage.observe(client, visible: false) }
    }
}
