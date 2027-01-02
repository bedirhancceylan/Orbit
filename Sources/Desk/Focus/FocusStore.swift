import SwiftUI
import Engine
import UserNotifications

struct StudySpan: Codable, Equatable {
    var start: Date
    var end: Date
    var seconds: Double { end.timeIntervalSince(start) }
    var valid: Bool { start.timeIntervalSinceReferenceDate.isFinite && end.timeIntervalSinceReferenceDate.isFinite && seconds > 0 && seconds <= Double(DurationText.limit) }
}

struct FocusEntry: Codable, Equatable, Identifiable {
    let id: UUID
    let widget: UUID
    var label: String
    let started: Date
    var spans: [StudySpan] = []
    var completed = false
    // Only frozen spans carry a label. Older archives have a single label per
    // session. Keep raw StudySpan free of labels for the shared time counters.
    var spanTopics:[Int:String]?
    func topic(at index:Int) -> String { spanTopics?[index] ?? label }
    mutating func changeTopic(to next:String) {
        guard next != label else {return}
        if !spans.isEmpty {
            var frozen=spanTopics ?? [:]
            for index in spans.indices where frozen[index]==nil {frozen[index]=label}
            spanTopics=frozen
        }
        label=next
    }
    var seconds: Double { spans.reduce(0) { $0 + $1.seconds } }
}

// All edits address the original span index. Repeated names and pauses never
// become one interval. No new fields are written to older layout archives.
extension FocusEntry {
    var historyTopicCount:Int {
        guard spanTopics?.isEmpty == false else{return spans.isEmpty ? 0:1}
        return Set(spans.indices.map{StudyTopic.id(StudyTopic.named(topic(at:$0)))}).count
    }
    var hasTopicHistory:Bool {historyTopicCount>1}
    var recordedTopic:String {StudyTopic.name(spans.isEmpty ? label:topic(at:0))}
    var hasQueuedTopic:Bool {
        !completed && !spans.isEmpty && spanTopics?.count==spans.count && !hasTopicHistory &&
            StudyTopic.id(StudyTopic.named(recordedTopic)) != StudyTopic.id(StudyTopic.named(label))
    }

    fileprivate func withHistory(_ kept:[StudySpan],renaming index:Int?=nil,to name:String="")->Self {
        // Capture labels before changing the fallback. The last surviving
        // interval is the session label, including after removing a whole topic.
        var edited=self
        edited.spans=kept
        let names=kept.indices.map{$0==index ? name:topic(at:$0)}
        edited.label=names.last ?? label
        var frozen=[Int:String]()
        for i in names.indices where names[i] != edited.label {frozen[i]=names[i]}
        edited.spanTopics=frozen.isEmpty ? nil:frozen
        return edited
    }

    struct Trim {
        struct Loss:Identifiable {
            let id:Int
            let amount:Double
            let removed:Bool
        }
        let original:FocusEntry
        let result:FocusEntry
        let losses:[Loss]

        init?(_ row:FocusEntry,to seconds:Int) {
            guard row.hasTopicHistory,(1...DurationText.limit).contains(seconds),
                  Double(seconds)<row.seconds,row.spans.allSatisfy(\.valid) else{return nil}
            var remaining=Double(seconds)
            var kept=[StudySpan](),changes=[Loss]()
            for (i,span) in row.spans.enumerated() {
                if remaining>=span.seconds {
                    kept.append(span)
                    remaining-=span.seconds
                } else {
                    if remaining>0 {kept.append(.init(start:span.start,end:span.start+remaining))}
                    changes.append(.init(id:i,amount:span.seconds-remaining,removed:remaining==0))
                    remaining=0
                }
            }
            guard !kept.isEmpty,!changes.isEmpty,kept.allSatisfy(\.valid) else{return nil}
            original=row
            result=row.withHistory(kept)
            losses=changes
        }
    }
}

