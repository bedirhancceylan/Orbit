import SwiftUI
import Engine

extension Tone {
    var menuLabel:String { self == .silent ? orbitText(rawValue,"Silent") : rawValue }
}
extension RingLength {
    var menuLabel:String {
        switch self {
        case .once: return orbitText(rawValue,"Once")
        case .ten: return orbitText(rawValue,"10 seconds")
        case .thirty: return orbitText(rawValue,"30 seconds")
        case .continuous: return orbitText(rawValue,"Until stopped")
        }
    }
}

extension EnvironmentValues {
    @Entry var requestedDuration:UUID?=nil
}

struct DurationField: View {
    @Environment(\.requestedDuration) private var request
    let name: String
    let seconds: Int
    var icon = "timer"
    var tint = ClockInk.mint
    let change: (Int) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool
    @State private var error = false
    @State private var original: Int?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName:icon).foregroundStyle(tint).frame(width:18).accessibilityHidden(true)
            Text(name).font(.system(size:13,weight:.medium)).lineLimit(1)
            Spacer(minLength: 0)
            adjustment(-60)
            TextField(orbitText("dk:sn","mm:ss"), text: $draft)
                .textFieldStyle(.plain).multilineTextAlignment(.center)
                .font(.system(size:15,weight:.medium)).monospacedDigit()
                .focused($focused).frame(width:100,height:32)
                .onChange(of:request,initial:true) {_,id in
                    if id != nil,icon=="timer" {focused=true}
                }
                .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:9))
                .overlay {
                    RoundedRectangle(cornerRadius:9).strokeBorder(error ? .red : focused ? tint : .primary.opacity(0.06),
                                                                 lineWidth:error || focused ? 1.5 : 1)
                        .allowsHitTesting(false)
                }
                .accessibilityLabel(name)
                .help(error ? orbitText("1 saniye ile 24 saat arasında bir süre yaz.","Enter a duration from 1 second to 24 hours.") : durationHint)
                .onAppear { sync() }
                .onChange(of: draft) { _, value in
                    guard focused else { return }
                    if let v = DurationText.parse(value) {
                        error = false
                        if v != seconds { change(v) }
                    } else {
                        error = !value.isEmpty
                        if let original, original != seconds { change(original) }
                    }
                }
                .onChange(of: seconds) { _, value in
                    // A preset can change the model without the text field losing focus.
                    if !focused || (DurationText.parse(draft) != value && value != original) {
                        if focused { original = value }
                        sync()
                    }
                }
                .onSubmit { accept() }
                .onChange(of: focused) { _, focus in
                    if focus { original = seconds } else { original = nil; sync() }
                }
            adjustment(60)
        }
    }
    private func adjustment(_ delta: Int) -> some View {
        let next = min(DurationText.limit,max(1,seconds+delta))
        let action = delta > 0 ? orbitText("Bir dakika ekle","Add a minute") : orbitText("Bir dakika çıkar","Subtract a minute")
        return Button {
            if focused { original = next }
            draft = DurationText.display(next)
            error = false
            change(next)
        } label: {
            Image(systemName:delta > 0 ? "plus":"minus").font(.system(size:12,weight:.semibold))
                .frame(width:26,height:26).background(.primary.opacity(0.065),in:Circle())
                .contentShape(Circle())
        }.buttonStyle(.plain).buttonRepeatBehavior(.enabled).disabled(next == seconds)
            .help(action).accessibilityLabel(name + " · " + action)
    }
    func accept() {
        if let v = DurationText.parse(draft) { change(v); focused = false }
        else { error = true }
    }
    func sync() { draft = DurationText.display(seconds); error = false }
}

private var durationHint: String {
    orbitText("Dakika, dk:sn veya sa:dk:sn  ·  En fazla 24 saat","Minutes, mm:ss or h:mm:ss  ·  Up to 24 hours")
}

