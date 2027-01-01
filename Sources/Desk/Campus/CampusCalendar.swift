import Foundation
import CryptoKit

enum CampusCategory: String, CaseIterable, Codable {
    case lesson, exam, homework, meeting
    var label: String {
        switch self {
        case .lesson: return orbitText("Ders","Class")
        case .exam: return orbitText("Sınav","Exam")
        case .homework: return orbitText("Ödev","Assignment")
        case .meeting: return orbitText("Görüşme","Meeting")
        }
    }
    private static func words(_ text:String) -> [String] {
        let locale=Locale(identifier:"tr_TR")
        return text.lowercased(with:locale).replacingOccurrences(of:"ı",with:"i")
            .folding(options:.diacriticInsensitive,locale:locale)
            .split(whereSeparator:{!$0.isLetter && !$0.isNumber}).map(String.init)
    }
    static func sourceCategory(_ value:String) -> Self? {
        for category in value.split(separator:",") {
            switch words(String(category)).joined(separator:" ") {
            case "class","classes","lesson","ders","dersler","lecture":return .lesson
            case "meeting","meetings","toplanti","gorusme","office hours":return .meeting
            case "exam","exams","sinav","sinavlar","quiz","midterm","vize","final":return .exam
            case "homework","assignment","assignments","odev","odevler","deadline","teslim","son teslim":return .homework
            default:continue
            }
        }
        return nil
    }
    static func guess(_ title:String) -> Self {
        let tokens=words(title),values=Set(tokens)
        if !values.isDisjoint(with:["teslim","teslimi","teslimin","teslimler","teslimleri","teslimine","teslimini",
                                    "odev","odevi","odevin","odevler","odevleri","odevini","odevine",
                                    "assignment","assignments","homework","deadline","deadlines"]) {return .homework}
        if !values.isDisjoint(with:["meeting","meetings","gorusme","gorusmesi","toplanti","toplantisi"])
            || (values.contains("office") && !values.isDisjoint(with:["hour","hours"])) {return .meeting}
        if !values.isDisjoint(with:["review","revision","practice","rehearsal","tekrar","tekrari","hazirlik"]) {return .lesson}
        if !values.isDisjoint(with:["exam","exams","sinav","sinavi","sinavlar","sinavlari","sinavina",
                                   "quiz","quizzes","vize","vizesi","midterm","midterms"]) {return .exam}
        if values.contains("final") && values.isDisjoint(with:["project","presentation","draft"]) {return .exam}
        return .lesson
    }
}

