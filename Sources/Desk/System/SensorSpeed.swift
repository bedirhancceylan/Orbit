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

/// The round scale of the speed test, from 1 to 1000 Mbps. Every long mark is ten times the one before, so a slow
/// line and a fast one both have room.
enum SpeedScale {
    static let steps = 36, decade = 12
    /// Where a speed stands, from 0 at the first mark to 1 at the last one.
    static func share(_ speed: Double) -> Double { speed.isFinite && speed > 1 ? min(1, log10(speed) / 3) : 0 }
    static func degrees(_ share: Double) -> Double { -135 + 270 * share }
}

/// The marks up to one place of the scale. They light up one after the other and come to the card as a wave.
struct SpeedTicks: Shape {
    var share: Double
    var run = 1.0
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(share, run) }
        set { (share, run) = (newValue.first, newValue.second) }
    }
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = Double(min(rect.width, rect.height)) / 2 - 1, middle = (x: Double(rect.midX), y: Double(rect.midY))
        for index in 0...SpeedScale.steps {
            let reached: Double = share * Double(SpeedScale.steps) - Double(index) + 1
            let lit: Double = min(1, max(0, reached)) * CardArrival.share(run, index, of: SpeedScale.steps + 1)
            guard lit > 0 else { continue }
            let angle: Double = SpeedScale.degrees(Double(index) / Double(SpeedScale.steps)) * Double.pi / 180
            let long: Double = index % SpeedScale.decade == 0 ? 10 : 6
            let inner: Double = radius - long * lit, side = sin(angle), up = cos(angle)
            path.move(to: CGPoint(x: middle.x + side * radius, y: middle.y - up * radius))
            path.addLine(to: CGPoint(x: middle.x + side * inner, y: middle.y - up * inner))
        }
        return path
    }
}

/// The light that runs along the marks while a test measures. macOS tells the speed only at the end, so the needle
/// waits. One layer turns behind the marks, and Core Animation moves it.
struct SpeedSweep: NSViewRepresentable {
    static var round: Double { Cadence.saving ? 3.6 : 1.8 }
    let color: Color
    func makeNSView(context: Context) -> SpeedSweepStage { SpeedSweepStage(frame: .zero) }
    func updateNSView(_ view: SpeedSweepStage, context: Context) { view.show(color.resolve(in: context.environment)) }
}

@MainActor final class SpeedSweepStage: LayerStage {
    private var color: Color.Resolved?, began = 0.0, room = CGSize.zero

    func show(_ next: Color.Resolved) {
        guard next != color else { return }
        if color == nil { began = EndlessMotion.moment.media }
        color = next
        rebuild()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }
    override func compose() {
        guard let stage = layer, let color, bounds.width > 0, bounds.height > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        let marks = CAShapeLayer(), ring = CALayer(), light = CAGradientLayer()
        marks.frame = bounds
        marks.path = SpeedTicks(share: 1).path(in: bounds).cgPath
        marks.fillColor = nil
        marks.strokeColor = CGColor(gray: 1, alpha: 1)
        marks.lineWidth = 2
        marks.lineCap = .round
        ring.frame = bounds
        ring.mask = marks
        light.frame = bounds
        light.type = .conic
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 0.5, y: 0)
        let full = color.cgColor, none = full.copy(alpha: 0) ?? full
        light.colors = [none, none, full, none, none]
        light.locations = [0, 0.34, 0.5, 0.66, 1]
        ring.addSublayer(light)
        stage.addSublayer(ring)
        EndlessMotion.play(light, "transform.rotation.z", every: SpeedSweep.round, began: began, steps: 2) { $0 * 2 * Double.pi }
    }
}