struct FocusArchive: Codable, Equatable {
    var sessions: [UUID:FocusEntry] = [:]
    // Retain the original v2 field for lossless round trips with older builds.
    var pots: [Int] = []
    var timeZone = TimeZone.current.identifier
    var ledger:StudyLedger?=nil
    /// Net study minutes that the person wants to reach every day.
    var goal:Int?=nil
    static let goals=1...1440
    var calendar: Calendar {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = TimeZone(identifier:timeZone) ?? .current
        return cal
    }
    var validForStorage: Bool {
        guard ledger?.valid(in:calendar) != false,goal.map(Self.goals.contains) != false else{return false}
        guard sessions.allSatisfy({ id, s in
            id == s.id && s.started.timeIntervalSinceReferenceDate.isFinite &&
            s.spans.allSatisfy(\.valid) && s.spanTopics?.keys.allSatisfy(s.spans.indices.contains) != false &&
            s.seconds <= Double(DurationText.limit)+0.001 &&
            (!s.completed || s.seconds > 0)
        }) else { return false }
        guard !pots.isEmpty else { return true }
        let limit = completedCount
        return pots.allSatisfy { (0...limit).contains($0) }
    }
    var completedCount: Int { sessions.values.lazy.filter(\.completed).count }
    @discardableResult mutating func complete(_ entry: FocusEntry) -> Bool {
        guard entry.seconds > 0, sessions[entry.id]?.completed != true else { return false }
        var finished = entry.hasQueuedTopic ? entry.withHistory(entry.spans):entry
        finished.completed = true
        sessions[entry.id] = finished
        return true
    }
    mutating func correct(_ id:UUID, label:String, seconds:Int) {
        guard var row = sessions[id], !row.hasTopicHistory, (1...DurationText.limit).contains(seconds) else { return }
        var left = Double(seconds)
        var edited = [StudySpan]()
        for segment in row.spans where left > 0 {
            let length = min(left,segment.seconds)
            edited.append(StudySpan(start:segment.start,end:segment.start+length))
            left -= length
        }
        if left > 0 {
            let from = edited.last?.end ?? row.started
            edited.append(StudySpan(start:from,end:from+left))
        }
        row.spans = edited
        row.spanTopics = row.spanTopics?.filter { edited.indices.contains($0.key) }
        row.label = String(label.prefix(72))
        sessions[id] = row
    }

    /// Intervals are clipped to calendar boundaries, then attributed to the
    /// first course covering each overlapping slice. A second tile cannot
    /// multiply the user's day or week. A 23- or 25-hour day stays intact.
    func totals(through date: Date, days:Int = 1, after boundary:Date? = nil) -> [String:Double] {
        let cal = calendar
        guard (1...7).contains(days) else { return [:] }
        let start = cal.day(1-days,from:cal.startOfDay(for:date))
        return totals(from:max(start,boundary ?? start),through:date)
    }

    func totals(from start:Date,through date:Date) -> [String:Double] {
        let slices = sessions.values.flatMap { row -> [(Date,Date,String)] in
            row.spans.enumerated().compactMap { index,span in
                guard span.end>start,span.start<date else {return nil}
                return (span.start,min(date,span.end),row.topic(at:index))
            }
        }.sorted { a,b in
            // The chart settles a common start in the same way.
            a.0 == b.0 ? (StudyTopic.named(a.2) ?? "",a.1) < (StudyTopic.named(b.2) ?? "",b.1) : a.0 < b.0
        }
        var cursor = start
        var totals: [String:Double] = [:]
        for (from,to,name) in slices where to > cursor {
            totals[name,default:0] += to.timeIntervalSince(max(cursor,from))
            cursor = to
        }
        return StudyTopic.grouped(totals)
    }
}

struct ClockReading {
    let continuous:Double
    let awake:Double
    private static let continuousBase = ContinuousClock.now
    private static let awakeBase = SuspendingClock.now
    static func current() -> ClockReading {
        func seconds(_ d: Duration) -> Double { Double(d.components.seconds)+Double(d.components.attoseconds)/1e18 }
        return .init(continuous:seconds(continuousBase.duration(to:.now)), awake:seconds(awakeBase.duration(to:.now)))
    }
}

/// The desktop owns exactly one clock authority. Views only read or submit actions.
final class FocusStore: ObservableObject {
    @Published var archive = FocusArchive() {
        didSet { summaryBase=nil;weekPage=nil;recentNames=nil;colors=nil }
    }
    @Published var historyDate:Date?
    @Published private(set) var light = StudyLight.idle
    var onChange: (() -> Void)?
    var reading: () -> ClockReading = ClockReading.current
    var now: () -> Date = Date.init
    var announce: (Tile,UUID) -> Void = StudyAlerts.deliver
    var cancelAlert: (UUID) -> Void = StudyAlerts.cancel
    private var previousTap: [UUID:Double] = [:]
    var gapDecisions:[UUID:GapEndRequest]=[:]
    private struct Anchor {
        let id:UUID
        let baseline:ClockReading
        let wall:Date
        let left:Double
        let study:Bool
        let rest:Bool
        var recorded:Double = 0
    }
    private var anchors: [UUID:Anchor] = [:]
    private struct PausedWork { weak var tile:Tile? }
    private var suspended:[UUID:PausedWork] = [:]
    enum StudyLight { case idle, work, rest }