/// Only the fields actually displayed on the widget are retained.
/// No links, DESCRIPTION, ATTACH, account names, or unredacted UIDs.
struct CampusEvent: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var source = "manual"
    var series = ""
    var title: String
    var room: String = ""
    var kind: CampusCategory = .lesson
    var start: Date
    var end: Date
    var allDay = false
    var timeZone = TimeZone.current.identifier
    // Absent from older snapshots. Only a positive source signal is free.
    var available:Bool?
    var guessedAllDay:Bool?
    var shownAsFree:Bool {available==true && source != "manual"}
    var blocksFocus:Bool {
        if shownAsFree {return false}
        // An all-day external meeting cannot become free from an inferred title.
        return !(allDay && kind == .homework && guessedAllDay != true)
    }
    func pastDue(at date:Date) -> Bool {
        kind == .homework && (allDay ? end<=date:start<date)
    }
    var zone: TimeZone { TimeZone(identifier:timeZone) ?? .current }
    func active(at date: Date) -> Bool {
        if allDay || end > start { return end > date }
        return start >= date
    }
    var timeLabel:String {
        if allDay && kind == .homework {return orbitText("Saat belirtilmedi","No time set")}
        return allDay ? orbitText("Tüm gün","All day") : CampusClock.format(start,"HH:mm",zone:zone)
    }
    func timeLeft(at date:Date) -> String {
        if pastDue(at:date) {return orbitText("Teslim zamanı geçti","Past due")}
        if allDay {
            var cal = Calendar(identifier:.gregorian)
            cal.timeZone = zone
            let n = cal.dateComponents([.day],from:cal.startOfDay(for:date),to:cal.startOfDay(for:start)).day ?? 0
            return n < 1 ? orbitText("Bugün","Today") : orbitText("\(n) gün",n==1 ? "1 day":"\(n) days")
        }
        if start <= date { return orbitText("Şimdi","Now") }
        let minutes = Int(min(9_999_999,ceil(start.timeIntervalSince(date)/60)))
        if minutes < 24*60 { return OrbitFormat.current.duration(minutes:minutes) }
        return CampusClock.format(start,"d MMM",zone:zone)
    }

    static func safeText(_ input:String, limit:Int=128) -> String {
        input.replacingOccurrences(of:"\\n",with:" ").replacingOccurrences(of:"\\N",with:" ")
            .replacingOccurrences(of:"\\,", with:",").replacingOccurrences(of:"\\;", with:";")
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline })
            .filter { word in
                !word.contains("://") && !word.contains("?") && !word.contains("token=") && !word.hasPrefix("/")
            }.joined(separator:" ").prefix(limit).description
    }
    static func digest(_ text:String) -> String {
        SHA256.hash(data:Data(text.utf8)).map { String(format:"%02x",$0) }.joined()
    }
    static func key(_ source:String,_ series:String,_ original:Date?) -> String {
        digest(source+"|"+series+"|"+(original.map{String($0.timeIntervalSince1970)} ?? "-"))
    }
}

/// An imported calendar file, known only by the moment it was read.
struct CampusCopy:Equatable {
    // A connected calendar is read again every five minutes, a file never. Its
    // weekly repeats still fill two years, so an old copy looks as current as a
    // new one. Courses run in weeks: after more than seven days every class of
    // the timetable has met since the reading and could have moved a deadline.
    // A shorter limit would also mark the copy of a person who renews it weekly.
    static let limit:TimeInterval=7*86400
    let source:String
    let read:Date
    /// A clock that was set back makes the age negative, which is not old.
    func old(at now:Date) -> Bool {now.timeIntervalSince(read)>Self.limit}
}

struct CampusAgenda: Codable, Equatable {
    var saved:[CampusEvent] = []
    var enabled:Set<CampusCategory> = Set(CampusCategory.allCases)
    var calendarID:String?
    var imported:[String:Date] = [:]

    var categoryOverrides:[String:CampusCategory]?

    func resolved(_ event:CampusEvent) -> CampusEvent {
        guard let correction=categoryOverrides?[event.id] else {return event}
        var copy=event
        copy.kind=correction
        copy.guessedAllDay=nil
        return copy
    }

    func events(live:[CampusEvent]=[]) -> [CampusEvent] {
        let rows=saved+live
        return categoryOverrides?.isEmpty == false ? rows.map(resolved):rows
    }

    @discardableResult mutating func correct(_ row:CampusEvent,to category:CampusCategory?,live:[CampusEvent]=[]) -> Bool {
        let matches=(saved+live).filter{$0.id==row.id}
        guard row.source != "manual",matches.count==1,let current=matches.first,resolved(current)==row else {return false}
        var corrections=categoryOverrides ?? [:]
        corrections[row.id]=category
        categoryOverrides=corrections.isEmpty ? nil:corrections
        return true
    }

    mutating func removeImport(_ source:String) {
        for row in saved where row.source==source {categoryOverrides?[row.id]=nil}
        imported[source]=nil
        saved.removeAll{$0.source==source}
    }

    /// The copy a person should doubt while these events are shown. Without any
    /// event every copy counts, because an old one can hide what is new.
    func doubtful(_ shown:[CampusEvent],at now:Date,failed:String?=nil) -> CampusCopy? {
        let sources=Set(shown.map(\.source))
        return imported.map{CampusCopy(source:$0.key,read:$0.value)}
            .filter{(shown.isEmpty || sources.contains($0.source)) && ($0.old(at:now) || $0.source==failed)}
            .min{$0.read==$1.read ? $0.source<$1.source:$0.read<$1.read}
    }