struct AlarmPicker: View {
    @ObservedObject var tile: Tile
    var phase = false
    private var tone: Binding<Tone> {
        Binding(get: {
            if phase { return tile.phaseTone }
            return tile.timer.tone
        }, set: { chosen in
            if phase {
                tile.options["phaseTone"] = chosen.rawValue
                tile.options["sound"] = chosen == .silent ? "0" : "1"
            } else { tile.timer.tone = chosen }
            tile.previewTone(chosen)
        })
    }
    var body: some View {
        let title = phase ? orbitText("Geçiş sesi","Transition sound") : orbitText("Alarm sesi","Alarm sound")
        HStack(spacing:6) {
            Text(title)
            Spacer(minLength:4)
            Picker(title, selection: tone) {
                ForEach(Tone.allCases, id: \.self) { Text($0.menuLabel).tag($0) }
            }.labelsHidden().frame(width:142)
            Button { tile.previewTone(tone.wrappedValue) } label: { Image(systemName:"speaker.wave.2").frame(width:20) }
                .buttonStyle(.borderless).disabled(tone.wrappedValue == .silent).help(orbitText("Sesi dinle","Preview sound")).accessibilityLabel(orbitText("Sesi dinle","Preview sound"))
        }
    }
}

struct TimeSettingsPanel<Content:View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: Content
    var body: some View {
        content.buttonStyle(.automatic).fixedSize(horizontal:false,vertical:true)
            .padding(16).frame(width:384)
            .background(Color.rgb(scheme == .dark ? 0x191a25:0xf5f6fb))
    }
}

private struct TimerHeading: View {
    let symbol: String
    let title: String
    let subtitle: String
    var reset: (() -> Void)?

    var body: some View {
        HStack(spacing:10) {
            Image(systemName:symbol).font(.system(size:20,weight:.medium))
                .frame(width:38,height:38).background(.white.opacity(0.14),in:Circle())
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(CardLook.Role.title.font)
                Text(subtitle).font(CardLook.Role.note.font).foregroundStyle(.white.opacity(0.85))
            }.lineLimit(1)
            Spacer(minLength:0)
            if let reset {
                Button(action:reset) {
                    Label(orbitText("Sıfırla","Reset"),systemImage:"arrow.counterclockwise")
                        .font(.system(size:12,weight:.semibold)).padding(.horizontal,10).frame(height:28)
                        .background(.white.opacity(0.16),in:Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
                        .contentShape(Capsule())
                }.buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white).padding(.horizontal,14).frame(height:66)
        .background {
            OrbitBackdrop()
        }
        .clipShape(RoundedRectangle(cornerRadius:16,style:.continuous))
    }
}

private struct TimeCard<Content:View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius:16,style:.continuous)
        VStack(alignment:.leading,spacing:10) { content }
            .padding(13).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white.opacity(scheme == .dark ? 0.065:0.82),in:shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.08)).allowsHitTesting(false))
    }
}

struct TimerEditor: View {
    @ObservedObject var tile: Tile
    @FocusState private var typingLabel: Bool
    private var busy:Bool {tile.timer.paused || tile.timer.running}

    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            if !tile.isPreview && tile.timer.phase != .ready {
                HStack {
                    Button(orbitText("Sıfırla","Reset"),systemImage:"arrow.counterclockwise"){tile.reset()}
                    Spacer()
                    Button(tile.timerActionLabel){tile.toggleInstalledTimer()}
                }
            }
            TimeCard {
                DurationField(name:orbitText("Süre","Duration"),seconds:tile.timer.duration,change:configure)
                Text(durationHint).font(.caption).foregroundStyle(.secondary)
                HStack(spacing:6) {
                    ForEach(Countdown.presets + [90],id:\.self) { minutes in preset(minutes) }
                }
                if busy {
                    Text(orbitText("Yeni süre sıfırlama veya bitiş sonrasında geçerli.","The new duration applies after reset or completion."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Divider()
                HStack(spacing:7) {
                    Image(systemName:"tag").foregroundStyle(ClockInk.mint).frame(width:18).accessibilityHidden(true)
                    TextField(orbitText("Etiket","Label"),text:$tile.label)
                        .textFieldStyle(.plain).focused($typingLabel)
                        .padding(.horizontal,10).frame(height:30)
                        .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:9))
                        .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(typingLabel ? ClockInk.mint:.clear,lineWidth:1.5)
                            .allowsHitTesting(false))
                        .onChange(of:tile.label) { _, v in
                            if v.count > 48 { tile.label = String(v.prefix(48)) }
                        }
                }
            }
            FocusAlarmBox(tile:tile)
            if !tile.isPreview, tile.timer.phase == .finished, tile.options["creditEnd"] != nil,
               let store = tile.desktop?.focus, let id = tile.timer.runID {
                CreditButton(store:store, tile:tile, id:id)
            }
        }.counterAlert(for:tile)
    }

    private func configure(_ seconds:Int) {
        tile.timer.configure(seconds:seconds)
        if tile.timer.phase == .finished { tile.reset() }
    }

    private func preset(_ minutes:Int) -> some View {
        let selected = tile.timer.duration == minutes*60
        let label = OrbitFormat.current.minutes(minutes)
        return Button {
            if !tile.timerPresetsLocked { configure(minutes*60) }
        } label: {
            Text("\(minutes)").font(.system(size:13,weight:.medium)).monospacedDigit()
                .frame(maxWidth:.infinity,minHeight:27)
                .foregroundStyle(selected ? ClockInk.black:Color.primary)
                .background(selected ? ClockInk.mint:Color.primary.opacity(0.065),in:RoundedRectangle(cornerRadius:9,style:.continuous))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
            .accessibilityAddTraits(selected ? .isSelected:[])
            .disabled(tile.timerPresetsLocked)
    }
}

