import SwiftUI
import AppKit

extension ClockTile {
    func breaks(_ now: Date) -> some View {
        let elapsed = Int(run.elapsed(now))
        let eyes = max(60, int("eyes", 20) * 60)
        let stand = max(60, int("stand", 50) * 60)
        let step = elapsed / eyes + elapsed / stand
        return VStack(spacing: 11) {
            HStack {
                Label(ClockMath.mmss(Double(elapsed)), systemImage: "chair").monospacedDigit().font(.title2.bold())
                Spacer()
                controls()
                button("slider.horizontal.3", "Mola aralıkları") { showOptions.toggle() }
                    .popover(isPresented: $showOptions) {
                        VStack(alignment: .leading, spacing: 10) {
                            stepper("eyes", "Göz molası (dk)", 20, 1...120)
                            stepper("stand", "Ayağa kalk (dk)", 50, 1...120)
                            soundToggle
                        }.padding().frame(width: 240)
                    }
            }
            if let reminder {
                Button { self.reminder = nil } label: {
                    HStack {
                        Text(reminder).font(.headline)
                        Spacer()
                        Label("Tamam", systemImage: "checkmark.circle.fill")
                    }.padding().background(tile.tint.opacity(0.2), in: RoundedRectangle(cornerRadius: 15))
                }
            } else {
                breakRow("eye", "Göz molası", elapsed, eyes)
                breakRow("figure.stand", "Ayağa kalk", elapsed, stand)
            }
        }
        .onChange(of: step, initial: true) { _, current in
            if !tile.isPreview, run.running, let previous = lastStep, current > previous,
               current <= previous+2, !showOptions {
                let eyeDue = elapsed % eyes < 5, standDue = elapsed % stand < 5
                if standDue || eyeDue {
                    reminder = standDue && eyeDue ? "İki mola da geldi" : (standDue ? "Ayağa kalkma vakti" : "Göz molası")
                    if int("sound", 1) == 1 { NSSound(named: "Tink")?.play() }
                }
            }
            lastStep = current
        }
    }

    private func breakRow(_ symbol: String, _ label: String, _ elapsed: Int, _ period: Int) -> some View {
        HStack {
            Image(systemName: symbol).frame(width: 24)
            Text(label).frame(width: 78, alignment: .leading)
            ProgressView(value: Double(elapsed % period) / Double(period)).progressViewStyle(.linear)
            Text(ClockMath.mmss(Double(period - elapsed % period))).monospacedDigit().frame(width: 58, alignment: .trailing)
        }
    }