    // Include seconds since the latest checkpoint without writing to storage
    // every second, or starting another clock when the summary becomes visible.
    func report() -> FocusArchive { addingLiveTime(to:archive) }
    private func addingLiveTime(to base:FocusArchive) -> FocusArchive {
        var snapshot = base
        let awake = reading().awake
        for anchor in anchors.values where anchor.study && !anchor.rest {
            let elapsed = min(anchor.left,awake-anchor.baseline.awake)
            guard elapsed > anchor.recorded else { continue }
            snapshot.sessions[anchor.id]?.spans.append(.init(start:anchor.wall+anchor.recorded,end:anchor.wall+elapsed))
        }
        return snapshot
    }

    typealias Totals = (today:[String:Double],week:[String:Double])
    private struct SummaryBase {
        let date:Date
        let endOfDay:Date
        let history:Totals
        let tail:FocusArchive
        var last:Date
        var result:Totals
    }
    private var summaryBase:SummaryBase?
    var weekPage:FocusWeek?
    var recentNames:[String]?
    private var colors:StudyPalette?
    /// Made once per change of the archive, not once per second.
    func palette()->StudyPalette {
        if let colors {return colors}
        let made=StudyPalette(archive)
        colors=made
        return made
    }

    func restore(_ saved:FocusArchive) {
        anchors.removeAll()
        suspended.removeAll()
        previousTap.removeAll()
        gapDecisions.removeAll()
        archive=saved
        refreshLight()
    }

    func entries(on date:Date) -> [FocusEntry] {
        let cal=archive.calendar, key=cal.startOfDay(for:date)
        let page=week(containing:key)
        var ids=page.ids[key] ?? []
        if key==page.today {
            for anchor in anchors.values where anchor.study && !anchor.rest {ids.insert(anchor.id)}
        }
        let awake=reading().awake
        return ids.compactMap { id -> FocusEntry? in
            guard var row=archive.sessions[id] else{return nil}
            if let anchor=anchors[row.widget],anchor.id==id {
                let elapsed=min(anchor.left,awake-anchor.baseline.awake)
                if elapsed>anchor.recorded {
                    row.spans.append(StudySpan(start:anchor.wall+anchor.recorded,end:anchor.wall+elapsed))
                }
            }
            return row
        }.sorted {$0.started > $1.started}
    }

    // A checkpoint, correction or calendar rollover rebuilds history. Between
    // checkpoints only currently open and future-dated intervals can contribute.
    func summary() -> Totals {
        let date = now()
        if let cache = summaryBase, date >= cache.last, date < cache.endOfDay {
            if cache.tail.sessions.isEmpty ||
                floor(date.timeIntervalSinceReferenceDate) == floor(cache.last.timeIntervalSinceReferenceDate) {
                return cache.result
            }
            let live = addingLiveTime(to:cache.tail)
            let today = live.totals(through:date,after:cache.date)
            let week = live.totals(through:date,days:7,after:cache.date)
            let result = (StudyTopic.grouped(cache.history.today.merging(today,uniquingKeysWith:+)),
                          StudyTopic.grouped(cache.history.week.merging(week,uniquingKeysWith:+)))
            summaryBase?.result = result
            summaryBase?.last = date
            return result
        }
        let snapshot = report()
        let totals = (snapshot.totals(through:date),snapshot.totals(through:date,days:7))
        let end = archive.calendar.dateInterval(of:.day,for:date)?.end ?? date
        let active = Set(anchors.values.filter { $0.study && !$0.rest }.map(\.id))
        var tail = FocusArchive(timeZone:archive.timeZone)
        for (key,row) in archive.sessions where active.contains(key) || row.spans.contains(where:{$0.end>date}) {
            // Keep original span indices. Totals already clip at the cache boundary.
            tail.sessions[key] = row
        }
        summaryBase = SummaryBase(date:date,endOfDay:end,history:totals,tail:tail,last:date,result:totals)
        return totals
    }