struct PhaseEditor: View {
    @ObservedObject var tile: Tile
    private var busy: Bool { let run = ClockRun(tile.options); return run.running || run.offset > 0 }
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            TimerHeading(symbol:"repeat",title:"Pomodoro",
                         subtitle:orbitText("Son turdan sonra uzun mola","Long break after the last round"),
                         reset:busy ? { ClockRun.reset(&tile.options) } : nil)
            TimeCard {
                Group {
                    Stepper(value:Binding(get:{tile.pomodoroRounds},set:{tile.options["rounds"]=String($0)}),
                            in:ClockCycle.roundRange) {
                        Label(orbitText("Tur sayısı","Rounds"),systemImage:"repeat")
                        Spacer()
                        Text(String(tile.pomodoroRounds)).monospacedDigit()
                    }
                    Divider()
                    field(orbitText("Odak","Focus"),"focus",25,"scope",ClockInk.mint)
                    Divider()
                    field(orbitText("Mola","Break"),"rest",5,"cup.and.saucer.fill",ClockInk.gray)
                    Divider()
                    field(orbitText("Uzun mola","Long break"),"long",15,"leaf.fill",ClockInk.gray)
                }.disabled(busy)
                Text(busy ? orbitText("Süreleri değiştirmek için sayacı sıfırla.","Reset the timer to change durations.") : durationHint)
                    .font(.caption).foregroundStyle(.secondary)
            }
            TimeCard {
                HStack(spacing:7) {
                    Image(systemName:"speaker.wave.2.fill").foregroundStyle(ClockInk.mint).frame(width:18).accessibilityHidden(true)
                    AlarmPicker(tile:tile,phase:true)
                }
            }
        }
    }
    private func field(_ title:String,_ key:String,_ fallback:Int,_ icon:String,_ tint:Color) -> some View {
        DurationField(name:title,seconds:tile.phaseSeconds(key,fallback),icon:icon,tint:tint) { s in
            tile.options[key] = String(s/60)
            tile.options[key + "Seconds"] = String(s)
        }
    }
}

extension Tile {
    var pomodoroRounds: Int {
        guard let count=options["rounds"].flatMap(Int.init),ClockCycle.roundRange.contains(count) else {return 4}
        return count
    }

    func pomodoroCycle(elapsed:TimeInterval)->ClockCycle {
        ClockCycle(elapsed:elapsed,focusSeconds:phaseSeconds("focus",25),restSeconds:phaseSeconds("rest",5),
                   longSeconds:phaseSeconds("long",15),rounds:pomodoroRounds)
    }

    var phaseTone: Tone {
        options["sound"] == "0" ? .silent : Tone(rawValue: options["phaseTone"] ?? "") ?? .glass
    }

    func phaseSeconds(_ key: String, _ fallback: Int) -> Int {
        if let v = options[key + "Seconds"].flatMap(Int.init) { return max(1,min(v,DurationText.limit)) }
        return min(1440,max(1,options[key].flatMap(Int.init) ?? fallback)) * 60
    }
}