    func breathe(_ now: Date) -> some View {
        let running = breathStart != nil
        let passed = max(0, now.timeIntervalSince(breathStart ?? now))
        let rhythm = ClockBreath.Rhythm(rawValue: tile.options["rhythm"] ?? "") ?? .box
        let state = ClockBreath(elapsed: passed, rhythm: rhythm)
        let duration = max(60, int("minutes", 2)*60)
        let completed = passed >= Double(duration)
        let phase = ["Nefes al", "Tut", "Nefes ver", "Bekle"][state.phase]
        return HStack(spacing: 18) {
            ZStack {
                Circle().stroke(.primary.opacity(0.12), lineWidth: 2)
                Circle().fill(tile.tint.gradient.opacity(0.56)).scaleEffect(reduceMotion || !running ? 0.88 : 0.54 + 0.46 * state.volume)
                if running {
                    Text("\(state.remaining)").font(.title.bold()).monospacedDigit()
                } else {
                    Image(systemName: "wind").font(.largeTitle)
                }
            }.frame(width: 110,height: 110)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(running ? phase : rhythm.rawValue).font(.title3.bold())
                    Spacer()
                    button(running ? "stop.fill" : "play.fill", running ? "Bitir" : "Başlat") {
                        guard !tile.isPreview else { return }
                        if let breathStart {
                            recordBreathing(breathStart, seconds: min(duration, Int(Date.now.timeIntervalSince(breathStart))))
                        } else { self.breathStart = .now }
                    }
                    if !running {
                        button("slider.horizontal.3", "Ritim seç") { showOptions.toggle() }
                            .popover(isPresented: $showOptions) {
                                VStack {
                                    Picker("Ritim", selection: value("rhythm", rhythm.rawValue)) {
                                        ForEach(ClockBreath.Rhythm.allCases, id: \.rawValue) { type in
                                            Text(type.rawValue).tag(type.rawValue)
                                        }
                                    }
                                    stepper("minutes", "Süre (dk)", 2, 1...15)
                                    soundToggle
                                }.padding().frame(width: 234)
                            }
                    }
                }
                if running {
                    Text(ClockMath.mmss(Double(duration) - passed)).font(.headline).monospacedDigit()
                    ProgressView(value: min(1, passed / Double(duration))).progressViewStyle(.linear)
                } else {
                    let total = ClockMath.week(now).reduce(0) { $0 + int(ClockMath.dayKey($1), 0) }
                    Text("Son 7 gün · \(total/60) dk \(total%60) sn").font(.caption).foregroundStyle(.secondary)
                    weekBars(now, minimum: 60)
                }
            }
        }
        .onChange(of: completed) { _, finished in
            guard finished, let breathStart else { return }
            recordBreathing(breathStart, seconds: duration)
            if int("sound", 1) == 1 { NSSound(named: "Glass")?.play() }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in
            if let breathStart {
                recordBreathing(breathStart, seconds: min(duration, Int(Date.now.timeIntervalSince(breathStart))))
            }
        }
    }

    private func recordBreathing(_ start: Date, seconds: Int) {
        breathStart = nil
        guard seconds > 0, !tile.isPreview else { return }
        let key = ClockMath.dayKey(start)
        tile.options[key] = String(int(key, 0) + seconds)
    }

    func water(_ now: Date) -> some View {
        let goal = max(1, int("goal", 8)), key = ClockMath.dayKey(now)
        let count = int(key, 0)
        let p = min(1, Double(count)/Double(goal))
        return HStack(spacing: 20) {
            Button {
                tile.options[key] = String(count+1)
            } label: {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 18).fill(.primary.opacity(0.07))
                    Rectangle().fill(.linearGradient(colors: [.cyan.opacity(0.65), tile.tint.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 117*p).animation(reduceMotion ? nil : .easeInOut, value: p)
                    Image(systemName: count >= goal ? "checkmark.circle.fill" : "plus")
                        .font(.title.bold()).frame(width: 84,height: 117)
                }.frame(width: 84,height: 117).clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.23), lineWidth: 2))
            }.help("Bir bardak ekle")
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("\(count) / \(goal)").font(.title.bold()).monospacedDigit().lineLimit(1)
                    Spacer()
                    button("minus", "Bir bardak çıkar") { tile.options[key] = String(max(0, count-1)) }.disabled(count == 0)
                    button("slider.horizontal.3", "Hedef belirle") { showOptions.toggle() }
                        .popover(isPresented: $showOptions) {
                            stepper("goal", "Bardak hedefi", 8, 1...50).padding().frame(width: 235)
                        }
                }
                Text("Bardak · Son 7 gün").font(.caption).foregroundStyle(.secondary)
                weekBars(now, minimum: goal)
            }
        }
    }

    private func weekBars(_ now: Date, minimum: Int) -> some View {
        let days = ClockMath.week(now)
        let values = days.map { int(ClockMath.dayKey($0), 0) }
        let limit = max(minimum, values.max() ?? 0)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(days.indices, id: \.self) { index in
                let date = days[index]
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4).fill(values[index] == 0 ? Color.primary.opacity(0.15) : tile.tint.opacity(0.84))
                        .frame(height: max(3, 31 * CGFloat(values[index]) / CGFloat(limit)))
                    Text(date.formatted(.dateTime.weekday(.narrow).locale(ClockMath.tr))).font(.caption2)
                }
                .help("\(dateLabel(date)) · \(values[index])" + (tile.kind == .water ? " bardak" : " sn"))
            }
        }.frame(height: 48, alignment: .bottom)
    }
}
