import SwiftUI

@MainActor final class MeterSpeedSession: ObservableObject {
    enum State { case ready, confirming, measuring, stopped, failed, complete(SystemReadings.Speed, Date) }
    typealias Completion = @MainActor (SystemReadings.Speed?) -> Void
    typealias Launch = (@escaping Completion) -> (() -> Void)?
    static let shared = MeterSpeedSession()
    @Published private(set) var state: State = .ready
    private var beforeConfirmation: State = .ready
    private var request: UUID?
    private var cancelJob: (() -> Void)?
    private let launch: Launch
    private var clients: Set<UUID> = []

    init(launch: Launch? = nil) { self.launch = launch ?? Self.execute }

    func observe(_ id: UUID, visible: Bool) {
        if visible { clients.insert(id) } else { clients.remove(id) }
        if clients.isEmpty { stop() }
    }

    func ask() {
        if case .confirming = state { return }
        guard request == nil, !clients.isEmpty else { return }
        beforeConfirmation = state
        state = .confirming
    }

    func confirm() {
        guard case .confirming = state, request == nil, !clients.isEmpty else { return }
        let token = UUID()
        request = token
        state = .measuring
        beforeConfirmation = .ready
        let job = launch { [weak self] result in
            guard let self, self.request == token else { return }
            self.request = nil
            self.cancelJob = nil
            if let result { self.state = .complete(result, .now) }
            else { self.state = .failed }
        }
        guard request == token else { return }
        if let job { cancelJob = job }
        else { request = nil; state = .failed }
    }

    func stop() {
        if case .confirming = state { state = beforeConfirmation; return }
        guard request != nil else { return }
        request = nil
        state = .stopped
        cancelJob?()
        cancelJob = nil
    }

    private static func execute(_ completion: @escaping Completion) -> (() -> Void)? {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        task.arguments = ["-c"]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let deadline = Task {
            do { try await Task.sleep(for: .seconds(120)) } catch { return }
            if task.isRunning { task.terminate() }
        }
        Task {
            let result = await Task.detached(priority: .utility) {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                guard task.terminationStatus == 0 else { return SystemReadings.Speed?.none }
                return SystemReadings.Speed.parse(String(decoding: data, as: UTF8.self))
            }.value
            deadline.cancel()
            completion(result)
        }
        return {
            deadline.cancel()
            if task.isRunning { task.terminate() }
        }
    }
}

extension SystemReadings.Speed {
    static func formatted(_ value: Double) -> String {
        guard value.isFinite, value >= 0 else { return "—" }
        return value > 0 && value < 0.1 ? "<" + SystemText.one(0.1) : SystemText.one(value)
    }
}

struct SensorSpeedFace: View {
    let state: MeterSpeedSession.State
    var ask: () -> Void = {}
    var stop: () -> Void = {}
    var confirm: () -> Void = {}
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }
    private var title: String { orbitText("Hız testi", "Speed test") }
    private var test: String { orbitText("Ölç", "Test") }

    var body: some View {
        Group {
            switch state {
            case .confirming:
                VStack(alignment: .leading, spacing: 10) {
                    Text(title).font(.system(size: 16, weight: .bold))
                    Spacer(minLength: 0)
                    Text(orbitText("Bu test yüzlerce MB veri kullanabilir.", "This test may use hundreds of MB of data."))
                        .font(.system(size: 16, weight: .semibold)).foregroundStyle(p.warm)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    HStack(spacing: 9) {
                        SystemAction(label: SystemText.cancel, action: stop).frame(width: 116)
                        SystemAction(label: orbitText("Testi başlat", "Start test"), prominent: true, action: confirm)
                    }
                }
            case let .complete(result, measuredAt):
                VStack(spacing: 9) {
                    HStack {
                        Text(title).font(.system(size: 16, weight: .bold))
                        Spacer()
                        Text(SystemText.stamp(measuredAt)).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                    }
                    HStack(spacing: 14) {
                        metric(result.down, incoming: true)
                        metric(result.up, incoming: false)
                    }
                    Spacer(minLength: 0)
                    HStack {
                        if let latency = result.latency {
                            Text(orbitText("Gecikme", "Latency") + " " + SystemReadings.Speed.formatted(latency) + " ms")
                                .font(.system(size: 14, weight: .medium))
                        }
                        Spacer(minLength: 5)
                        SystemAction(label: test, action: ask).frame(width: 118)
                    }
                }
            case .ready: start(title, test)
            case .stopped: start(orbitText("Test durduruldu", "Test stopped"), test)
            case .failed: start(orbitText("Test yapılamadı", "Test unavailable"), orbitText("Tekrar dene", "Retry"))
            case .measuring: start(SystemText.wait, SystemText.stop, active: true)
            }
        }.padding(3).lineLimit(1).minimumScaleFactor(0.74).foregroundStyle(p.text)
    }

    private func start(_ status: String, _ action: String, active: Bool = false) -> some View {
        HStack(spacing: 24) {
            ZStack {
                Circle().trim(from: 0.125, to: 0.875)
                    .stroke(LinearGradient(colors: [p.aqua, p.lilac], startPoint: .bottom, endPoint: .top),
                            style: .init(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(90))
                ForEach(0..<41, id: \.self) { index in
                    Capsule().fill(p.sub).frame(width: index % 5 == 0 ? 2.6 : 1.3, height: index % 5 == 0 ? 10 : 5)
                        .offset(y: -38).rotationEffect(.degrees(-135 + 6.75 * Double(index)))
                }
                Circle().fill(p.aqua.opacity(active ? 0.18 : 0)).frame(width: 48, height: 48)
                    .overlay(Circle().strokeBorder(p.aqua, lineWidth: active ? 1.5 : 0))
                    .readingChange(active)
                Image(systemName: active ? "ellipsis" : "arrow.up.arrow.down")
                    .font(.system(size: 21, weight: .bold)).foregroundStyle(p.aqua)
                Capsule().fill(p.line).frame(width: 40, height: 4).offset(y: 30)
            }.frame(width: 105, height: 105).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                if status != title { Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(p.sub) }
                Text(status).font(.system(size: 19, weight: .bold))
                SystemAction(label: action, prominent: !active, action: active ? stop : ask).frame(width: 138)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 6)
    }

    private func metric(_ speed: Double, incoming: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: incoming ? "arrow.down" : "arrow.up")
                .font(.system(size: 21, weight: .bold)).foregroundStyle(incoming ? p.aqua : p.lilac)
            VStack(alignment: .leading, spacing: 1) {
                Text(SystemReadings.Speed.formatted(speed)).font(.system(size: 28, weight: .bold)).monospacedDigit()
                Text("Mbps").font(.system(size: 12, weight: .semibold)).foregroundStyle(p.sub)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

struct SystemSpeed: View {
    @ObservedObject private var session = MeterSpeedSession.shared
    @ObservedObject private var gate = MeterPowerGate.shared
    @State private var visible = false
    @State private var client = UUID()
    var body: some View {
        ZStack {
            Color.clear
            if visible && !gate.suspended {
                SensorSpeedFace(state: session.state, ask: session.ask, stop: session.stop, confirm: session.confirm)
            }
        }.background(MeterVisibility(visible: $visible))
            .onChange(of: visible && !gate.suspended, initial: true) { _, active in
                session.observe(client, visible: active)
            }
            .onDisappear { session.observe(client, visible: false) }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in session.stop() }
    }
}