    func next(at now:Date, live:[CampusEvent] = []) -> [CampusEvent] {
        var seen = Set<String>()
        return events(live:live).filter { enabled.contains($0.kind) && $0.active(at:now) && seen.insert($0.id).inserted }
            .sorted { $0.start == $1.start ? ($0.title,$0.id) < ($1.title,$1.id) : $0.start < $1.start }
    }

    mutating func merge(_ snapshot:CampusICS.Snapshot, at now:Date) throws {
        var entries = Dictionary(saved.map { ($0.id,$0) },uniquingKeysWith:{ _,new in new })
        // Refresh entire masters, but an isolated exception affects only its original occurrence.
        entries = entries.filter { _,event in
            event.source != snapshot.source || !snapshot.masters.contains(event.series)
        }
        for entry in snapshot.events { entries[entry.id] = entry }
        for key in snapshot.cancelled { entries[key] = nil }
        guard entries.count <= CampusICS.maximum else { throw CampusICS.Failure.size }
        for old in saved where old.source==snapshot.source && entries[old.id]==nil {
            categoryOverrides?[old.id]=nil
        }
        saved = entries.values.sorted { $0.id < $1.id }
        imported[snapshot.source] = now
    }

    static var preview:Self {
        let day = CampusClock.date(2026,12,28,9,20)
        let zone = CampusClock.istanbul.timeZone.identifier
        let rows:[(String,String,CampusCategory,Double)] = [
            (orbitText("CS306 · Veritabanları","CS306 · Databases"),"FENS G077",.lesson,40),
            (orbitText("MATH 203 · Kısa sınav","MATH 203 · Quiz"),"FASS 1089",.exam,190),
            (orbitText("CS301 · Görüşme saati","CS301 · Office hours"),"FENS",.meeting,340),
            (orbitText("CS306 · Proje","CS306 · Project"),"",.homework,640)
        ]
        return .init(saved:rows.enumerated().map { i,r in
            let start = day.addingTimeInterval(r.3*60)
            return CampusEvent(id:String(i),title:r.0,room:r.1,kind:r.2,start:start,end:start+1800,timeZone:zone)
        })
    }
}

enum CampusICS {
    static let maximum = 1500
    static let bytes = 2_000_000
    enum Failure: Error { case malformed, unsupported, size, empty }
    static func notice(imported:Int,skipped:Int) -> String {
        let events=imported==1 ? "1 event imported":"\(imported) events imported"
        let tasks=skipped==1 ? "1 task skipped":"\(skipped) tasks skipped"
        return orbitText("\(imported) etkinlik alındı · \(skipped) görev atlandı",events+" · "+tasks)
    }
    struct Snapshot {
        let source:String
        var events:[CampusEvent] = []
        var masters = Set<String>()
        var cancelled = Set<String>()
        var skippedTasks=0
    }
    private struct Field {
        var value:String
        var zone:String?
        var dateOnly:Bool = false
        func time(fallback:TimeZone) throws -> (Date,TimeZone,Bool) {
            let utc = value.hasSuffix("Z")
            let text = utc ? String(value.dropLast()) : value
            let day = dateOnly || text.count == 8
            var calendar = Calendar(identifier:.gregorian)
            if utc { calendar.timeZone = .gmt }
            else if let zone {
                guard let tz = TimeZone(identifier:zone) else { throw Failure.unsupported }
                calendar.timeZone = tz
            } else { calendar.timeZone = fallback }
            let raw = text.utf8.map { Int($0) }
            guard (day && raw.count == 8) || (!day && [13,15].contains(raw.count) && raw[8] == 84),
                  raw.indices.allSatisfy({ $0 == 8 || (48...57).contains(raw[$0]) }) else { throw Failure.malformed }
            func num(_ i:Int) -> Int { (raw[i]-48)*10+raw[i+1]-48 }
            let c = DateComponents(year:num(0)*100+num(2),month:num(4),day:num(6),
                hour:day ? 0:num(9),minute:day ? 0:num(11),second:raw.count == 15 ? num(13):0)
            guard let year = c.year,(1900...2200).contains(year), c.isValidDate(in:calendar), let d = calendar.date(from:c) else { throw Failure.malformed }
            return (d,calendar.timeZone,day)
        }
        func dates(zone:TimeZone) throws -> [Date] {
            try value.split(separator:",").map { try Field(value:String($0),zone:self.zone,dateOnly:dateOnly).time(fallback:zone).0 }
        }
    }
    private typealias Row = [String:[Field]]