    private func refreshLight() {
        summaryBase = nil;weekPage=nil
        let active = anchors.values.filter(\.study)
        let next: StudyLight = active.contains(where:{ !$0.rest }) ? .work : active.isEmpty ? .idle : .rest
        if next != light { light = next }
    }

    var hasRunningStudyBreak:Bool {
        let sample=reading()
        return anchors.values.contains { anchor in
            guard anchor.study,anchor.rest else {return false}
            let awake=sample.awake-anchor.baseline.awake
            let total=sample.continuous-anchor.baseline.continuous
            return awake>=0 && awake<anchor.left && total-awake<=1
        }
    }

    private func anotherCounter(_ tile:Tile) -> Bool {
        if let desk=tile.desktop {return !desk.allowCounter(tile)}
        return anchors.keys.contains {$0 != tile.id}
    }

    func start(tile:Tile,label:String,minutes:Int) {
        guard !tile.isPreview,!anotherCounter(tile),(1...1440).contains(minutes), !tile.timer.running, !tile.timer.paused, !tile.timer.ringing else { return }
        tile.setStudyMode(true)
        tile.label = String(label.prefix(72))
        tile.configureStudy(work:minutes*60, rest:minutes == 25 ? 300 : 600)
        previousTap[tile.id] = nil
        toggle(tile)
    }

    func startTask(tile:Tile,label:String,plan:TaskStudyPlan) {
        guard !tile.isPreview,!anotherCounter(tile),plan.valid,!tile.timer.running,!tile.timer.paused,!tile.timer.ringing else{return}
        tile.setStudyMode(true)
        if tile.savedTaskPlan==nil {
            tile.configureStudy(work:TaskStudyPlan.standard.work,rest:TaskStudyPlan.standard.rest)
        }
        tile.label=String(label.prefix(72))
        previousTap[tile.id]=nil
        toggle(tile,task:plan)
    }

    func toggle(_ tile:Tile) {toggle(tile,task:nil)}

    private func toggle(_ tile:Tile,task:TaskStudyPlan?) {
        guard !tile.isPreview else {return}
        if !tile.timer.running && !tile.timer.ringing && anotherCounter(tile) {return}
        let date = now(), clock = reading()
        if let last = previousTap[tile.id], clock.continuous-last < 0.085 { return }
        previousTap[tile.id] = clock.continuous
        if tile.timer.ringing { tile.acknowledge(); return }
        if tile.timer.running {
            update(tile,at:date)
            guard tile.timer.running else { return }
            pause(tile,at:date)
            return
        }
        if !tile.timer.paused {
            tile.options["breakRemaining"] = nil
            tile.options["creditEnd"] = nil
            tile.options["creditTarget"] = String(tile.timer.duration)
        }
        if tile.isStudyMode, !tile.timer.paused {
            tile.options["inkTaskID"]=nil
            tile.options["inkTaskCardID"]=nil
            let nextBreak = tile.timer.phase == .finished && !tile.studyBreak
            tile.options["studyBreak"] = nextBreak ? "1" : "0"
            if !nextBreak {tile.taskPlanOverride = task == tile.savedTaskPlan ? nil:task}
            let current=tile.taskPlanOverride
            let seconds=nextBreak ? (current?.rest ?? tile.studyRest):(current?.work ?? tile.studyWork)
            tile.timer.configure(seconds:seconds)
            tile.options["interrupted"] = nil
        }
        if tile.timer.paused { tile.options["interrupted"] = nil }
        if !tile.timer.paused, tile.isStudyMode { tile.options["studyLabel"] = tile.label }
        tile.timer.toggle(at:date)
        update(tile,at:date)
    }

    // A topic edit partitions one run at a single monotonic instant. It must
    // neither reset the timer nor create a second completion or notification.
    func switchTopic(_ label:String,for tile:Tile) {
        guard let run=tile.timer.runID,let existing=archive.sessions[run],
              existing.widget==tile.id,!existing.completed,existing.label != label else {return}
        if var anchor=anchors[tile.id],anchor.id==run,anchor.study,!anchor.rest {
            let elapsed=max(anchor.recorded,min(anchor.left,reading().awake-anchor.baseline.awake))
            record(anchor,elapsed:elapsed,done:false)
            anchor.recorded=elapsed
            anchors[tile.id]=anchor
        }
        archive.sessions[run]?.changeTopic(to:label)
    }