/// The instrument of the speed test. Its needle is the mark of now on a round scale: a thin line with the value as a
/// dot on it. Without a result it rests at the first mark.
struct SpeedDial: View {
    /// The measured download in Mbps.
    let speed: Double?
    var measuring = false
    /// Where the arrival of the card stands.
    var run = 1.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardIsLive) private var live
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    static let size = CGSize(width: 100, height: 107)

    var body: some View {
        let p = SystemPalette(scheme), share = SpeedScale.share(speed ?? 0), known = speed != nil
        let pen = StrokeStyle(lineWidth: 2, lineCap: .round)
        ZStack(alignment: .top) {
            ZStack {
                SpeedTicks(share: 1, run: run).stroke(p.faint.opacity(0.5), style: pen)
                SpeedTicks(share: share, run: run).stroke(p.mint, style: pen).opacity(known ? 1 : 0)
                if measuring, live, !still, !reduced { SpeedSweep(color: p.mint).transition(.opacity) }
                needle(p, known).rotationEffect(.degrees(SpeedScale.degrees(share)))
            }.frame(width: Self.size.width, height: Self.size.width)
            HStack {
                Text(verbatim: "1").frame(width: 30)
                Spacer(minLength: 0)
                Text(verbatim: "1000").frame(width: 30)
            }.cardText(.note, p.faint).frame(height: 16).padding(.top, 91)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        // The next result may come while the needle is still on its way.
        .animation(CardLook.travel(reduced: reduced), value: share).animation(CardLook.motion(.change, reduced: reduced), value: known)
        .accessibilityHidden(true)
    }
    private func needle(_ p: SystemPalette, _ known: Bool) -> some View {
        ZStack {
            Capsule().frame(width: 2, height: 32).offset(y: -16)
            Circle().frame(width: 8, height: 8)
            Circle().fill(p.mint).frame(width: 8, height: 8).offset(y: -32).opacity(known ? 1 : 0)
        }.foregroundStyle(known ? p.text : p.faint)
    }
}

/// A button of this card. Only the next step is lit.
private struct SpeedAction: View {
    let label: String
    var lit = false
    var height: CGFloat = 36
    let action: () -> Void
    @State private var over = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let p = SystemPalette(scheme)
        Button(action: action) {
            Text(label).cardText(.label, lit ? p.onMint : p.text).padding(.horizontal, 10)
                .frame(maxWidth: .infinity).frame(height: height)
                .background(lit ? p.mint.opacity(over ? 0.88 : 1) : over ? p.line : p.plate,
                            in: RoundedRectangle(cornerRadius: height > 30 ? 12 : 9, style: .continuous))
                .contentShape(Rectangle())
        }.buttonStyle(CardPress()).onHover { over = $0 }.animation(CardLook.motion(.press, reduced: reduced), value: over)
    }
}

/// One instrument for every state of the test. It never moves, so its needle can travel from rest to the result.
struct SensorSpeedFace: View {
    enum Phase { case ready, confirming, measuring, stopped, failed, complete }
    let state: MeterSpeedSession.State
    /// Where the arrival of the card stands.
    var run = 1.0
    var ask: () -> Void = {}
    var stop: () -> Void = {}
    var confirm: () -> Void = {}
    /// The numbers count up when a test ends. A result that was on the card before is there at once.
    @State private var count = 1.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    private var title: String { orbitText("Hız testi", "Speed test") }
    private var test: String { orbitText("Ölç", "Test") }

    private var phase: Phase {
        switch state {
        case .ready: .ready
        case .confirming: .confirming
        case .measuring: .measuring
        case .stopped: .stopped
        case .failed: .failed
        case .complete: .complete
        }
    }
    private var result: (speed: SystemReadings.Speed, date: Date)? {
        if case let .complete(speed, date) = state { return (speed, date) }
        return nil
    }

