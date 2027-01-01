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
                HStack(spacing: 20) {
                    Image(systemName: "clock").font(.system(size: 67, weight: .light)).foregroundStyle(p.lilac)
                        .frame(width: 85, height: 85).background(p.plate, in: Circle())
                    VStack(alignment: .leading, spacing: 9) {
                        Text(stopped ? paused : title).font(.system(size: 18, weight: .bold))
                        Text(orbitText("Öndeki uygulamanın adı ve süresi bu Mac’te tutulur.",
                                       "The active app’s name and time stay on this Mac."))
                            .font(.system(size: 12)).foregroundStyle(p.sub).lineLimit(3)
                        SystemAction(label: go, prominent: true, action: start)
                    }
                }.padding(.horizontal, 5)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            let parts = StudyTime.figures(day.total)
                            ForEach(parts.indices, id: \.self) { index in
                                Text(verbatim: parts[index].figure).font(.system(size: 30, weight: .bold, design: .rounded))
                                Text(verbatim: parts[index].unit).font(.system(size: 17, weight: .semibold, design: .rounded)).opacity(0.75).padding(.trailing, 4)
                            }
                            Text(Self.state(tracking: tracking, idle: idle)).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                        }.foregroundStyle(tracking && !idle ? p.mint : p.sub).monospacedDigit().readingChange(Int(day.total) / 60, numbers: true)
                            .accessibilityElement(children: .combine)
                        Spacer(minLength: 0)
                        if !tracking {
                            Button(action: start) {
                                Image(systemName: "play.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(p.onMint)
                                    .frame(width: 32, height: 32).background(p.mint, in: Circle()).contentShape(Circle())
                            }.buttonStyle(.plain).accessibilityLabel(go).help(go)
                        }
                        WorkMenu(orbitText("Seçenekler", "Options"), [
                            WorkCommand(tracking ? orbitText("Takibi durdur", "Stop tracking") : go, tracking ? "stop.fill" : "play.fill", action: tracking ? stop : start),
                            WorkCommand(clearText + "…", "trash", destructive: true, enabled: !day.values.isEmpty, separated: true) { confirm = true }
                        ])
                    }.frame(height: 36)
                        .confirmationDialog(clearText, isPresented: $confirm) {
                            Button(clearText, role: .destructive, action: clear)
                            Button(SystemText.cancel, role: .cancel) {}
                        }
                    let rows = day.top, colors = [p.aqua, p.lilac, p.warm]
                    if rows.isEmpty { Text(SystemText.wait).font(.system(size: 13)).foregroundStyle(p.sub).padding(.top, 14).lateSign() }
                    ForEach(rows.indices, id: \.self) { index in
                        let row = rows[index]
                        HStack(spacing: 10) {
                            SystemProgramIcon(name: row.key, side: 24)
                            VStack(spacing: 3) {
                                HStack(spacing: 10) {
                                    Text(row.key).font(.system(size: 14, weight: .semibold)).truncationMode(.middle)
                                    Spacer(minLength: 0)
                                    Text(SystemText.duration(row.value)).font(.system(size: 13, weight: .semibold)).monospacedDigit().foregroundStyle(p.sub).layoutPriority(1)
                                }.frame(height: 18)
                                SystemBar(value: row.value / max(1, rows.first?.value ?? 1), color: colors[index], height: 4).id(row.key)
                            }
                        }.frame(height: 26).padding(.top, 7).help(row.key).accessibilityElement(children: .combine)
                    }
                    Spacer(minLength: 0)
                }
            }
        }.lineLimit(1).minimumScaleFactor(0.78).foregroundStyle(p.text)
    }
}

struct SystemAppTime: View {
    @ObservedObject private var usage: ApplicationUsage
    @ObservedObject private var gate = MeterPowerGate.shared
    @State private var client = UUID()
    @State private var visible = false
    init(tile: Tile) { usage = .session(for: tile) }
    var body: some View {
        ZStack {
            Color.clear
            if visible && !gate.suspended {
                SensorUsageFace(day: usage.day, tracking: usage.tracking, idle: usage.idle, stopped: usage.stopped,
                                start: usage.start, stop: usage.stop, clear: usage.clear)
            }
        }.background(MeterVisibility(visible: $visible))
            .onChange(of: visible, initial: true) { _, on in usage.observe(client, visible: on) }
            .onDisappear { usage.observe(client, visible: false) }
    }
}
