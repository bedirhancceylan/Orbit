import SwiftUI
import AppKit
import Engine
import UniformTypeIdentifiers

extension ClockTile {
    var run: ClockRun { ClockRun(tile.options) }

    func toggleRun() {
        guard !tile.isPreview else { return }
        run.toggle(Date.now, options: &tile.options)
    }

    func resetRun() {
        lastStep = nil
        reminder = nil
        ClockRun.reset(&tile.options)
    }

    func controls() -> some View {
        HStack(spacing: 9) {
            button(run.running ? "pause.fill" : "play.fill", run.running ? "Duraklat" : "Başlat", toggleRun)
            button("arrow.counterclockwise", "Sıfırla", resetRun)
        }
    }

    private var lapTotals: [TimeInterval] {
        (tile.options["laps"] ?? "").split(separator: ",").compactMap { Double($0) }
    }

    private func exportLaps(_ totals: [TimeInterval], _ splits: [TimeInterval]) {
        guard !tile.isPreview else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Turlar.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var csv = "Tur,Süre (sn),Toplam (sn)\n"
        for i in totals.indices {
            csv += String(format: "%d,%.2f,%.2f\n", i+1, splits[i], totals[i])
        }
        do { try csv.write(to: url, atomically: true, encoding: .utf8) }
        catch { exportError = error.localizedDescription }
    }

