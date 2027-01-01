import SwiftUI

/// The black card of the processor: the load, every core at this moment, and the memory as one line.
/// A click on the load holds the measurement. Nothing changes its place for that.
struct ProcessorCard: View {
    let data: MeterReadings
    @State var held: MeterReadings?
    @State private var processes = false
    private enum Control: Hashable { case resume, load }
    @FocusState private var focused: Control?

    private func toggle() { held = held == nil ? data : nil }
    /// A held measurement is never shown or spoken without its time.
    private var stamp: String { held?.measuredAt.map { " · " + OrbitFormat.current.time($0) } ?? "" }

    var body: some View {
        let value = held ?? data
        Arriving(ready: data.cpu != nil) { run in
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    load(value, run)
                    Spacer(minLength: 0)
                    if value.cpu != nil, !value.cores.isEmpty { cores(value.cores, run).frame(width: 148, height: 63).padding(.top, 3) }
                }
                Spacer(minLength: 0)
                MemoryLine(data: value, run: run)
            }.cardInset()
        }.buttonStyle(CardPress())
            // The word that goes on with the reading goes away. The load holds the next one.
            .keyboardPass($focused, when: held == nil) { $0 == .resume && held == nil ? .load : nil }
            .frame(width: WidgetSize.width, height: WidgetSize.wide.height).background(InkColor.hex(CardLook.ground))
    }

    private func load(_ value: MeterReadings, _ run: Double) -> some View {
        let missing = value.unavailable ? SystemText.unavailable : SystemText.wait
        return Button(action: toggle) {
            VStack(alignment: .leading, spacing: 6) {
                Text(orbitText("İşlemci", "CPU") + stamp).cardText(.label)
                if let cpu = value.cpu { ProcessorLoad(load: cpu, run: run) }
                else { Text(missing).cardText(.title).frame(height: 44) }
            }.contentShape(Rectangle())
        }.disabled(value.cpu == nil).focused($focused, equals: .load)
            .accessibilityLabel(orbitText("İşlemci yükü", "CPU load") + stamp).accessibilityValue(value.cpu == nil ? missing : SystemText.percent(value.cpu))
            .accessibilityHint(held == nil ? orbitText("Ölçümü incele", "Inspect sample") : SystemText.resume)
    }
    @ViewBuilder private func cores(_ cores: [Double], _ run: Double) -> some View {
        if held == nil {
            Button { processes = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    SensorCores(cores: cores, run: run)
                    Text(CoreWords.caption(held: false)).cardText(.note)
                }.contentShape(Rectangle())
            }.accessibilityLabel(CoreWords.cores).accessibilityHint(SystemText.processes)
                .popover(isPresented: $processes) { SensorProcesses() }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                SensorCores(cores: cores)
                HStack(spacing: 8) {
                    Text(CoreWords.caption(held: true)).cardText(.note)
                    Spacer(minLength: 0)
                    Button(action: toggle) {
                        Text(SystemText.resume).cardText(.note, InkColor.hex(CardLook.accent)).frame(height: 28).contentShape(Rectangle())
                    }.focused($focused, equals: .resume)
                }.frame(height: 15)
            }
        }
    }
}

/// The load of the whole Mac, on the black card and on the square one.
struct ProcessorLoad: View {
    let load: Double
    var run = 1.0
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = SystemPalette(scheme)
        CardNumber(run: run, value: load * 100, unit: "%", unitFirst: !OrbitFormat.current.english, color: p.text, quiet: p.sub) { OrbitFormat.current.number($0) }
            .accessibilityElement(children: .ignore).accessibilityLabel(SystemText.percent(load))
    }
}

/// How much memory is used, in words and as one bar on a neutral track.
struct MemoryLine: View {
    let data: MeterReadings
    var run = 1.0
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = SystemPalette(scheme)
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(SystemText.memory).cardText(.label, p.sub)
                Spacer(minLength: 8)
                if let (used, total) = SystemText.memoryParts(data) {
                    Text(used).cardText(.label, p.text)
                    Text(orbitText(" / \(total) GiB", " of \(total) GiB")).cardText(.label, p.sub)
                } else { Text("—").cardText(.label, p.sub) }
            }.accessibilityElement(children: .ignore).accessibilityLabel(SystemText.memory + ", " + SystemText.memory(data))
            SystemBar(value: data.system.first { $0.name == "RAM" }?.number, color: p.lilac, height: 8, run: run)
        }
    }
}
