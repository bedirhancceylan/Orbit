import SwiftUI
import Engine
import Combine
import Observation

enum Finish: String, Codable, CaseIterable {
    case glass = "Cam", liquid = "Sıvı cam", frost = "Buzlu", dusk = "Gece", pearl = "İnci", clear = "Saydam"
}
enum Accent: String, Codable, CaseIterable {
    case blue = "Gökyüzü", violet = "Leylak", sea = "Deniz", rose = "Mercan", gold = "Bal"
    /// The saved names stay Turkish, people read these.
    var title: String {
        switch self {
        case .blue: return orbitText("Gökyüzü", "Sky")
        case .violet: return orbitText("Leylak", "Lilac")
        case .sea: return orbitText("Deniz", "Sea")
        case .rose: return orbitText("Mercan", "Coral")
        case .gold: return orbitText("Bal", "Honey")
        }
    }
    var color: Color {
        switch self {
        case .blue: return Color(red: 0.20, green: 0.61, blue: 1)
        case .violet: return Color(red: 0.67, green: 0.52, blue: 1)
        case .sea: return Color(red: 0.15, green: 0.8, blue: 0.70)
        case .rose: return Color(red: 1, green: 0.46, blue: 0.53)
        case .gold: return Color(red: 0.98, green: 0.72, blue: 0.25)
        }
    }
}

struct Record: Codable, Equatable {
    var id = UUID()
    var kind: Kind
    var origin = CGPoint.zero
    var compact = false
    var locked = true
    var floating = false
    var finish = Finish.glass
    var accent = Accent.blue
    var label = ""
    var timer = Countdown()
    var options: [String: String] = [:]
    var scale: Double = 1
    var panel: PanelID?
    var spot: ScreenSpot?
    var followsStyle: Bool?
    var followsScale: Bool?
}

/// Display-only state. Changing this must not write a layout, touch a
/// playback session or change a timer's run ID.
@Observable private final class TileMotion {
    var paused=false
    var available:Bool?
    var covered=false
}

final class Tile: ObservableObject, Identifiable {
    private let motion=TileMotion()
    var motionPaused:Bool {
        get {motion.paused}
        set {motion.paused=newValue}
    }
    var motionAvailable:Bool {
        get {motion.available ?? [.landscape,.mac,.concert,.hourglass,.stars].contains(kind)}
        set {motion.available=newValue}
    }
    /// Set by the desktop while private cards are covered.
    var covered:Bool {
        get {motion.covered}
        set {motion.covered=newValue}
    }
    var canPauseMotion:Bool {
        !isPreview && [.landscape,.mac,.concert,.hourglass,.stars,.photos].contains(kind)
            && (motionAvailable || motionPaused)
    }
    let id: UUID
    let kind: Kind
    weak var desktop: Desktop?
    @MainActor lazy var deskMirror = DeskMirrorSession()
    lazy var forecasts=ForecastSession()
    @MainActor lazy var market = MarketSession(tile:self)
    @MainActor lazy var musicSession = PersonalMusicSession(tile:self)
    @MainActor lazy var studySession = StudySession(tile:self)
    lazy var campus = CampusSession()
    @MainActor lazy var meterSession = MeterSession()
    @MainActor lazy var wakeSession = MeterWake()
    @MainActor lazy var outputSession = PersonalOutputSession()
    @MainActor lazy var clipboardSession = ClipboardSession(tile:self)
    @Published var trackingClipboard = false
    let isPreview: Bool
    /// Catalog examples only. These values are shown, never recorded.
    let samples: [String: String]
    let showsExample: Bool
    let panel: PanelID?
    var spot: ScreenSpot?
    @Published var followsStyle: Bool
    @Published var followsScale: Bool
    @Published var origin: CGPoint
    @Published var compact: Bool
    @Published var locked: Bool
    @Published var floating: Bool
    @Published var finish: Finish
    @Published var accent: Accent
    @Published var label: String
    @Published var timer: Countdown
    lazy var timerFrame = TimerRenderClock()
    // Store only the last decoded subject key. Restores and edits both change
    // studyTasks, so this also invalidates correctly for programmatic updates.
    private var subjectIndex:(source:String,normalized:String)?
    var subjectKey:String {
        guard panel == .three,let data=options["studyTasks"] else{subjectIndex=nil;return ""}
        if let cached=subjectIndex,cached.source==data {return cached.normalized}
        let key=PanelID.normalized(courseSearchTerms)
        subjectIndex=(data,key)
        return key
    }
    // Nova asks every second which tasks fit. The list is read again only after it changed.
    private var boardIndex:(source:String,board:StudyBoard?)?
    var indexedStudyBoard:StudyBoard? {
        guard panel == .three,let data=options["studyTasks"] else{boardIndex=nil;return nil}
        if let cached=boardIndex,cached.source==data {return cached.board}
        let board=readableStudyBoard
        boardIndex=(data,board)
        return board
    }
    @Published var options: [String: String]
    @Published var scale: Double
    var tint: Color { finish == .pearl ? accent.color.mix(with: .black, by: 0.26) : accent.color }
    var title: String { label.isEmpty ? (panel?.name ?? kind.localizedToolName) : label }
    var size: CGSize {
        inkDesign?.cardSize ?? panel?.size ?? kind.toolSize
    }
    var scaled: CGSize { CGSize(width: size.width * scale, height: size.height * scale) }
    var record: Record {
        .init(id: id, kind: kind, origin: origin, compact: compact, locked: locked, floating: floating, finish: finish, accent: accent, label: label, timer: timer, options: samples.isEmpty ? options : options.filter { samples[$0.key] != $0.value }, scale: scale, panel: panel, spot: spot, followsStyle: followsStyle, followsScale: followsScale)
    }
    init(_ row: Record, preview: Bool = false, example: Bool = false) {
        showsExample = preview && example
        // A panel or Ink face keeps its own example. Existing values always win.
        samples = preview && example && row.panel == nil ? CardSamples.options(row.kind).filter { row.options[$0.key] == nil } : [:]
        id = row.id; kind = row.kind; isPreview = preview
        panel = row.kind == .timer ? .timer : row.panel
        spot = row.spot
        followsStyle = row.followsStyle ?? (row.panel != nil)
        followsScale = row.followsScale ?? (row.panel != nil)
        origin = row.origin; compact = row.compact; locked = row.locked
        floating = row.floating; finish = row.finish; accent = row.accent
        label = row.label; timer = row.timer; options = row.options.merging(samples) { own, _ in own }
        scale = min(2, max(0.65, row.scale))
    }

