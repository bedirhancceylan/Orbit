import Foundation

/// Read the actual counters without starting, resetting or relabelling a tile.
/// Only the local UI receives the selected ID. Presence payloads use state + seconds.
struct PresenceActivity: Equatable {
    let id:UUID
    let state:FriendState
    let priority:Int

    init(_ tile:Tile,_ state:FriendState) {
        id=tile.id
        self.state=state
        priority=(state == .study ? 4 : state == .rest ? 2 : 0) + (tile.isStudyMode ? 1:0)
    }
}

struct PresenceSample {
    private(set) var activity:PresenceActivity?
    private(set) var nextTransition=Date.distantFuture
    // Only non-Ders Odak work lives here. FocusStore owns the precise focus spans.
    private(set) var workStart:Date?
    private(set) var workEnd:Date?

    init<S:Sequence>(_ tiles:S, at date:Date) where S.Element==Tile {
        for tile in tiles where !tile.isPreview {
            if tile.kind.isTimer {
                if case .running(let end)=tile.timer.phase, end>date {
                    nextTransition=min(nextTransition,end)
                    select(tile,tile.studyBreak ? .rest:.study)
                    if !tile.isStudyMode {
                        let start=end-Double(tile.timer.activeDuration)
                        // A resumed countdown has no independent wall start. Never
                        // infer a historical session from the initial target.
                        include(from:date.timeIntervalSince(start) <= 0.1 ? min(start,date):date,to:end)
                    }
                } else if tile.timer.paused {select(tile,.idle)}
            } else if tile.kind == .stopwatch || tile.kind == .pomodoro {
                let run=ClockRun(tile.options)
                guard let anchor=run.anchor else {
                    if run.offset.isFinite && run.offset>0 {select(tile,.idle)}
                    continue
                }
                let elapsed=run.elapsed(date)
                guard anchor.isFinite,elapsed.isFinite,(0...1e12).contains(elapsed) else {continue}
                let began=min(date,Date(timeIntervalSince1970:anchor))
                if tile.kind == .stopwatch {
                    select(tile,.study)
                    include(from:began,to:.distantFuture)
                } else {
                    let cycle=tile.pomodoroCycle(elapsed:elapsed)
                    nextTransition=min(nextTransition,date+cycle.remaining)
                    select(tile,cycle.focus ? .study:.rest)
                    if cycle.focus {
                        include(from:max(began,date-(cycle.length-cycle.remaining)),to:date+cycle.remaining)
                    }
                }
            }
        }
    }

    private mutating func select(_ tile:Tile,_ state:FriendState) {
        let next=PresenceActivity(tile,state)
        if next.priority > (activity?.priority ?? -1) {activity=next}
    }
    private mutating func include(from start:Date,to end:Date) {
        workStart=min(workStart ?? start,start)
        workEnd=max(workEnd ?? end,end)
    }
}

/// A single union of today's non-focus work. The daily view receives anonymous
/// intervals only. It never creates archive sessions or alters focus history.
struct PresenceDay {
    private var finished=[StudySpan]()
    private var began:Date?
    private var deadline:Date?
    private var previous:Date?
    private var resume=false
    private var interval:DateInterval?
    private var cached:(date:Date,total:Double,through:Date)?

    static func valid(_ spans:[StudySpan],calendar:Calendar) -> Bool {
        guard let first=spans.first else{return true}
        guard let bounds=calendar.dateInterval(of:.day,for:first.start) else{return false}
        var last=bounds.start
        for span in spans {
            guard span.start >= last,span.start < span.end,span.end <= bounds.end else{return false}
            last=span.end
        }
        return true
    }

    func throughMidnight(_ midnight:Date)->[StudySpan] {
        var spans=finished
        if let began,let deadline,began<min(midnight,deadline) {
            spans.append(.init(start:began,end:min(midnight,deadline)))
        }
        return spans
    }

    mutating func invalidate() {cached=nil}
    mutating func suspend(at date:Date) {
        finish(at:date)
        resume=true
        previous=date
    }

    private mutating func finish(at date:Date) {
        if let began,let deadline {
            let end=min(date,deadline)
            if end>began {append(.init(start:began,end:end),to:&finished)}
            invalidate()
        }
        began=nil
        deadline=nil
    }

    mutating func observe(_ sample:PresenceSample, at date:Date, calendar:@autoclosure ()->Calendar,
                          restoring:Bool=false, stored:[StudySpan]?=nil) {
        if restoring {
            self=PresenceDay()
            if let stored,Self.valid(stored,calendar:calendar()) {finished=stored}
            resume=true
        }
        if interval.map({date < $0.start || date >= $0.end}) ?? true {
            interval=calendar().dateInterval(of:.day,for:date)
            if let start=interval?.start {
                finished=finished.compactMap { span in
                    guard span.end>start,span.start<date else{return nil}
                    return StudySpan(start:max(span.start,start),end:min(span.end,date))
                }
                if let began {self.began=max(began,start)}
            }
            invalidate()
        }
        if let previous,date<previous {
            // Moving the clock back must not create future credit or an inverted interval.
            finished.removeAll {$0.start>=date}
            if let last=finished.last,last.end>date {finished[finished.count-1].end=date}
            began=nil;deadline=nil;resume=true
            invalidate()
        }
        if sample.workEnd == nil || (deadline.map{$0 < date} ?? false) {finish(at:date)}
        if let start=sample.workStart,let end=sample.workEnd {
            if began == nil {
                began=resume ? date:max(start,previous ?? date,interval?.start ?? date)
                invalidate()
            }
            if let deadline,deadline != end {invalidate()}
            deadline=end
        }
        previous=date
        resume=false
    }

    func snapshot(at date:Date,calendar:Calendar) -> [StudySpan]? {
        guard began != nil || !finished.isEmpty else{return nil}
        let day=calendar.startOfDay(for:date)
        var result=[StudySpan]()
        for span in finished where span.end>day && span.start<date {
            append(.init(start:max(day,span.start),end:min(date,span.end)),to:&result)
        }
        if let began,let deadline {
            append(.init(start:max(day,began),end:min(date,deadline)),to:&result)
        }
        return result.isEmpty ? nil:result
    }

    mutating func seconds(at date:Date,focus:FocusStore) -> Int {
        if let cached,date>=cached.date,date<cached.through {
            // An open auxiliary span covers every instant until its deadline.
            // Overlapping focus spans cannot increase this rate.
            return min(90000,Int(cached.total+date.timeIntervalSince(cached.date)))
        }
        let calendar=focus.archive.calendar
        guard var spans=snapshot(at:date,calendar:calendar) else {
            return Int(focus.summary().today.values.reduce(0,+))
        }
        // Compute overlap only when someone requests the daily total, never in
        // Desktop.tick. Manual Timer credit and concurrent counters count once.
        spans.append(contentsOf:focus.entries(on:date).flatMap(\.spans))
        var cursor=calendar.startOfDay(for:date),total=0.0
        for span in spans.sorted(by:{$0.start<$1.start}) {
            let start=max(cursor,span.start),end=min(span.end,date)
            if end>start {total+=end.timeIntervalSince(start);cursor=end}
        }
        if began != nil,let deadline,deadline>date,
           let end=calendar.dateInterval(of:.day,for:date)?.end {
            cached=(date,total,min(deadline,end))
        }
        return min(90000,max(0,Int(total)))
    }
}

private func append(_ span:StudySpan,to spans:inout [StudySpan]) {
    guard span.end>span.start else{return}
    if let last=spans.last,last.end>=span.start {
        spans[spans.count-1].end=max(last.end,span.end)
    } else {spans.append(span)}
}
