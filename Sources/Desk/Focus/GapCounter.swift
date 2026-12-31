import Foundation

extension Kind {
    var isSessionCounter: Bool { isTimer || self == .pomodoro || self == .stopwatch }
}

/// A read-only snapshot for local display. Labels and lap marks are never
/// copied into Nova's saved settings, focus archive or social presence.
struct GapConflict: Equatable {
    enum State { case working, onBreak }
    enum Source {
        case timer, dial, focus, nova, hourglass, pomodoro, stopwatch

        var title: String {
            switch self {
            case .timer: return orbitText("Zamanlayıcı", "Timer")
            case .dial: return InkDesign.timer.name
            case .focus: return InkDesign.study.name
            case .nova: return InkDesign.gap.name
            case .hourglass: return orbitText("Kum saati", "Hourglass")
            case .pomodoro: return "Pomodoro"
            case .stopwatch: return orbitText("Kronometre", "Stopwatch")
            }
        }
    }

    let card: UUID
    let run: UUID?
    let source: Source
    let label: String
    let state: State
    let duration: TimeInterval?
    let elapsed: TimeInterval
    let step: Int?
    let segments: [TimeInterval]
    let laps: [TimeInterval]
    private let anchor: TimeInterval?
    private let offset: TimeInterval?

    var remaining: TimeInterval? { duration.map { max(0, $0 - elapsed) } }
    var fraction: Double? { duration.map { min(1, max(0, elapsed / $0)) } }
    var segment: Int { (step ?? 0) % max(1,segments.count) }

    init?(_ tile: Tile, at now: Date) {
        guard !tile.isPreview, tile.kind.isSessionCounter else { return nil }
        card = tile.id
        if tile.kind.isTimer {
            let timer = tile.timer
            guard timer.running, case .running(let end) = timer.phase else { return nil }
            run = timer.runID
            anchor = end.timeIntervalSince1970
            offset = nil
            step = nil
            if tile.kind == .hourglass { source = .hourglass }
            else if tile.inkDesign == .gap { source = .nova }
            else if tile.isStudyMode { source = .focus }
            else { source = tile.inkDesign == .timer ? .dial : .timer }
            let length = source == .nova ? tile.gapRun?.target ?? Double(timer.activeDuration) : Double(timer.activeDuration)
            guard length.isFinite, length > 0 else { return nil }
            duration = length
            elapsed = min(length, max(0, length - timer.remaining(at:now)))
            state = tile.studyBreak ? .onBreak : .working
            segments = [length]
            laps = []
        } else {
            let clock = ClockRun(tile.options)
            guard clock.running else { return nil }
            run = nil
            anchor = clock.anchor
            offset = clock.offset
            let age = clock.elapsed(now)
            if tile.kind == .stopwatch {
                source = .stopwatch
                step = nil
                duration = nil
                elapsed = age
                state = .working
                segments = []
                laps = ClockLaps(tile.options["laps"] ?? "").totals
            } else {
                let cycle = tile.pomodoroCycle(elapsed:age)
                source = .pomodoro
                step = cycle.step
                duration = cycle.length
                elapsed = cycle.length - cycle.remaining
                state = cycle.focus ? .working : .onBreak
                segments = cycle.segments
                laps = []
            }
        }
        let name = StudyTopic.clean(tile.isStudyMode ? tile.options["studyLabel"] ?? tile.label : tile.label)
        // Nova names the counter that runs elsewhere. It must not tell what a cover hides.
        label = tile.covered || name == source.title ? "" : name
    }

    /// Revalidate a tap without comparing progress or the current language.
    func matches(_ other: Self) -> Bool {
        card == other.card && run == other.run && state == other.state && source == other.source &&
        step == other.step && anchor == other.anchor && offset == other.offset && segments == other.segments
    }