    // A view can be occluded for hours. The host advances this independent gate
    // and never replays transitions from before a pause, skip or relaunch.
    private var previousPhase: (anchor: Double, step: Int)?
    var timerNoticeToken: UUID?
    func phaseAlarm(at now: Date) -> Tone? {
        let run = ClockRun(options)
        guard kind == .pomodoro, let anchor = run.anchor else {
            previousPhase = nil
            return nil
        }
        let cycle = pomodoroCycle(elapsed:run.elapsed(now))
        defer { previousPhase = (anchor,cycle.step) }
        guard let old = previousPhase, old.anchor == anchor, cycle.step == old.step + 1,
              cycle.length - cycle.remaining < 5, phaseTone != .silent else { return nil }
        return phaseTone
    }
    private var sound: NSSound?
    private var lastChime = Date.distantPast
    private var played = false

    func previewTone(_ tone: Tone) {
        if !timer.ringing { sound?.stop(); sound = Self.makeSound(tone); sound?.play() }
    }
    static func makeSound(_ tone: Tone) -> NSSound? {
        guard tone != .silent else { return nil }
        return NSSound(contentsOfFile: "/System/Library/Sounds/\(tone.rawValue).aiff", byReference: false)
    }
    func check(_ now: Date, restoring: Bool = false) {
        var next = timer
        next.update(at: now, restoring: restoring)
        if next != timer { timer = next }
        if timer.ringing, !isPreview, timer.tone != .silent {
            if !played || (timer.length != .once && now.timeIntervalSince(lastChime) >= 1.3 && sound?.isPlaying != true) {
                sound?.stop()
                sound = Self.makeSound(timer.tone)
                if sound?.play() != true { NSSound.beep() }
                lastChime = now
                played = true
            }
        } else if played { stopSound() }
    }
    func stopSound() { sound?.stop(); sound = nil; played = false }
    func acknowledge() { stopSound(); timer.silence() }
    func toggle() {
        if !isPreview, let desktop { desktop.focus.toggle(self) }
        else if timer.ringing { acknowledge() }
        else { timer.toggle(at:Date()) }
    }
    func reset() {
        if !isPreview { desktop?.focus.remove(self) }
        stopSound()
        timer.reset()
        var cleaned = options
        for key in ["inkTaskID","inkTaskCardID","inkTaskPlan","studyLabel","studyBreak","interrupted","breakRemaining","creditEnd","creditTarget","creditLength"] {
            cleaned.removeValue(forKey:key)
        }
        if cleaned != options { options = cleaned }
        if isStudyMode {
            timer.configure(seconds:studyWork)
        }
    }
    deinit { sound?.stop() }
}