    func stopwatch() -> some View {
        let totals = lapTotals
        let splits = totals.indices.map { totals[$0] - ($0 > 0 ? totals[$0-1] : 0) }
        let best = splits.min(), worst = splits.max()
        return VStack(spacing: 10) {
            HStack {
                Label("Kronometre", systemImage: "stopwatch").font(.headline)
                Spacer()
                Button("CSV") { exportLaps(totals, splits) }.disabled(totals.isEmpty).help("Turları kaydet")
            }
            timeline(run.running ? 1/30 : 60) { now in
                Text(ClockMath.stopwatch(run.elapsed(now))).monospacedDigit()
                    .font(.system(size: 52,weight: .medium,design: .rounded)).lineLimit(1).minimumScaleFactor(0.62)
            }
            HStack {
                controls()
                Spacer()
                Button {
                    let total = run.elapsed(.now)
                    tile.options["laps"] = (tile.options["laps"] ?? "") + (totals.isEmpty ? "" : ",") + String(total)
                } label: {
                    Label("Tur", systemImage: "flag.fill").padding(.vertical, 7).padding(.horizontal, 15)
                        .background(tile.tint.opacity(0.23), in: Capsule())
                }.disabled(!run.running)
            }
            Divider()
            HStack {
                Text("TUR")
                Spacer()
                Text("SÜRE")
                Text("TOPLAM").frame(width: 110, alignment: .trailing)
            }.font(.caption.bold()).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(totals.indices.reversed(), id: \.self) { i in
                        HStack {
                            Text(String(format: "%02d", i+1))
                            Spacer()
                            Text(ClockMath.stopwatch(splits[i]))
                            Text(ClockMath.stopwatch(totals[i])).frame(width: 110, alignment: .trailing)
                        }.font(.body.monospacedDigit()).foregroundStyle(splits.count > 1 && splits[i] == best
                                  ? Color.green : (splits.count > 1 && splits[i] == worst ? .red : .primary))
                    }
                }
            }
        }.alert("CSV kaydedilemedi", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("Tamam") { exportError = nil }
        } message: { Text(exportError ?? "") }
    }

    private func cycle(_ date: Date) -> ClockCycle {
        ClockCycle(elapsed: run.elapsed(date), focusSeconds: tile.phaseSeconds("focus", 25),
                   restSeconds: tile.phaseSeconds("rest", 5), longSeconds: tile.phaseSeconds("long", 15))
    }

    func pomodoro(_ now: Date) -> some View {
        let current = cycle(now)
        let accent: Color = current.focus ? tile.tint : .mint
        return HStack(spacing: 18) {
            ZStack {
                Circle().stroke(.primary.opacity(0.12), lineWidth: 5)
                Circle().trim(from: 0, to: current.remaining / current.length)
                    .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(ClockMath.mmss(current.remaining))
                    .font(.system(size: current.length >= 60000 ? 23 : current.length >= 6000 ? 27 : 32, weight: .semibold, design: .rounded))
                    .monospacedDigit().lineLimit(1)
            }.frame(width: 126, height: 126)
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text(current.focus ? "Odak" : (current.round < 3 ? "Mola" : "Uzun mola")).font(.title3.bold())
                    Spacer()
                    button("slider.horizontal.3", "Süreler") { showOptions.toggle() }
                        .popover(isPresented: $showOptions) {
                            TimeSettingsPanel { PhaseEditor(tile:tile) }
                        }
                }
                HStack(spacing: 7) {
                    ForEach(0..<4) { i in
                        Capsule().fill(i <= current.round ? accent : Color.primary.opacity(0.13)).frame(height: 6)
                    }
                }
                HStack {
                    controls()
                    Spacer()
                    button("forward.end.fill", "Sonraki aşama") {
                        let instant = Date.now
                        let next = run.elapsed(instant) + cycle(instant).remaining
                        var options = tile.options
                        options["elapsed"] = String(next)
                        options["anchor"] = run.running ? String(instant.timeIntervalSince1970) : nil
                        lastStep = nil
                        tile.options = options
                    }
                }
            }
        }
    }

    var soundToggle: some View {
        Toggle("Geçiş sesi", isOn: Binding(get: { int("sound", 1) == 1 }, set: { tile.options["sound"] = $0 ? "1" : "0" }))
    }

    func countdown(_ now: Date) -> some View {
        let initial = Calendar.current.dateInterval(of: .year, for: now)?.end ?? now.addingTimeInterval(86400)
        let target = Date(timeIntervalSince1970: ClockMath.timestamp(tile.options["target"]) ?? initial.timeIntervalSince1970)
        let started = Date(timeIntervalSince1970: ClockMath.timestamp(tile.options["since"]) ?? now.timeIntervalSince1970)
        let duration = target.timeIntervalSince(started)
        let diff = max(0, Int(ceil(target.timeIntervalSince(now))))
        let values = [diff/86400, (diff/3600)%24, (diff/60)%60, diff%60]
        return VStack(spacing: 9) {
            HStack {
                Text(tile.options["title"] ?? "Yeni yıl").font(.headline).lineLimit(1)
                Spacer()
                Text(target.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(ClockMath.tr))).font(.caption).foregroundStyle(.secondary)
                button("pencil", "Hedefi düzenle") { showOptions.toggle() }
                    .popover(isPresented: $showOptions) {
                        VStack(spacing: 14) {
                            TextField("Başlık", text: value("title", "Yeni yıl")).textFieldStyle(.roundedBorder)
                            DatePicker("Hedef", selection: Binding(get: { target }, set: { newDate in
                                tile.options["target"] = String(newDate.timeIntervalSince1970)
                                tile.options["since"] = String(Date.now.timeIntervalSince1970)
                            }), displayedComponents: [.date, .hourAndMinute])
                            Button("Tamam") { showOptions = false }.buttonStyle(.borderedProminent)
                        }.padding().frame(width: 300)
                    }
            }
            HStack {
                ForEach(0..<4) { i in
                    VStack(spacing: 2) {
                        Text(String(format: "%02d", values[i])).font(.system(size: 34,weight: .semibold,design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                        Text(["GÜN", "SAAT", "DAKİKA", "SANİYE"][i]).font(.caption2.bold()).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity)
                }
            }
            if diff == 0 {
                Text("Süre doldu").font(.caption.bold()).foregroundStyle(tile.tint)
            } else {
                ProgressView(value: min(1, max(0, now.timeIntervalSince(started) / max(1, duration)))).progressViewStyle(.linear)
            }
        }.onAppear {
            guard tile.options["target"] == nil, !tile.isPreview else { return }
            tile.options["target"] = String(target.timeIntervalSince1970)
            tile.options["since"] = String(now.timeIntervalSince1970)
        }
    }

    func progress(_ now: Date) -> some View {
        let units: [Calendar.Component] = [.year, .month, .weekOfYear, .day]
        return VStack(spacing: 15) {
            ForEach(0..<4) { i in
                let fraction = ClockMath.progress(units[i], now)
                HStack(spacing: 8) {
                    Text(["Yıl", "Ay", "Hafta", "Gün"][i]).fontWeight(.semibold).frame(width: 43, alignment: .leading)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.1))
                            Capsule().fill(tile.tint.gradient).frame(width: geo.size.width * fraction)
                        }
                    }.frame(height: 9)
                    Text(String(format: "%%%.1f", fraction*100)).monospacedDigit().frame(width: 58, alignment: .trailing)
                }
            }
        }
    }

    func day(_ now: Date) -> some View {
        let p = ClockMath.progress(.day, now)
        let remaining = Int(ceil((Calendar.current.dateInterval(of: .day, for: now)?.end.timeIntervalSince(now) ?? 0)/60))
        return VStack(spacing: 8) {
            HStack {
                Text(dateLabel(now)).font(.headline)
                Spacer()
                Text(time(now)).monospacedDigit().foregroundStyle(.secondary)
            }
            ClockArc(fraction: p, solar: false)
            HStack(alignment: .firstTextBaseline) {
                Text(String(format: "%%%.1f", p*100)).font(.system(size: 31,weight: .bold,design: .rounded))
                Spacer()
                Text("\(remaining/60) sa \(remaining%60) dk kaldı").monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

struct ClockArc: View {
    let fraction: Double
    let solar: Bool
    var body: some View {
        GeometryReader { geo in
            let w = max(0, geo.size.width - 32)
            let h = max(0, geo.size.height - 28)
            let day = solar || (0.25...0.75).contains(fraction)
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    func point(_ p: Double) -> CGPoint { CGPoint(x: 16 + w*p, y: 14 + h*(1-sin(p * .pi))) }
                    var path = Path(), done = Path()
                    path.move(to: point(0)); done.move(to: point(0))
                    for i in 1...120 {
                        let p = Double(i)/120
                        path.addLine(to: point(p))
                        if p <= fraction { done.addLine(to: point(p)) }
                    }
                    context.stroke(path, with: .color(.primary.opacity(0.25)), style: StrokeStyle(lineWidth: 2,dash:[3,5]))
                    context.stroke(done, with: .linearGradient(Gradient(colors: [.indigo,.pink,.orange,.yellow]), startPoint: point(0), endPoint: point(1)), lineWidth: 3)
                }
                Image(systemName: day ? "sun.max.fill" : "moon.stars.fill")
                    .font(.system(size: 24)).foregroundStyle(day ? Color.orange : Color.indigo)
                    .shadow(color: (day ? Color.orange : .indigo).opacity(0.6), radius: 8)
                    .position(x: 16 + w*fraction, y: 14 + h*(1-sin(fraction * .pi)))
            }
        }
    }
}
