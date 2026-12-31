import SwiftUI
import Combine

enum MeterQuery: Hashable {
    enum Channel { case machine, power, network, storage, privacy, backup, audio }
    case cpu, system, activity, batteries, power, heat, network, address, storage, devices, ports, privacy, backup, audio

    var channel: Channel {
        switch self {
        case .cpu, .system, .activity: return .machine
        case .batteries, .power, .heat: return .power
        case .network, .address: return .network
        case .storage, .devices, .ports: return .storage
        case .privacy: return .privacy
        case .audio: return .audio
        case .backup: return .backup
        }
    }

    init?(panel: PanelID) {
        switch panel {
        case .cpu: self = .cpu
        case .system: self = .system
        case .activity: self = .activity
        case .batteries: self = .batteries
        case .network: self = .network
        case .storage: self = .storage
        case .devices: self = .devices
        default: return nil
        }
    }

    var panel: PanelID {
        switch self {
        case .cpu: return .cpu
        case .activity: return .activity
        case .system: return .system
        case .batteries, .power, .heat: return .batteries
        case .network, .address: return .network
        case .storage: return .storage
        default: return .devices
        }
    }
}

@MainActor final class MeterPowerGate: ObservableObject {
    static let shared = MeterPowerGate()
    @Published private(set) var suspended = false
    private var reasons: Set<String> = []
    private var tokens: Set<AnyCancellable> = []

    init(observe: Bool = true) {
        guard observe else { return }
        let center = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        for (name, pause, resume, source) in [
            ("sleep", NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, center),
            ("display", NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, center),
            ("session", NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, center),
            ("lock", .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"), distributed as NotificationCenter)
        ] {
            for event in [pause, resume] {
                source.publisher(for: event).receive(on: RunLoop.main)
                    .sink { [weak self] _ in self?.suspend(event == pause, reason: name) }
                    .store(in: &tokens)
            }
        }
    }

    func suspend(_ paused: Bool, reason: String) {
        if paused { reasons.insert(reason) } else { reasons.remove(reason) }
        if suspended != !reasons.isEmpty { suspended = !reasons.isEmpty }
    }
}

/// A sensor group has exactly one off-main sampler and one set of baselines.
/// Only anonymous, time-limited chart points survive suspension.
private actor MeterWorker {
    private var source = MeterSource()
    private let sample: MeterSession.Sample?

    init(previous: MeterHistory, sample: MeterSession.Sample?) {
        source.restore(previous)
        self.sample = sample
    }

    func read(_ queries: Set<MeterQuery>) -> MeterReadings {
        var value: MeterReadings
        if let sample, let panel = queries.first?.panel { value = sample(&source, panel) }
        else { value = source.poll(queries) }
        value.measuredAt = .now
        return value
    }
}

/// Subscribers may freeze or disappear independently. More sensitive fields
/// are sampled only on demand and delivered only to clients requesting them.
@MainActor final class MeterHub {
    private static var hubs: [MeterQuery.Channel: MeterHub] = [:]
    static func shared(_ channel: MeterQuery.Channel) -> MeterHub {
        if let active = hubs[channel] { return active }
        let hub = MeterHub(gate: .shared)
        hubs[channel] = hub
        return hub
    }

    private struct Listener {
        let query: MeterQuery
        let publish: (MeterReadings?) -> Void
    }
    private var clients: [UUID: Listener] = [:]
    private var stream: Task<Void,Never>?
    private var sampler: MeterWorker?
    private var gateObserver: AnyCancellable?
    private var retained = MeterHistory()
    private var latest: MeterReadings?
    private var latestQueries: Set<MeterQuery> = []
    private var lastRefresh: ContinuousClock.Instant?
    private let sample: MeterSession.Sample?
    let gate: MeterPowerGate
    var running: Bool { stream != nil }
    var clientCount: Int { clients.count }
    private var queries: Set<MeterQuery> { Set(clients.values.map(\.query)) }

