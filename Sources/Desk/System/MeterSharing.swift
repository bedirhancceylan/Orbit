import SwiftUI
import Combine

/// A card can have multiple hosts. Demand belongs to a mounted view, but
/// measuring, retaining the history and publishing results belong to its Tile.
@MainActor final class MeterSession: ObservableObject {
    @Published private(set) var snapshot: MeterReadings?
    private var clients = Set<UUID>()
    private var worker: Task<Void,Never>?
    private var channel: PanelID?
    private var networkPower = Set<AnyCancellable>()
    private var retainedTraffic: NetworkTrafficFrame?
    private var suspensions: Set<String> = []
    private var lastRefresh: ContinuousClock.Instant?
    var stamp: String {
        snapshot?.measuredAt?.formatted(date: .omitted, time: .standard) ?? ""
    }
    var running: Bool { worker != nil }
    typealias Sample = @Sendable (inout MeterSource,PanelID) -> MeterReadings
    private let sample: Sample
    init(sample: @escaping Sample = { $0.poll($1) }) { self.sample = sample }

    func request(_ client: UUID, kind: PanelID, enabled: Bool, preview: Bool) {
        guard enabled, !preview, kind != .caffeine else {
            clients.remove(client)
            if clients.isEmpty {
                worker?.cancel()
                worker = nil
                if let frame = snapshot?.traffic { retainedTraffic = frame }
                channel = nil
                lastRefresh = nil
                if snapshot != nil { snapshot = nil }
            }
            return
        }
        clients.insert(client)
        guard worker == nil else { return }
        if kind == .network, networkPower.isEmpty {
            let center = NSWorkspace.shared.notificationCenter
            let distributed = DistributedNotificationCenter.default()
            for (name, pause, resume, source) in [
                ("sleep", NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, center),
                ("display", NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, center),
                ("session", NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, center),
                ("lock", .init("com.apple.screenIsLocked"), .init("com.apple.screenIsUnlocked"), distributed as NotificationCenter)
            ] {
                for event in [pause, resume] {
                    source.publisher(for: event)
                        .receive(on: RunLoop.main)
                        .sink { [weak self] _ in self?.networkSleep(event == pause, reason: name) }
                        .store(in: &networkPower)
                }
            }
        }
        if kind == .network, !suspensions.isEmpty {
            channel = kind
            return
        }
        start(kind)
    }

    /// Sleep, display suspension, user switching and locking can overlap.
    /// Wake needs two fresh counters, even if the card stayed mounted.
    func networkSleep(_ paused: Bool, reason: String = "sleep") {
        if paused {
            guard suspensions.insert(reason).inserted else { return }
        } else {
            guard suspensions.remove(reason) != nil, suspensions.isEmpty else { return }
        }
        guard channel == .network, !clients.isEmpty else { return }
        worker?.cancel()
        worker = nil
        if let frame = snapshot?.traffic { retainedTraffic = frame }
        snapshot = nil
        if !paused { start(.network) }
    }

    /// A manual scan belongs to all views of this same placed card. Throttle
    /// repeated clicks and never wake a hidden session or a preview.
    func refreshDevices() {
        guard channel == .devices, !clients.isEmpty, snapshot != nil else { return }
        let now = ContinuousClock.now
        if let lastRefresh, lastRefresh.duration(to: now) < .milliseconds(800) { return }
        lastRefresh = now
        worker?.cancel()
        start(.devices)
    }

    private func start(_ kind: PanelID) {
        channel = kind
        let previous = kind == .network ? retainedTraffic : nil
        worker = Task.detached(priority: .utility) { [weak self, sample] in
            var source = MeterSource()
            if let previous { source.resumeTraffic(previous) }
            // Deltas need a second reading. Avoid a three-second blank first
            // paint when the card becomes visible after occlusion.
            var warmup = [PanelID.cpu, .system, .activity, .network].contains(kind)
            while !Task.isCancelled {
                var value = sample(&source,kind)
                guard !Task.isCancelled else { break }
                value.measuredAt = Date()
                await self?.accept(value)
                let delay: Duration = warmup ? .milliseconds(450) : .seconds(MeterSource.interval(for: kind))
                warmup = false
                do { try await Task.sleep(for: delay, tolerance: .milliseconds(50)) }
                catch { break }
            }
        }
    }

    private func accept(_ value: MeterReadings) {
        if !Task.isCancelled && !clients.isEmpty {
            snapshot = value
            if channel == .network { retainedTraffic = nil }
        }
    }
    deinit { worker?.cancel() }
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
