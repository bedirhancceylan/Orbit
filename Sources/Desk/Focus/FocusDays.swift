import Foundation

enum StudyTopic {
    static func clean(_ text:String) -> String {
        String(text.prefix(72)).split(whereSeparator:\.isWhitespace).joined(separator:" ")
    }
    static func name(_ text:String) -> String {
        let value=clean(text)
        return value.isEmpty ? orbitText("Odak","Focus") : value
    }
    /// Capital letters never make another topic. A capital I belongs to ı in
    /// Turkish and to i in English, so all four letters share one key.
    static func key(_ name:String) -> String {
        name.replacingOccurrences(of:"İ",with:"i").replacingOccurrences(of:"ı",with:"i").folding(options:.caseInsensitive,locale:nil)
    }
    static func grouped(_ values:[String:Double]) -> [String:Double] {
        // Keep a deterministic spelling even when an older archive mixes case.
        var display=[String:String](), result=[String:Double]()
        for raw in values.keys.sorted() {
            let label=shown(raw), id=key(label)
            if display[id]==nil {display[id]=label}
            result[display[id] ?? label,default:0] += values[raw] ?? 0
        }
        return result
    }
}

extension Calendar {
    /// The start of the day that many days away. Where the clocks change at midnight a day begins
    /// at one o'clock, and days added to that moment would all begin at one.
    func day(_ count:Int,from date:Date)->Date {
        startOfDay(for:self.date(byAdding:.day,value:count,to:date) ?? date)
    }
}

/// A bounded calendar page. Use the exact next local midnight, including when
/// a daylight saving transition makes the day shorter or longer than 24 hours.
struct FocusWeek {
    let dates:[Date]
    let today:Date
    var totals=[Date:[String:Double]]()
    var ids=[Date:Set<UUID>]()
    init(around day:Date, now:Date, snapshot:FocusArchive) {
        let cal=snapshot.calendar
        today=cal.startOfDay(for:now)
        // Keep the most recent seven days on one page, even on Mondays.
        // Counted to noon, because a day that begins at one o'clock would miss a whole one until midnight.
        let distance=max(0,cal.dateComponents([.day],from:cal.startOfDay(for:day),to:today+12*3600).day ?? 0)
        let first=cal.day(-(6+(distance/7)*7),from:today)
        let boundaries=(0...7).map {cal.day($0,from:first)}
        dates=Array(boundaries.prefix(7))
        var days=Array(repeating:FocusArchive(timeZone:snapshot.timeZone),count:7)
        let stop=min(now,boundaries[7])
        // Index spans rather than session start dates: pauses may last several days.
        for row in snapshot.sessions.values {
            for span in row.spans where span.start<stop && span.end>first {
                for i in 0..<7 where span.end>boundaries[i] && span.start<boundaries[i+1] {
                    let date=boundaries[i]
                    guard date<=today else{break}
                    ids[date,default:[]].insert(row.id)
                    if date==today {continue}
                    // Retain the original start to preserve precedence across midnight.
                    days[i].sessions[row.id]=row
                }
            }
        }
        for i in 0..<7 where !days[i].sessions.isEmpty {
            totals[boundaries[i]]=days[i].totals(from:boundaries[i],through:boundaries[i+1])
        }
    }
}

extension FocusStore {
    /// The day in the history window. Without a choice it is today, also after midnight.
    var shownDay:Date {
        let today=archive.calendar.startOfDay(for:now())
        return min(today,historyDate ?? today)
    }
    /// Nil or today takes the choice back, whoever made it.
    func showDay(_ date:Date?) {
        let calendar=archive.calendar,today=calendar.startOfDay(for:now())
        historyDate=date.map {calendar.startOfDay(for:$0)}.flatMap {$0<today ? $0:nil}
    }
    func week(containing date:Date) -> FocusWeek {
        let calendar=archive.calendar, day=calendar.startOfDay(for:date), instant=now()
        if let page=weekPage,page.today==calendar.startOfDay(for:instant),page.dates.contains(day) {return page}
        let page=FocusWeek(around:day,now:instant,snapshot:report())
        weekPage=page
        return page
    }
    func day(_ date:Date) -> [String:Double] {
        let calendar=archive.calendar, start=calendar.startOfDay(for:date), today=calendar.startOfDay(for:now())
        if start==today {return summary().today}
        if start>today {return [:]}
        return week(containing:start).totals[start] ?? [:]
    }
    func recentTopics() -> [String] {
        if let cached=recentNames {return cached}
        var newest=[String:(Date,String)]()
        // A long history repeats few names.
        var known=[String:(key:String,name:String)?]()
        func include(_ label:String,at time:Date) {
            let topic=known[label] ?? {
                let made=StudyTopic.named(label).map{(key:StudyTopic.key($0),name:$0)}
                known[label] = .some(made)
                return made
            }()
            guard let (key,name)=topic else{return}
            if let last=newest[key],last.0>time || (last.0==time && last.1<=name) {return}
            newest[key]=(time,name)
        }
        for row in archive.sessions.values {
            for i in row.spans.indices {include(row.topic(at:i),at:row.spans[i].end)}
        }
        let names=newest.values.sorted {$0.0==$1.0 ? $0.1<$1.1 : $0.0>$1.0}.map(\.1)
        recentNames=names
        return names
    }

    /// Apply the committed topic to subsequent work only.
    func setTopic(_ text:String, for tile:Tile) {
        let input=String(text.prefix(72))
        if tile.label != input {tile.label=input}
        guard !tile.isPreview,tile.isStudyMode else{return}
        if !tile.studyBreak && (tile.timer.running || tile.timer.paused) {
            switchTopic(StudyTopic.name(input),for:tile)
            if tile.options["studyLabel"] != input {tile.options["studyLabel"]=input}
        }
        onChange?()
    }
}