    private func record(_ anchor:Anchor, elapsed:Double, done:Bool) {
        guard anchor.study, !anchor.rest, elapsed > 0, var row = archive.sessions[anchor.id], !row.completed else { return }
        if elapsed > anchor.recorded {
            let begin = anchor.wall+anchor.recorded
            let end = anchor.wall+elapsed
            if let previous = row.spans.last, previous.end == begin, anchor.recorded > 0,
               row.spanTopics?[row.spans.count-1] == nil {
                row.spans[row.spans.count-1].end = end
            } else { row.spans.append(.init(start:begin,end:end)) }
        }
        if done {
            if archive.complete(row) {
                NotificationCenter.default.post(name:.orbitFocusCompleted, object:self, userInfo:["id":row.id])
            }
        } else if archive.sessions[row.id] != row { archive.sessions[row.id] = row }
    }

    func update(_ tile:Tile, at date:Date, restoring:Bool = false) {
        guard tile.kind.isTimer else { return }
        defer {
            if !tile.isPreview && (tile.timer.running || tile.timer.ringing) {
                tile.timerFrame.sample(tile.timer,at:date)
            }
        }
        if tile.timer.runID == nil && (tile.timer.running || tile.timer.paused || tile.timer.ringing) { tile.timer.identifyLegacyRun() }
        let clock = reading()
        if restoring,tile.isStudyMode,!tile.studyBreak,tile.timer.running || tile.timer.paused,
           let id=tile.timer.runID,let row=archive.sessions[id],!row.completed {
            // Earlier versions queued text for the next turn even when this
            // one was still unnamed. Never replace a saved, named session.
            if StudyTopic.clean(tile.options["studyLabel"] ?? "").isEmpty,
               ["Odak","Focus",""].contains(row.label),!StudyTopic.clean(tile.label).isEmpty {
                tile.options["studyLabel"]=tile.label
                archive.sessions[id]?.label=StudyTopic.name(tile.label)
            }
        }
        if restoring, tile.isStudyMode, tile.timer.running {
            let saved = tile.timer.runID.flatMap { archive.sessions[$0]?.seconds } ?? 0
            let target=tile.sessionTarget
            let left = tile.studyBreak ? Double(tile.options["breakRemaining"] ?? "") ?? Double(tile.timer.activeDuration) : target - saved
            tile.timer.checkpoint(remaining:max(0.001,left))
            tile.options["interrupted"] = "1"
            onChange?()
        }
        guard tile.timer.running, let id = tile.timer.runID else {
            if tile.timer.paused, tile.isStudyMode, let id = tile.timer.runID {
                suspended[id] = PausedWork(tile:tile)
            }
            if anchors.removeValue(forKey:tile.id) != nil { refreshLight() }
            tile.check(date,restoring:restoring)
            return
        }
        if anchors[tile.id]?.id != id, case .running(let end) = tile.timer.phase {
            suspended[id] = nil
            let left = min(Double(tile.timer.activeDuration),end.timeIntervalSince(date))
            let anchor = Anchor(id:id,baseline:clock,wall:date,left:left,study:tile.isStudyMode,rest:tile.studyBreak)
            anchors[tile.id] = anchor
            if anchor.study && !anchor.rest && archive.sessions[id] == nil {
                let label = tile.studyLabel
                archive.sessions[id] = FocusEntry(id:id,widget:tile.id,label:label,started:date)
            }
            refreshLight()
        }
        guard var anchor = anchors[tile.id], anchor.id == id else { return }
        let total = max(0,clock.continuous-anchor.baseline.continuous)
        let awake = max(0,clock.awake-anchor.baseline.awake)
        let elapsed = anchor.study ? awake : total
        let left = anchor.left - elapsed
        let interrupted = anchor.study && total - awake > 1
        if case .running(let end) = tile.timer.phase,
           abs(end.timeIntervalSince(date)-left) > 0.25 || (left <= 0) != (end <= date) {
            tile.timer.align(at:date,secondsLeft:left)
        }
        if interrupted && left > 0 {
            pause(tile,at:date,interrupted:true)
            return
        }
        if anchor.study && elapsed - anchor.recorded >= 10 && left > 0 {
            record(anchor,elapsed:elapsed,done:false)
            anchor.recorded = elapsed
            anchors[tile.id] = anchor
            if anchor.rest { tile.options["breakRemaining"] = String(left) }
            onChange?()
        }
        tile.check(date,restoring:restoring)
        guard !tile.timer.running, tile.timer.runID == id else { return }
        anchors[tile.id] = nil
        if !anchor.study {
            tile.options["creditEnd"] = String(date.addingTimeInterval(min(0,left)).timeIntervalSince1970)
            tile.options["creditLength"] = tile.options["creditTarget"] ?? String(tile.timer.activeDuration)
        }
        record(anchor,elapsed:anchor.left,done:true)
        refreshLight()
        if tile.timer.ringing && !tile.isPreview && tile.options["timerNotify"] == "1" { announce(tile,id) }
        onChange?()
    }

