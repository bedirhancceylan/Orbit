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
    var nonempty:Bool {!future && (total ?? study)>0}
}

struct StudyPage {
    let days:[StudyColumn]
    let calendar:Calendar
    let today:Date
    var maximum:Double {max(60,days.map{$0.total ?? $0.study}.max() ?? 0)}

    static func monday(_ instant:Date,in cal:Calendar)->Date {
        let day=cal.startOfDay(for:instant)
        return cal.date(byAdding:.day,value:-(cal.component(.weekday,from:day)+5)%7,to:day) ?? day
    }

    init(_ selected:Date,at now:Date,archive:FocusArchive,live:[StudySpan]) {
        let cal=archive.calendar
        calendar=cal
        let today=cal.startOfDay(for:now)
        self.today=today
        let first=Self.monday(selected,in:cal)
        let stop=cal.date(byAdding:.day,value:7,to:first) ?? now
        let ledger=archive.ledger ?? StudyLedger(since:today)
        let study=archive.sessions.values.flatMap(\.spans).filter{$0.start<stop && $0.end>first}
        days=(0..<7).map { offset in
            let day=cal.date(byAdding:.day,value:offset,to:first)!
            let start=ledger.cutoffs[day]?.last ?? day
            let end=min(now,cal.date(byAdding:.day,value:1,to:day)!)
            func trim(_ spans:[StudySpan])->[StudySpan] {
                spans.compactMap { span in
                    let a=max(start,span.start), b=min(end,span.end)
                    return a<b ? .init(start:a,end:b):nil
                }
            }
            let net=StudyLedger.union(trim(study))
            let auxiliary=(ledger.other[day] ?? [])+live
            let complete=day>=ledger.since && day<=today
            let all=complete ? StudyLedger.union(net+trim(auxiliary)).reduce(0){$0+$1.seconds}:nil
            return StudyColumn(day:day,study:net.reduce(0){$0+$1.seconds},total:all,
                               future:day>today,reset:ledger.cutoffs[day]?.isEmpty==false)
        }
    }
}

extension Desktop {
    @MainActor @discardableResult func changeStudyDay(_ date:Date,undo:Bool,expected:Date?)->Bool {
        let now=focus.now(),cal=focus.archive.calendar
        guard writable,(failure==nil || saveIssue?.canRetry==true),hasStarted,!quitting,
              focus.archive.ledger?.cutoffs[date]?.last == expected else{return false}
        if !undo {
            let page=StudyPage(date,at:now,archive:focus.report(),live:social.counterDay ?? [])
            guard page.days.first(where:{$0.day==date})?.nonempty==true else{return false}
        }
        var next=focus.archive.ledger ?? StudyLedger(since:cal.startOfDay(for:now))
        guard next.change(day:date,at:now,calendar:cal,undo:undo) else{return false}
        var record=snapshot()
        record.focus?.ledger=next
        guard record.focus != nil,commitLayout(record) else{return false}
        focus.archive.ledger=next
        return true
    }
}