    static func decode(_ data:Data,source:String,defaultZone:TimeZone = .current) throws -> Snapshot {
        guard data.count <= bytes else { throw Failure.size }
        guard var input = String(data:data,encoding:.utf8) else { throw Failure.malformed }
        if input.first == "\u{FEFF}" { input.removeFirst() }
        let logical = input.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
            .replacingOccurrences(of:"\n ",with:"").replacingOccurrences(of:"\n\t",with:"")
            .split(separator:"\n")
        guard logical.first?.uppercased() == "BEGIN:VCALENDAR",logical.last?.uppercased() == "END:VCALENDAR" else { throw Failure.malformed }
        var rows:[Row] = [], current:Row = [:], inside = false, nested = 0
        var zone = defaultZone
        var cancelAll = false,skippedTasks=0,skipDepth=0
        let allowed:Set<String> = ["UID","SUMMARY","LOCATION","CATEGORIES","DTSTART","DTEND","DURATION","STATUS","RECURRENCE-ID","EXDATE","RRULE","RDATE","SEQUENCE","TRANSP"]
        for line in logical {
            guard let (parts,colon) = property(line) else { throw Failure.malformed }
            guard let key = parts.first?.uppercased() else { throw Failure.malformed }
            let value = String(line[line.index(after:colon)...])
            let component=value.uppercased()
            if skipDepth>0 {
                if key=="BEGIN" {
                    guard component != "VEVENT",component != "VCALENDAR" else {throw Failure.malformed}
                    skipDepth+=1
                } else if key=="END" {
                    guard component != "VCALENDAR",skipDepth>1 || component=="VTODO" else {throw Failure.malformed}
                    skipDepth-=1
                }
                continue
            }
            if key=="BEGIN" && component=="VTODO" {
                guard !inside else {throw Failure.malformed}
                skippedTasks+=1
                skipDepth=1
                continue
            }
            if key == "BEGIN" && component == "VEVENT" {
                guard !inside else { throw Failure.malformed }
                inside = true; current = [:]; continue
            }
            if key == "END" && value.uppercased() == "VEVENT" {
                guard inside, nested == 0 else { throw Failure.malformed }
                guard rows.count < maximum else {throw Failure.size}
                inside = false; rows.append(current); continue
            }
            if !inside {
                if key == "METHOD" { cancelAll = value.uppercased() == "CANCEL" }
                if key == "X-WR-TIMEZONE" {
                    guard let tz = TimeZone(identifier:value) else { throw Failure.unsupported }
                    zone = tz
                }
                continue
            }
            if key == "BEGIN" { nested += 1; continue }
            if key == "END" { nested -= 1; continue }
            guard nested == 0, allowed.contains(key) else { continue }
            var field = Field(value:value)
            for part in parts.dropFirst() {
                let option = part.split(separator:"=",maxSplits:1)
                guard option.count == 2 else { throw Failure.malformed }
                if option[0].uppercased() == "TZID" { field.zone = String(option[1]).trimmingCharacters(in:CharacterSet(charactersIn:"\"")) }
                if part.uppercased() == "VALUE=DATE" { field.dateOnly = true }
                if option[0].uppercased() == "RANGE" { throw Failure.unsupported }
            }
            current[key,default:[]].append(field)
        }
        guard !inside,skipDepth==0 else { throw Failure.malformed }
        guard !rows.isEmpty else {throw Failure.empty}
        var snapshot = Snapshot(source:source,skippedTasks:skippedTasks)
        // Process exceptions last so file order cannot bring back moved or cancelled rows.
        for exceptions in [false,true] {
            for row in rows where (row["RECURRENCE-ID"] != nil) == exceptions {
                try Task.checkCancellation()
                try expand(row,in:&snapshot,defaultZone:zone,cancel:cancelAll)
                guard snapshot.events.count <= maximum else { throw Failure.size }
            }
        }
        return snapshot
    }