    private func pause(_ tile:Tile,at date:Date,interrupted:Bool = false) {
        guard tile.timer.running, let anchor = anchors.removeValue(forKey:tile.id) else { return }
        let sample = reading()
        let elapsed = max(0,anchor.study ? sample.awake-anchor.baseline.awake : sample.continuous-anchor.baseline.continuous)
        let left = max(0.001,anchor.left-elapsed)
        record(anchor,elapsed:min(anchor.left,elapsed),done:false)
        tile.timer.checkpoint(remaining:left)
        if anchor.study { suspended[anchor.id] = PausedWork(tile:tile) }
        if interrupted { tile.options["interrupted"] = "1" }
        refreshLight()
        onChange?()
    }
    func pauseGapTimer(_ tile:Tile) -> Bool {
        guard tile.inkDesign == .gap,!tile.studyBreak else {return false}
        return pauseCounter(tile)
    }

    func pauseCounter(_ tile:Tile) -> Bool {
        guard tile.kind.isTimer,tile.timer.running,!tile.isPreview else {return false}
        let date=now()
        update(tile,at:date)
        guard tile.timer.running else {return false}
        pause(tile,at:date)
        previousTap[tile.id]=nil
        return tile.timer.paused
    }

    func resumeGapTimer(_ tile:Tile,remaining:TimeInterval) -> Bool {
        guard tile.inkDesign == .gap,tile.timer.paused,!tile.studyBreak,!anotherCounter(tile),
              remaining>0,remaining<=tile.timer.remaining(at:now()) else {return false}
        previousTap[tile.id]=nil
        tile.timer.checkpoint(remaining:remaining)
        toggle(tile)
        return tile.timer.running
    }

    func gapEntry(_ tile:Tile) -> FocusEntry? {
        guard let run=tile.timer.runID,var row=archive.sessions[run],row.widget==tile.id else {return nil}
        if let anchor=anchors[tile.id],anchor.id==run,anchor.study,!anchor.rest {
            let elapsed=min(anchor.left,reading().awake-anchor.baseline.awake)
            if elapsed>anchor.recorded {
                row.spans.append(.init(start:anchor.wall+anchor.recorded,end:anchor.wall+elapsed))
            }
        }
        return row
    }

    func sleep(_ items:[Tile]) {
        gapDecisions.removeAll()
        for tile in items where tile.inkDesign == .gap && (tile.timer.running || tile.timer.paused) {
            tile.options["interrupted"]="1"
            if var run=tile.gapRun {run.needsReview=true;tile.gapRun=run}
        }
        for tile in items where tile.kind.isTimer && tile.timer.running {
            let date = now()
            update(tile,at:date)
            if tile.isStudyMode { pause(tile,at:date,interrupted:true) }
        }
    }
    func finishInk(_ tile:Tile) {
        guard tile.isStudyMode,!tile.studyBreak else{return}
        let id=tile.timer.runID
        remove(tile)
        if let id,let entry=archive.sessions[id],!entry.completed {_ = archive.complete(entry)}
        tile.stopSound()
        tile.timer.silence()
        tile.taskPlanOverride=nil
        tile.options["inkTaskID"]=nil
        tile.options["inkTaskCardID"]=nil
        onChange?()
    }