    init(gate: MeterPowerGate, sample: MeterSession.Sample? = nil) {
        self.sample = sample
        self.gate = gate
        gateObserver = gate.$suspended.removeDuplicates().sink { [weak self] blocked in
            guard let self else { return }
            if blocked { self.stop() } else { self.start() }
        }
    }

    func listen(_ id: UUID, query: MeterQuery, publish: @escaping (MeterReadings?) -> Void) {
        let previous = queries
        clients[id] = Listener(query: query, publish: publish)
        guard !gate.suspended else { publish(nil); return }
        if let latest, latestQueries.contains(query) { publish(latest.filtered(for: query)) }
        if stream == nil { start() }
        else if !previous.contains(query), query.channel != .network { refresh() }
    }

    func remove(_ id: UUID) {
        clients[id] = nil
        if clients.isEmpty { stop() }
        else {
            latestQueries.formIntersection(queries)
            if !queries.contains(.address) { latest?.localAddress = nil; latest?.addressMedium = nil }
            if !queries.contains(.activity) { latest?.top = []; latest?.topMemory = [] }
            if !queries.contains(.batteries) { latest?.peripherals = []; latest?.power = [] }
            if !queries.contains(.storage) { latest?.disks = [] }
            if !queries.contains(.devices) { latest?.devices = [] }
            if !queries.contains(.ports) { latest?.connections = [] }
        }
    }

    private func stop() {
        stream?.cancel()
        stream = nil
        sampler = nil
        if let latest { retained = latest.history }
        latest = nil
        latestQueries = []
        lastRefresh = nil
        for listener in clients.values { listener.publish(nil) }
    }

    func refreshDevices() {
        guard clients.values.contains(where: { $0.query == .devices || $0.query == .ports || $0.query == .audio || $0.query == .power || $0.query == .heat }),
              latest != nil else { return }
        let now = ContinuousClock.now
        if let lastRefresh, lastRefresh.duration(to: now) < .milliseconds(800) { return }
        lastRefresh = now
        refresh()
    }

    private func refresh() {
        stream?.cancel()
        stream = nil
        if !gate.suspended { start() }
    }

    private func start() {
        guard stream == nil, !clients.isEmpty else { return }
        let worker = sampler ?? MeterWorker(previous: retained, sample: sample)
        sampler = worker
        retained = MeterHistory()
        stream = Task(priority: .utility) { [weak self] in
            while !Task.isCancelled {
                guard let demand = self?.queries, let channel = demand.first?.channel else { break }
                let result = await worker.read(demand)
                guard !Task.isCancelled, let self, !self.clients.isEmpty, !self.gate.suspended else { break }
                var value = result
                if !self.queries.contains(.activity) { value.top = []; value.topMemory = [] }
                if !self.queries.contains(.address) { value.localAddress = nil; value.addressMedium = nil }
                let initial = self.latest == nil
                self.latest = value
                self.latestQueries = self.queries.intersection(demand)
                for listener in self.clients.values { listener.publish(value.filtered(for: listener.query)) }
                let delay: Duration
                switch channel {
                case .machine, .network: delay = initial ? .milliseconds(450) : .seconds(1)
                case .privacy: delay = .seconds(1)
                case .audio: delay = .seconds(2)
                case .power: delay = .seconds(demand.contains(.power) || demand.contains(.heat) ? 5 : 15)
                case .storage: delay = .seconds(10)
                case .backup: delay = .seconds(60)
                }
                do { try await Task.sleep(for: delay, tolerance: .milliseconds(50)) }
                catch { break }
            }
        }
    }
    deinit { stream?.cancel() }
}

/// The subscription belongs to the Tile. Duplicating a tile or showing
/// it in a second host does not duplicate the underlying hardware poll.
@MainActor final class MeterSession: ObservableObject {
    typealias Sample = @Sendable (inout MeterSource,PanelID) -> MeterReadings
    @Published private(set) var snapshot: MeterReadings?
    private let token = UUID()
    private var clients = Set<UUID>()
    private var active: MeterHub?
    private var query: MeterQuery?
    private let custom: MeterHub?
    var running: Bool { active?.running == true }
    var stamp: String {
        snapshot?.measuredAt.map { OrbitFormat.current.time($0, seconds: true) } ?? ""
    }