    /// Names the running counter and what is left of it in one line.
    var status: String {
        let subject = source.title + (state == .onBreak ? orbitText(" molada", " on a break") : orbitText(" aktif", " active"))
        func time(_ minutes: Int) -> String { OrbitFormat.current.duration(minutes: minutes) }
        guard let remaining else {
            return subject + " · " + orbitText("\(time(Int(elapsed / 60))) geçti", "\(time(Int(elapsed / 60))) elapsed")
        }
        if remaining < 60 { return subject + " · " + orbitText("1 dakikadan az kaldı", "less than a minute left") }
        let left = time(Int(ceil(remaining / 60)))
        return subject + " · " + orbitText("\(left) kaldı", "\(left) left")
    }
    /// The moment this phase ends if nobody pauses it.
    func end(from now: Date) -> Date? { remaining.map { now + $0 } }
    var action: String {
        switch source {
        case .focus: return orbitText("Tura git", "View session")
        case .nova: return orbitText("Nova’ya git", "View Nova")
        default: return orbitText("Sayaca git", "View timer")
        }
    }
    var hint: String {
        status + orbitText(". Başka bir sayaç başlatmak için duraklat.", ". Pause it to start another timer.")
    }
}

/// A desktop card, the Hub and an editor can be open at the same time.
/// Present a rejected start once and never persist the request.
final class CounterRejection {
    let active:GapConflict
    private weak var target:Tile?
    init(target:Tile,active:GapConflict) {self.target=target;self.active=active}
    func claim(for tile:Tile)->Bool {
        guard tile === target else {return false}
        target=nil
        return true
    }
}

extension Notification.Name {
    static let counterBlocked = Notification.Name("Orbit.Counter.Blocked")
}

extension Desktop {
    /// All user actions are dispatched synchronously on the desktop's main
    /// event loop. Read the actual models, including hidden cards and other
    /// profiles, rather than waiting for a menu or presence refresh.
    func runningCounter(excluding owner:UUID?=nil, at date:Date?=nil) -> GapConflict? {
        let instant=date ?? focus.now()
        for tile in items where tile.id != owner && tile.kind.isSessionCounter {
            if let counter=GapConflict(tile,at:instant) {return counter}
        }
        return nil
    }

    func allowCounter(_ tile:Tile)->Bool {
        guard writable,!quitting,!isDesktopIdle,!tile.isPreview else {return false}
        guard let active=runningCounter(excluding:tile.id) else {return true}
        NotificationCenter.default.post(name:.counterBlocked,object:CounterRejection(target:tile,active:active))
        return false
    }

    /// Older archives could contain parallel sessions. Never pick a winner
    /// or discard a lap. Study sessions have already checkpointed on load.
    func restoreCounterExclusivity(hadParallelSessions:Bool) {
        guard writable,hadParallelSessions else {return}
        let date=focus.now()
        for tile in items where !tile.isPreview && tile.kind.isSessionCounter {
            if tile.kind.isTimer {
                if tile.timer.running {_=focus.pauseCounter(tile)}
            } else if ClockRun(tile.options).running {
                _=tile.toggleClockRun(at:date)
            }
        }
    }
}

extension Tile {
    @discardableResult func toggleClockRun(at date:Date?=nil)->Bool {
        guard !isPreview else {return false}
        let run=ClockRun(options)
        guard !kind.isSessionCounter || run.running || desktop?.allowCounter(self) != false else {return false}
        run.toggle(date ?? desktop?.focus.now() ?? Date(),options:&options)
        return true
    }

    func resetClockRun()->ClockRun.Past? {
        guard !isPreview else {return nil}
        return ClockRun.clear(&options,at:desktop?.focus.now() ?? Date())
    }

    @discardableResult func restoreClockRun(_ past:ClockRun.Past)->Bool {
        guard !isPreview else {return false}
        return past.restore(&options,paused:desktop?.runningCounter(excluding:id) != nil)
    }

    @discardableResult func advancePomodoro()->Bool {
        guard !isPreview,kind == .pomodoro else {return false}
        let now=desktop?.focus.now() ?? Date(), run=ClockRun(options)
        guard !run.running || desktop?.allowCounter(self) != false else {return false}
        let elapsed=run.elapsed(now)
        var next=options
        next["elapsed"]=String((elapsed+pomodoroCycle(elapsed:elapsed).remaining).rounded())
        next["anchor"]=run.running ? String(now.timeIntervalSince1970):nil
        options=next
        return true
    }
}