    func remove(_ tile:Tile) {
        gapDecisions[tile.id]=nil
        tile.timerNoticeToken = nil
        if let id = tile.timer.runID { suspended[id] = nil }
        if let id = tile.timer.runID, tile.options["timerNotify"] == "1" { cancelAlert(id) }
        if let anchor = anchors.removeValue(forKey:tile.id) {
            let elapsed = max(0,reading().awake - anchor.baseline.awake)
            record(anchor,elapsed:min(elapsed,anchor.left),done:false)
        }
        if let id=tile.timer.runID,let row=archive.sessions[id] {
            if row.seconds==0 {archive.sessions[id]=nil}
            else if row.hasQueuedTopic {archive.sessions[id]=row.withHistory(row.spans)}
        }
        previousTap[tile.id] = nil
        refreshLight()
    }

    func credit(_ tile:Tile) {
        guard !tile.isStudyMode, let id = tile.timer.runID, tile.timer.phase == .finished,
              let stamp = Double(tile.options["creditEnd"] ?? ""), stamp.isFinite,
              let length = Int(tile.options["creditLength"] ?? ""), (1...DurationText.limit).contains(length) else { return }
        let end = Date(timeIntervalSince1970:stamp)
        let start = end.addingTimeInterval(-Double(length))
        let row = FocusEntry(id:id,widget:tile.id,label:tile.studyLabel,started:start,spans:[StudySpan(start:start,end:end)])
        if archive.complete(row) {
            NotificationCenter.default.post(name:.orbitFocusCompleted,object:self,userInfo:["id":id])
            onChange?()
        }
    }
    func allowedSeconds(_ id:UUID) -> Int {
        guard let row=archive.sessions[id] else {return 0}
        let end=row.spans.last?.end ?? row.started
        let available=row.seconds+max(0,now().timeIntervalSince(end))
        var limit=DurationText.limit
        if let tile=suspended[id]?.tile,tile.timer.runID==id,tile.timer.paused {
            limit=min(limit,Int(tile.sessionTarget.rounded(.up))-1)
        }
        return Int(min(Double(limit),available))
    }

    func hasPendingTopic(_ row:FocusEntry)->Bool {
        guard row.hasQueuedTopic else{return false}
        if active(row.id) {return true}
        guard let tile=suspended[row.id]?.tile else{return false}
        return tile.timer.runID==row.id && tile.timer.paused
    }

    func historyEditable(_ row:FocusEntry)->Bool {
        guard !active(row.id),row.hasTopicHistory,archive.sessions[row.id]==row else{return false}
        if let tile=suspended[row.id]?.tile,tile.timer.runID==row.id,tile.timer.paused {return false}
        return true
    }
    @discardableResult func renameInterval(_ row:FocusEntry,index:Int,to text:String)->Bool {
        let name=StudyTopic.clean(text)
        guard row.spans.indices.contains(index),!name.isEmpty,name != row.topic(at:index) else{return false}
        return applyHistory(row,result:row.withHistory(row.spans,renaming:index,to:name))
    }
    @discardableResult func applyTrim(_ change:FocusEntry.Trim)->Bool {
        applyHistory(change.original,result:change.result)
    }
    private func applyHistory(_ row:FocusEntry,result:FocusEntry)->Bool {
        let instant=now()
        guard historyEditable(row),result.seconds<=row.seconds,
              row.spans.allSatisfy({$0.valid && $0.end<=instant}) else{return false}
        archive.sessions[row.id]=result
        onChange?()
        return true
    }
    @discardableResult func rename(_ id:UUID,to text:String)->Bool {
        let name=StudyTopic.clean(text)
        guard !name.isEmpty,!active(id),var row=archive.sessions[id],
              !row.hasTopicHistory,!hasPendingTopic(row) else{return false}
        if let tile=suspended[id]?.tile,tile.timer.runID==id,tile.timer.paused {
            // Without a topic the card keeps its own words, in the language of the moment.
            tile.label=StudyTopic.named(name) ?? ""
            tile.options["studyLabel"]=tile.label
        }
        // All recorded spans belong to the same normalized topic, even if
        // switching case or whitespace previously froze some spellings.
        row.label=name
        row.spanTopics=nil
        archive.sessions[id]=row
        onChange?()
        return true
    }
    @discardableResult func correct(_ id:UUID,label:String,seconds:Int) -> Bool {
        let label=StudyTopic.clean(label)
        guard !active(id),let row=archive.sessions[id],!row.hasTopicHistory,!label.isEmpty,
              seconds > 0, seconds <= allowedSeconds(id) else { return false }
        var edited=archive
        if hasPendingTopic(row) {
            // Legacy interrupted-session recovery can shorten a paused
            // interval with the same queued label. Never reassign any work.
            guard label==row.label,Double(seconds)<=row.seconds else{return false}
        } else {
            edited.sessions[id]?.spanTopics=nil
        }
        edited.correct(id,label:label,seconds:seconds)
        let instant=now()
        guard edited.sessions[id]?.spans.allSatisfy({$0.end<=instant})==true else {return false}
        if let tile = suspended[id]?.tile, tile.timer.runID == id, tile.timer.paused {
            tile.timer.checkpoint(remaining:tile.sessionTarget-Double(seconds))
            tile.label=StudyTopic.named(label) ?? ""
            tile.options["studyLabel"] = tile.label
        }
        archive=edited
        onChange?()
        return true
    }
    func active(_ id:UUID) -> Bool { anchors.values.contains { $0.id == id } }
}