    var body: some View {
        ZStack(alignment: .top) {
            if phase == .confirming { question.transition(.opacity) } else { instrument.transition(.opacity) }
        }
        .animation(CardLook.motion(.change, reduced: reduced), value: phase)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The card already leaves 16 points around its content.
        .padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset - 3).padding(.bottom, CardLook.inset - WidgetSize.inset)
        .foregroundStyle(p.text)
        .onChange(of: phase) { _, now in
            if now == .measuring, !reduced { count = 0 }
            else if now == .complete { withAnimation(reduced ? nil : .linear(duration: CardArrival.length)) { count = 1 } }
            else { count = 1 }
        }
    }

    private var instrument: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(title).cardText(.label, p.sub)
                Spacer(minLength: 0)
                if let result { Text(SystemText.stamp(result.date)).cardText(.note, p.faint).transition(.opacity) }
            }.frame(height: 16)
            HStack(spacing: 20) {
                SpeedDial(speed: result?.speed.down, measuring: phase == .measuring, run: run)
                ZStack(alignment: .leading) {
                    if let result { answer(result.speed).transition(.opacity) } else { offer.transition(.opacity) }
                }.frame(maxWidth: .infinity)
            }.frame(height: SpeedDial.size.height)
        }
    }

    /// Before, during and after a test without a result.
    private var offer: some View {
        let busy = phase == .measuring
        return VStack(alignment: .leading, spacing: 12) {
            Spacer(minLength: 0)
            Text(status).cardText(.title, phase == .failed ? p.critical : p.text)
            SpeedAction(label: busy ? SystemText.stop : phase == .failed ? orbitText("Tekrar dene", "Retry") : test, lit: !busy, action: busy ? stop : ask)
        }
    }
    private var status: String {
        switch phase {
        case .measuring: SystemText.wait
        case .stopped: orbitText("Test durduruldu", "Test stopped")
        case .failed: orbitText("Test yapılamadı", "Test unavailable")
        default: orbitText("Henüz ölçülmedi", "Not measured yet")
        }
    }

    private func answer(_ speed: SystemReadings.Speed) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            rate(speed.down, incoming: true).padding(.top, 2)
            rate(speed.up, incoming: false).padding(.top, 8)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if let latency = speed.latency {
                    Text(orbitText("Gecikme", "Latency") + " " + SystemReadings.Speed.formatted(latency) + " ms").cardText(.note, p.faint)
                }
                Spacer(minLength: 0)
                SpeedAction(label: test, height: 28, action: ask).frame(width: 64)
            }
        }
    }
    private func rate(_ speed: Double, incoming: Bool) -> some View {
        HStack(spacing: 8) {
            // The lit marks of the scale belong to the download.
            Image(systemName: incoming ? "arrow.down" : "arrow.up").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(incoming ? p.mint : p.sub).frame(width: 14)
            CardNumber(run: min(run, count), value: speed, unit: "Mbps", role: .figure, color: p.text, quiet: p.sub) { SystemReadings.Speed.formatted($0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(incoming ? orbitText("İndirme hızı", "Download speed") : orbitText("Yükleme hızı", "Upload speed"))
        .accessibilityValue(SystemReadings.Speed.formatted(speed) + " Mbps")
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).cardText(.label, p.sub).frame(height: 16)
            Spacer(minLength: 0)
            Text(orbitText("Bu test yüzlerce MB veri kullanabilir", "This test may use hundreds of MB of data"))
                .font(CardLook.Role.title.font).foregroundStyle(p.warm).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                SpeedAction(label: SystemText.cancel, action: stop)
                SpeedAction(label: orbitText("Testi başlat", "Start test"), lit: true, action: confirm)
            }
        }
    }
}

struct SystemSpeed: View {
    @ObservedObject private var session = MeterSpeedSession.shared
    @ObservedObject private var gate = MeterPowerGate.shared
    @State private var visible = false
    @State private var client = UUID()
    var body: some View {
        let seen = visible && !gate.suspended
        // Around the face that goes while nobody can see it, so the way back is no second arrival.
        Arriving(ready: seen) { run in
            ZStack {
                Color.clear
                if seen { SensorSpeedFace(state: session.state, run: run, ask: session.ask, stop: session.stop, confirm: session.confirm) }
            }
        }.background(MeterVisibility(visible: $visible))
            .onChange(of: seen, initial: true) { _, active in
                session.observe(client, visible: active)
            }
            .onDisappear { session.observe(client, visible: false) }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in session.stop() }
    }
}
