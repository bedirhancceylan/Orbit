import Foundation

/// Local-only auxiliary counter spans. The friend service continues to get
/// today's aggregate, never the archive or an individual reset.
struct StudyLedger:Codable,Equatable {
    var since:Date
    var other:[Date:[StudySpan]]=[:]
    var cutoffs:[Date:[Date]]=[:]

    func valid(in calendar:Calendar)->Bool {
        guard since.timeIntervalSinceReferenceDate.isFinite else{return false}
        for (day,spans) in other {
            guard calendar.startOfDay(for:day)==day,
                  let end=calendar.date(byAdding:.day,value:1,to:day),
                  spans.allSatisfy({$0.start>=day && $0.start<$0.end && $0.end<=end}) else{return false}
        }
        for (day,history) in cutoffs {
            guard calendar.startOfDay(for:day)==day,
                  let end=calendar.date(byAdding:.day,value:1,to:day),
                  history.allSatisfy({$0>=day && $0<=end}) else{return false}
        }
        return true
    }

    /// Close the old day before PresenceDay discards it. A restored snapshot
    /// may already include some spans, so merge them idempotently.
    mutating func close(_ spans:[StudySpan],before midnight:Date,calendar:Calendar) {
        for item in spans {
            var start=item.start
            let stop=min(midnight,item.end)
            while start<stop,let bounds=calendar.dateInterval(of:.day,for:start),bounds.end>start {
                let end=min(stop,bounds.end)
                let day=bounds.start
                other[day,default:[]].append(.init(start:start,end:end))
                start=end
            }
        }
        for day in Set(spans.map{calendar.startOfDay(for:$0.start)}).union([calendar.startOfDay(for:midnight-1)]) {
            if let items=other[day] {other[day]=Self.union(items)}
        }
    }

    static func union(_ spans:[StudySpan])->[StudySpan] {
        var merged=[StudySpan]()
        for span in spans.sorted(by:{$0.start<$1.start}) where span.start<span.end {
            if let last=merged.last,last.end>=span.start {
                merged[merged.count-1].end=max(last.end,span.end)
            } else {merged.append(span)}
        }
        return merged
    }

    @discardableResult mutating func change(day:Date,at now:Date,calendar:Calendar,undo:Bool)->Bool {
        guard let bounds=calendar.dateInterval(of:.day,for:day),day==bounds.start,day<=now else{return false}
        if undo {
            guard cutoffs[day]?.popLast() != nil else{return false}
            if cutoffs[day]?.isEmpty==true {cutoffs[day]=nil}
        } else {
            let stop=min(now,bounds.end)
            guard stop>(cutoffs[day]?.last ?? day) else{return false}
            cutoffs[day,default:[]].append(stop)
        }
        return true
    }
}

struct StudyColumn:Equatable,Identifiable {
    var id:Date {day}
    let day:Date
    let study:Double
    let total:Double?
    let future:Bool
    let reset:Bool
    /// The moment of a reset in the middle of the day. Time after it counts again.
    var resetUntil:Date?=nil
    /// The study time in the order of the day. Together they make `study`.
    var pieces:[StudyPiece]=[]
    /// Other counters ran beside the study time. They are the striped part of a bar.
    var hasOthers:Bool {!future && (total ?? study)-study>=1}
    var nonempty:Bool {!future && (total ?? study)>0}
}

/// One wall-clock hour of a day. A day with a clock change has 23 or 25.
struct StudyHour:Equatable,Identifiable {
    var id:Date {start}
    let start:Date
    let end:Date
    let study:Double
    /// Nil while the history of the other counters is incomplete.
    let total:Double?
    let future:Bool
    var pieces:[StudyPiece]=[]
}

/// What a week adds up to. Days before the first record are not counted as
/// days without work.
struct StudyWeekTotal:Equatable {
    let study:Double
    let average:Double?
    let best:StudyColumn?
    var record:Double=0
}

struct StudyGoalProgress:Equatable {
    let minutes:Int
    let seconds:Double
    var share:Double {min(1,max(0,seconds/Double(minutes*60)))}
    var reached:Bool {seconds>=Double(minutes*60)}
    var left:Double {max(0,Double(minutes*60)-seconds)}
}

struct StudyPage {
    let days:[StudyColumn]
    let calendar:Calendar
    let today:Date
    let goal:Int?
    private let first:Date?
    /// Whether a week before this one has anything to show. Nothing lies before the one with the first record.
    let earlier:Bool
    var maximum:Double {max(60,days.map{$0.total ?? $0.study}.max() ?? 0)}

    static func monday(_ instant:Date,in cal:Calendar)->Date {
        let day=cal.startOfDay(for:instant)
        return cal.date(byAdding:.day,value:-(cal.component(.weekday,from:day)+5)%7,to:day) ?? day
    }

    /// The counted time of one day, after a reset and without overlaps.
    private static func spans(on day:Date,at now:Date,archive:FocusArchive,study:[StudySpan],live:[StudySpan])->(net:[StudySpan],all:[StudySpan]?) {
        let cal=archive.calendar,today=cal.startOfDay(for:now)
        let ledger=archive.ledger ?? StudyLedger(since:today)
        let start=ledger.cutoffs[day]?.last ?? day
        let end=min(now,cal.date(byAdding:.day,value:1,to:day) ?? now)
        func trim(_ spans:[StudySpan])->[StudySpan] {
            spans.compactMap { span in
                let a=max(start,span.start), b=min(end,span.end)
                return a<b ? .init(start:a,end:b):nil
            }
        }
        let net=StudyLedger.union(trim(study))
        guard day>=ledger.since,day<=today else{return (net,nil)}
        return (net,StudyLedger.union(net+trim((ledger.other[day] ?? [])+live)))
    }