    // A quoted parameter such as ALTREP="cid:part1" may contain ":" and ";".
    // If the quote never closes, use the first colon in the line.
    private static func property(_ line:Substring) -> ([Substring],Substring.Index)? {
        var quoted=false,start=line.startIndex
        var parts:[Substring]=[]
        for i in line.indices {
            switch line[i] {
            case "\"":quoted.toggle()
            case ";" where !quoted:parts.append(line[start..<i]);start=line.index(after:i)
            case ":" where !quoted:return ((parts+[line[start..<i]]).filter{!$0.isEmpty},i)
            default:break
            }
        }
        guard let colon=line.firstIndex(of:":") else {return nil}
        return (line[..<colon].split(separator:";"),colon)
    }

    private static func expand(_ row:Row,in result:inout Snapshot,defaultZone:TimeZone,cancel:Bool) throws {
        func field(_ name:String) -> Field? { row[name]?.first }
        guard let uid = field("UID")?.value, !uid.isEmpty else { throw Failure.malformed }
        let series = CampusEvent.digest(uid)
        let original = try field("RECURRENCE-ID")?.time(fallback:defaultZone).0
        if original == nil { result.masters.insert(series) }
        if cancel || field("STATUS")?.value.uppercased() == "CANCELLED" {
            if let original { result.cancelled.insert(CampusEvent.key(result.source,series,original)) }
            return
        }
        guard let (start,zone,all) = try field("DTSTART")?.time(fallback:defaultZone) else { throw Failure.malformed }
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = zone; cal.firstWeekday = 2
        let end:Date
        if let f = field("DTEND") { end = try f.time(fallback:zone).0 }
        else if let f = field("DURATION") { end = try add(f.value,at:start,cal:cal) }
        else if all, let next = cal.date(byAdding:.day,value:1,to:start) { end = next }
        else { end = start }
        guard end >= start, !all || end > start else { throw Failure.malformed }
        let dayCount = cal.dateComponents([.day],from:start,to:end).day ?? 1
        let title = CampusEvent.safeText(field("SUMMARY")?.value ?? "")
        let room = CampusEvent.safeText(field("LOCATION")?.value ?? "",limit:96)
        let category=(row["CATEGORIES"] ?? []).compactMap{CampusCategory.sourceCategory($0.value)}.first
        let kind=category ?? CampusCategory.guess(title)
        let free=row["TRANSP"]?.count==1 && field("TRANSP")?.value.uppercased()=="TRANSPARENT"
        let excluded = Set(try (row["EXDATE"] ?? []).flatMap { try $0.dates(zone:zone) })
        var occurrences:Set<Date> = [start]
        if let rule = field("RRULE") {
            let repeatRule = try recurrence(rule.value,cal:cal)
            guard let limit = cal.date(byAdding:.year,value:2,to:start) else { throw Failure.malformed }
            for date in repeatRule.recurrences(of:start,in:start..<limit).prefix(maximum+1) {
                occurrences.insert(date)
            }
        }
        for rdate in row["RDATE"] ?? [] { occurrences.formUnion(try rdate.dates(zone:zone)) }
        let recurring = field("RRULE") != nil || field("RDATE") != nil
        for date in occurrences.subtracting(excluded).sorted() {
            let key = CampusEvent.key(result.source,series,original ?? (recurring ? date:nil))
            let finish = all ? cal.date(byAdding:.day,value:dayCount,to:date) ?? end : date.addingTimeInterval(end.timeIntervalSince(start))
            result.events.append(CampusEvent(id:key,source:result.source,series:series,
                title:title.isEmpty ? orbitText("Etkinlik","Event"):title,room:room,kind:kind,
                start:date,end:finish,allDay:all,timeZone:zone.identifier,
                available:free ? true:nil,guessedAllDay:all && category==nil ? true:nil))
        }
    }
    private static func add(_ duration:String, at date:Date, cal:Calendar) throws -> Date {
        guard duration.hasPrefix("P"), duration.count < 32 else { throw Failure.unsupported }
        var text = "", d = date
        for c in duration.dropFirst() {
            if c == "T" { continue }
            if c.isNumber { text.append(c); continue }
            guard let n = Int(text),n <= 86400,let component = (["W":Calendar.Component.weekOfYear,"D":.day,"H":.hour,"M":.minute,"S":.second] as [Character:Calendar.Component])[c],
                  let next = cal.date(byAdding:component,value:n,to:d) else { throw Failure.malformed }
            d = next; text = ""
        }
        guard text.isEmpty else { throw Failure.malformed }
        return d
    }
    private static func recurrence(_ text:String,cal:Calendar) throws -> Calendar.RecurrenceRule {
        typealias Rule = Calendar.RecurrenceRule
        guard text.count <= 512 else { throw Failure.size }
        var values:[String:String] = [:]
        for token in text.uppercased().split(separator:";") {
            let parts = token.split(separator:"=",maxSplits:1)
            guard parts.count == 2, values[String(parts[0])] == nil else { throw Failure.malformed }
            values[String(parts[0])] = String(parts[1])
        }
        let frequencies:[String:Rule.Frequency] = ["DAILY":.daily,"WEEKLY":.weekly,"MONTHLY":.monthly,"YEARLY":.yearly]
        guard let freq = frequencies[values["FREQ"] ?? ""],let interval = Int(values["INTERVAL"] ?? "1"),
              (1...365).contains(interval),Set(values.keys).isSubset(of:["FREQ","INTERVAL","COUNT","UNTIL","BYDAY","WKST","BYMONTHDAY"]) else { throw Failure.unsupported }
        let week:[String:Locale.Weekday] = ["MO":.monday,"TU":.tuesday,"WE":.wednesday,"TH":.thursday,"FR":.friday,"SA":.saturday,"SU":.sunday]
        var calendar = cal
        if let wk = values["WKST"] {
            guard let pos = ["SU","MO","TU","WE","TH","FR","SA"].firstIndex(of:wk) else { throw Failure.unsupported }
            calendar.firstWeekday = pos+1
        }
        var rule = Rule(calendar:calendar,frequency:freq,interval:interval,matchingPolicy:.strict)
        if let count = values["COUNT"] {
            guard let n = Int(count), n > 0, values["UNTIL"] == nil else { throw Failure.unsupported }
            guard n<=maximum else {throw Failure.size}
            rule.end = .afterOccurrences(n)
        }
        if let until = values["UNTIL"] { rule.end = .afterDate(try Field(value:until).time(fallback:cal.timeZone).0) }
        if let days = values["BYDAY"] {
            rule.weekdays = try days.split(separator:",").map { chunk in
                guard let day = week[String(chunk.suffix(2))] else { throw Failure.unsupported }
                if chunk.count == 2 { return .every(day) }
                guard freq == .monthly,let pos = Int(chunk.dropLast(2)), (-5...5).contains(pos),pos != 0 else { throw Failure.unsupported }
                return .nth(pos,day)
            }
        }
        if let days = values["BYMONTHDAY"] {
            guard freq == .monthly || freq == .yearly else { throw Failure.unsupported }
            rule.daysOfTheMonth = try days.split(separator:",").map {
                guard let day = Int($0),(-31...31).contains(day),day != 0 else { throw Failure.unsupported }
                return day
            }
        }
        return rule
    }
}