    init(sample: Sample? = nil) {
        custom = sample.map { MeterHub(gate: MeterPowerGate(observe: false), sample: $0) }
    }

    init(hub: MeterHub) { custom = hub }

    func request(_ client: UUID, kind: PanelID, enabled: Bool, preview: Bool) {
        observe(client, query: MeterQuery(panel: kind), enabled: enabled && !preview)
    }

    func observe(_ client: UUID, query desired: MeterQuery?, enabled: Bool) {
        guard enabled, let desired else {
            clients.remove(client)
            if clients.isEmpty {
                active?.remove(token)
                active = nil
                query = nil
                if snapshot != nil { snapshot = nil }
            }
            return
        }
        clients.insert(client)
        guard query != desired else { return }
        active?.remove(token)
        query = desired
        let hub = custom ?? MeterHub.shared(desired.channel)
        active = hub
        snapshot = nil
        hub.listen(token, query: desired) { [weak self] value in self?.snapshot = value }
    }

    func refreshDevices() { active?.refreshDevices() }

    func networkSleep(_ paused: Bool, reason: String = "sleep") {
        guard query?.channel == .network else { return }
        custom?.gate.suspend(paused, reason: reason)
    }

    deinit {
        if let active {
            let token = token
            Task { @MainActor in active.remove(token) }
        }
    }
}
/// SwiftUI's onDisappear handles unmounting. Occlusion also matters when the
/// desktop card stays mounted behind a fullscreen window or on another Space.
struct MeterVisibility: NSViewRepresentable {
    @Binding var visible: Bool
    final class Probe: NSView {
        var report: ((Bool)->Void)?
        private var queued=false
        override func viewDidMoveToSuperview() {super.viewDidMoveToSuperview();observe()}
        override func setFrameSize(_ newSize:NSSize){super.setFrameSize(newSize);refresh()}
        override func setFrameOrigin(_ newOrigin:NSPoint){super.setFrameOrigin(newOrigin);refresh()}
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observe()
        }
        func observe() {
            let center = NotificationCenter.default
            center.removeObserver(self,name:NSView.boundsDidChangeNotification,object:nil)
            if let clip=enclosingScrollView?.contentView {
                clip.postsBoundsChangedNotifications=true
                center.addObserver(self,selector:#selector(refresh),name:NSView.boundsDidChangeNotification,object:clip)
            }
            center.removeObserver(self,name:NSWindow.didChangeOcclusionStateNotification,object:nil)
            if let window {
                center.addObserver(self,selector:#selector(refresh),name:NSWindow.didChangeOcclusionStateNotification,object:window)
            }
            refresh()
        }
        override func viewDidHide() { super.viewDidHide(); refresh() }
        override func viewDidUnhide() { super.viewDidUnhide(); refresh() }
        override func hitTest(_ point:NSPoint) -> NSView? { nil }
        @objc func refresh() {
            guard !queued else{return}
            queued=true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.queued=false
                let clipped=self.enclosingScrollView != nil && self.visibleRect.isEmpty
                self.report?(self.window?.occlusionState.contains(.visible) == true && !clipped && !self.isHiddenOrHasHiddenAncestor)
            }
        }
    }
    func makeNSView(context:Context) -> Probe {
        let probe = Probe()
        probe.report = { if visible != $0 { visible = $0 } }
        return probe
    }
    func updateNSView(_ view:Probe,context:Context) {}
    static func dismantleNSView(_ view:Probe,coordinator:()) { view.report = nil }
}