    init(_ selected:Date,at now:Date,archive:FocusArchive,live:[StudySpan]) {
        let cal=archive.calendar
        calendar=cal
        goal=archive.goal
        let today=cal.startOfDay(for:now)
        self.today=today
        let first=Self.monday(selected,in:cal)
        let stop=cal.date(byAdding:.day,value:7,to:first) ?? now
        self.first=archive.sessions.values.lazy.flatMap(\.spans).map(\.start).min().map{cal.startOfDay(for:$0)}
        let others=(archive.ledger?.other ?? [:]).lazy.filter{!$0.value.isEmpty}.map(\.key).min()
        earlier=[self.first,others].compactMap{$0}.contains{$0<first}
        let topics=Self.topics(archive,from:first,to:stop),study=topics.map(\.span)
        days=(0..<7).map { offset in
            let day=cal.date(byAdding:.day,value:offset,to:first)!
            let counted=Self.spans(on:day,at:now,archive:archive,study:study,live:live)
            let end=cal.date(byAdding:.day,value:1,to:day) ?? now,cut=archive.ledger?.cutoffs[day]?.last
            return StudyColumn(day:day,study:counted.net.reduce(0){$0+$1.seconds},
                               total:counted.all.map{$0.reduce(0){$0+$1.seconds}},
                               future:day>today,reset:cut != nil,resetUntil:cut.flatMap{$0<end ? $0:nil},
                               pieces:StudyPiece.pieces(topics,from:cut ?? day,to:min(now,end)))
        }
    }

    static func topics(_ archive:FocusArchive,from start:Date,to end:Date)->[(span:StudySpan,topic:String?)] {
        archive.sessions.values.flatMap { row in
            row.spans.indices.compactMap { index in
                let span=row.spans[index]
                return span.start<end && span.end>start ? (span,StudyTopic.named(row.topic(at:index))):nil
            }
        }
    }

    var week:StudyWeekTotal {week(of:nil)}
    /// The same figures for one topic of the week.
    func week(of id:String?)->StudyWeekTotal {
        func amount(_ day:StudyColumn)->Double {
            guard let id else{return day.study}
            return day.pieces.reduce(0){$0+(StudyTopic.id($1.topic)==id ? $1.seconds:0)}
        }
        let study=days.reduce(0){$0+amount($1)}
        let counted=first.map{first in days.filter{!$0.future && $0.day>=first}} ?? []
        let best=days.filter{amount($0)>0}.max{amount($0)<amount($1)}
        return .init(study:study,average:counted.isEmpty ? nil:study/Double(counted.count),best:best,record:best.map(amount) ?? 0)
    }

    func progress(_ day:StudyColumn)->StudyGoalProgress? {
        goal.map{.init(minutes:$0,seconds:day.study)}
    }

    static func hours(of day:Date,at now:Date,archive:FocusArchive,live:[StudySpan])->[StudyHour] {
        let cal=archive.calendar,day=cal.startOfDay(for:day)
        guard let midnight=cal.date(byAdding:.day,value:1,to:day) else{return []}
        let topics=topics(archive,from:day,to:midnight),study=topics.map(\.span)
        let opening=archive.ledger?.cutoffs[day]?.last ?? day
        let counted=spans(on:day,at:now,archive:archive,study:study,live:live)
        func seconds(_ list:[StudySpan],_ from:Date,_ to:Date)->Double {
            list.reduce(0){$0+max(0,min(to,$1.end).timeIntervalSince(max(from,$1.start)))}
        }
        var hours=[StudyHour](),start=day
        while start<midnight {
            let end=min(midnight,start+3600)
            hours.append(.init(start:start,end:end,study:seconds(counted.net,start,end),
                               total:counted.all.map{seconds($0,start,end)},future:start>now,
                               pieces:StudyPiece.pieces(topics,from:max(opening,start),to:min(now,end))))
            start=end
        }
        return hours
    }
}

extension Desktop {
    @MainActor @discardableResult func changeStudyDay(_ date:Date,undo:Bool,expected:Date?)->Bool {
        let now=focus.now(),cal=focus.archive.calendar
        guard writable,(failure==nil || saveIssue?.canRetry==true),hasStarted,!quitting,
              focus.archive.ledger?.cutoffs[date]?.last == expected else{return false}
        var record=snapshot(at:now)
        if !undo {
            let page=StudyPage(date,at:now,archive:focus.report(),live:record.counterDay ?? [])
            guard page.days.first(where:{$0.day==date})?.nonempty==true else{return false}
        }
        var next=record.focus?.ledger ?? StudyLedger(since:cal.startOfDay(for:now))
        guard next.change(day:date,at:now,calendar:cal,undo:undo) else{return false}
        record.focus?.ledger=next
        guard record.focus != nil,commitLayout(record) else{return false}
        focus.archive.ledger=next
        return true
    }

    /// Nil removes the goal. Recorded time never changes with it.
    @MainActor @discardableResult func changeStudyGoal(_ minutes:Int?)->Bool {
        guard writable,(failure==nil || saveIssue?.canRetry==true),hasStarted,!quitting,
              minutes.map(FocusArchive.goals.contains) != false else{return false}
        guard minutes != focus.archive.goal else{return true}
        var record=snapshot()
        record.focus?.goal=minutes
        guard record.focus != nil,commitLayout(record) else{return false}
        focus.archive.goal=minutes
        return true
    }
}