extension Notification.Name { static let orbitFocusCompleted = Notification.Name("Orbit.Focus.Completed") }

extension Tile {
    var isStudyMode: Bool { panel == .timer && options["orbitMode"] == "focus" }
    var studyBreak: Bool { isStudyMode && options["studyBreak"] == "1" }
    /// Seconds that the session on the card is meant to last. Nova can go on with less than it started with.
    var sessionTarget: Double { gapRun?.target ?? Double(timer.activeDuration) }
    var studyWork: Int { savedDuration("studyWork",3000) }
    var studyRest: Int { savedDuration("studyRest",600) }
    var studyLabel: String {
        let text = isStudyMode && timer.phase != .ready ? options["studyLabel"] ?? label : label
        if isPreview && text.isEmpty {return "CS306"}
        return StudyTopic.name(text)
    }
    private func savedDuration(_ key:String,_ fallback:Int) -> Int {
        guard let n = Int(options[key] ?? ""), (1...DurationText.limit).contains(n) else { return fallback }
        return n
    }
    func setStudyMode(_ active:Bool) {
        guard !timer.running, !timer.paused, !timer.ringing, panel == .timer else { return }
        if active != isStudyMode {
            if active {
                options["classicSeconds"] = String(timer.duration)
                options["classicCompact"] = compact ? "1" : "0"
                options["orbitMode"] = "focus"
            } else {
                options["orbitMode"] = nil
                compact = options["classicCompact"] == "1"
            }
        }
        if active { compact = false }
        reset()
        if !active { timer.configure(seconds:savedDuration("classicSeconds",300)) }
    }
    func configureStudy(work:Int,rest:Int) {
        guard isStudyMode, !timer.running, !timer.paused, !timer.ringing,
              (1...DurationText.limit).contains(work), (1...DurationText.limit).contains(rest) else { return }
        options["studyWork"] = String(work)
        options["studyRest"] = String(rest)
        reset()
    }
}

enum StudyAlerts {
    static func identifier(_ id:UUID) -> String { "orbit.timer." + id.uuidString }
    static var available: Bool { Bundle.main.bundleIdentifier == "local.kiyi.desktop" }
    static func deliver(_ tile:Tile, id:UUID) {
        guard available else { return }
        tile.timerNoticeToken = id
        Task { @MainActor [weak tile] in
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            guard let tile, tile.timer.runID == id, tile.timerNoticeToken == id, tile.options["timerNotify"] == "1" else { return }
            guard status == .authorized || status == .provisional else {
                tile.options["timerNotify"] = "denied"
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Orbit"
            content.body = orbitText("Süre doldu","Time’s up")
            // Never put a task/course in a lock-screen notification or play a second sound.
            let request = UNNotificationRequest(identifier:identifier(id), content:content, trigger:nil)
            do {
                try await center.add(request)
                if tile.timer.runID != id || tile.timerNoticeToken != id || tile.options["timerNotify"] != "1" { cancel(id) }
            } catch {
                if tile.timer.runID == id && tile.timerNoticeToken == id { tile.options["timerNotify"] = "failed" }
            }
        }
    }
    static func cancel(_ id:UUID) {
        guard available else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers:[identifier(id)])
        center.removeDeliveredNotifications(withIdentifiers:[identifier(id)])
    }
}
