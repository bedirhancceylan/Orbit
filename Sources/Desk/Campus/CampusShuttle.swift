import Foundation

/// Only origin departures count. An intermediate arrival is never a departure.
enum CampusClock {
    static var locale:Locale { OrbitFormat.current.locale }
    static var istanbul: Calendar {
        var cal = Calendar(identifier:.gregorian)
        if let zone = TimeZone(identifier:"Europe/Istanbul") { cal.timeZone = zone }
        return cal
    }
    static func date(_ y:Int,_ m:Int,_ d:Int,_ h:Int=0,_ min:Int=0) -> Date {
        istanbul.date(from:.init(year:y,month:m,day:d,hour:h,minute:min)) ?? .distantPast
    }
    static func format(_ date:Date, _ pattern:String, zone:TimeZone = istanbul.timeZone) -> String {
        let display=OrbitFormat.current
        if pattern=="HH:mm" {return display.time(date,zone:zone)}
        let fields=pattern.replacingOccurrences(of:"HH:mm",with:"").filter(\.isLetter)
        let day=display.date(date,zone:zone,template:fields)
        guard pattern.contains("HH:mm") else {return day}
        return day+(pattern.contains("·") ? " · ":" ")+display.time(date,zone:zone)
    }

    // Official timetable comparisons and editable schedule syntax always use
    // Istanbul's 24-hour clock. They must not depend on the UI language.
    static func clock(_ date:Date) -> String {
        let parts=istanbul.dateComponents([.hour,.minute],from:date)
        return String(format:"%02d:%02d",parts.hour ?? 0,parts.minute ?? 0)
    }
}

struct CampusRoute: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var station: String
    var outbound: Bool
    var first: Date
    var last: Date
    var checked: Date
    // Gregorian weekday number, 1 = Sunday. Values are minutes after local midnight.
    var byDay: [Int:[Int]]
    var special: [String:[Int]] = [:]
    var official = false

    var departureStop:String {
        official && outbound && station=="Kampüs" ? orbitText("Kampüs","Campus") : station
    }
    var direction: String {
        let campus = orbitText("Kampüs","Campus")
        return outbound ? campus + " → " + name : name + " → " + campus
    }
    func times(_ day:Date) -> [Int] {
        let cal = CampusClock.istanbul
        guard day >= cal.startOfDay(for:first), day <= cal.startOfDay(for:last) else { return [] }
        return special[Self.key(day)] ?? byDay[cal.component(.weekday,from:day)] ?? []
    }
    static func key(_ date:Date) -> String {
        let parts = CampusClock.istanbul.dateComponents([.year,.month,.day], from:date)
        return String(format:"%04d-%02d-%02d",parts.year ?? 0,parts.month ?? 0,parts.day ?? 0)
    }
    static func parse(_ text:String) -> [Int]? {
        var result = Set<Int>()
        for token in text.split(whereSeparator:{ $0.isWhitespace || $0 == "," || $0 == ";" }) {
            let pair = token.split(omittingEmptySubsequences:false,whereSeparator: { $0 == ":" || $0 == "." })
            guard pair.count == 2, pair[0].count <= 2, pair[1].count == 2,
                  pair.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
                  let hour = Int(pair[0]), let minute = Int(pair[1]),
                  (0...23).contains(hour), (0...59).contains(minute) else { return nil }
            result.insert(hour*60+minute)
        }
        return result.sorted()
    }

    // Rechecked 28 December 2026 on the university's public transit page.
    // This snapshot expires at the end of 30 December. No assumptions about the next term.
    static let officialPage = "https://www.sabanciuniv.edu/tr/kampus-shuttle-seferleri"
    static let officialRoutes: [CampusRoute] = {
        var routes: [CampusRoute] = []
        func route(_ code:String,_ name:String,_ out:Bool,_ week:String,_ sat:String,_ sun:String,
                   friday:String?=nil) {
            let days = [sun,week,week,week,week,friday ?? week,sat]
            var schedule:[Int:[Int]] = [:]
            for (index,values) in days.enumerated() {
                guard let numbers = parse(values) else { return }
                schedule[index+1] = numbers
            }
            routes.append(CampusRoute(id:code+(out ? "-out":"-in"),name:name,station:out ? "Kampüs" : name,
                outbound:out,first:CampusClock.date(2026,10,30),last:CampusClock.date(2026,12,30),
                checked:CampusClock.date(2026,12,28),byDay:schedule,official:true))
        }
        route("levent","4. Levent",true,"13:40 15:40 16:45 19:40","","19:40")
        route("levent","4. Levent",false,"07:30 08:45 11:00 21:30","","21:30")
        route("kadikoy","Kadıköy",true,"13:45 17:45 19:50","","")
        route("kadikoy","Kadıköy",false,"07:00 09:00 15:00","02:00","",friday:"02:00 07:00 09:00 15:00")
        route("metro","Kurtköy Metro",true,"07:30 09:40 10:40 11:40 13:00 13:45 14:45 15:45 16:45 18:00 19:45 21:00 22:30 23:30",
              "07:30 11:10 13:10 14:40 17:15 18:30 20:00 21:30 23:00","07:30 11:00 13:00 14:30 17:00 18:30 20:00 21:30 23:00")
        let metro = "07:50 08:20 09:00 10:05 11:05 12:05 14:00 15:30 16:15 17:25 19:00 20:15 21:30 23:00"
        route("metro","Kurtköy Metro",false,metro+" 23:55",
              "00:45 08:00 10:15 11:30 13:30 15:00 17:45 19:00 20:45 22:00 23:30",
              "08:10 10:15 11:30 13:30 15:00 17:30 19:00 20:45 22:00 23:30",friday:"00:45 "+metro)
        route("viaport","Viaport",true,"10:40 12:50 13:45 15:50 18:45 19:45 21:00 22:30","11:10 13:10 14:40 17:15 20:00","13:00 14:30 17:00 20:00")
        route("viaport","Viaport",false,"08:10 09:00 10:00 12:15 14:00 16:25 19:15 21:40","08:10 10:25 11:40 15:10 19:15 21:00","10:25 11:40 15:10 19:15 21:00")
        let outward = "12:50 14:30 17:00 19:00", inward = "08:30 10:00 13:05 15:15"
        route("icmeler","İçmeler Marmaray",true,"09:55 10:55 13:55 15:55 18:40",outward,outward)
        route("icmeler","İçmeler Marmaray",false,"08:00 08:40 11:10 12:10 14:40 20:30",inward,inward)
        route("cekmekoy","Çekmeköy",true,"19:40","","")
        route("cekmekoy","Çekmeköy",false,"07:50","","")
        return routes
    }()
}

struct CampusPlan: Codable, Equatable {
    var custom:[CampusRoute] = []
    var favorite:String?
    var walk = 8
    var buffer = 5
    var overrides:[String:[String:[Int]]] = [:]
    var alarm:Date?
    var routes:[CampusRoute] { CampusRoute.officialRoutes + custom }
    var current:CampusRoute? {
        guard var route = routes.first(where:{ $0.id == favorite }) else { return nil }
        if let changes = overrides[route.id] {
            route.special.merge(changes,uniquingKeysWith:{ _,new in new })
        }
        return route
    }
    enum State: Equatable {
        case choose, invalid, expired, later, noService, holiday, lastPassed, missed, tomorrow, otherDay, waiting, go, reduced
    }
    struct Window: Equatable {
        var state:State
        var departures:[Date] = []
        var leave:Date?
        var minutes:Int?
        /// Leaves later than now, but the walk alone takes longer than that.
        var missed:Date?
        var exception = false
        var alertDate:Date? {
            guard [.waiting,.tomorrow,.otherDay].contains(state), let left = minutes, left>0 else { return nil }
            return leave
        }
    }
    /// The buffer is a wish, the walk is not. A departure counts until the walk no longer fits.
    func reaches(_ departure:Date,at date:Date) -> Bool {
        departure > date && departure.timeIntervalSince(date) >= Double(walk)*60
    }
    /// An alert stays valid as long as its own departure is in the timetable,
    /// also on a day without service in between.
    func keeps(alarm:Date) -> Bool {
        guard let route = current,alarm.timeIntervalSinceReferenceDate.isFinite,
              [route.first,route.last].allSatisfy({$0.timeIntervalSinceReferenceDate.isFinite}),
              (0...180).contains(walk),(0...120).contains(buffer) else { return false }
        let ride = alarm.addingTimeInterval(Double(walk+buffer)*60), day = calDay(ride)
        return route.times(day).contains { CampusClock.istanbul.date(byAdding:.minute,value:$0,to:day) == ride }
    }
    func window(at date:Date) -> Window {
        guard let route = current else { return Window(state: favorite == nil ? .choose : .invalid) }
        guard [date,route.first,route.last].allSatisfy({$0.timeIntervalSinceReferenceDate.isFinite}) else {
            return Window(state:.invalid)
        }
        let cal = CampusClock.istanbul, today = calDay(date)
        let start = calDay(route.first), end = calDay(route.last)
        guard TimeZone(identifier:"Europe/Istanbul") != nil, end >= start,
              !route.name.isEmpty, !route.station.isEmpty, (0...180).contains(walk), (0...120).contains(buffer),
              (cal.dateComponents([.day],from:start,to:end).day ?? 999) <= 366 else { return Window(state:.invalid) }
        if today < start { return Window(state:.later) }
        if today > end { return Window(state:.expired) }
        let special = route.special[CampusRoute.key(today)] != nil
        // On an empty day only tomorrow's rides that require leaving before
        // midnight count. A leave time of exactly midnight belongs to tomorrow.
        let emptyToday = route.times(today).isEmpty
        let days = emptyToday ? 1...1 : 0...366
        var rides:[Date] = [], missed:Date?
        for offset in days {
            guard let day = cal.date(byAdding:.day,value:offset,to:today), day <= end else { break }
            let dep = route.times(day)
            guard dep.allSatisfy({ (0..<1440).contains($0) }) else { return Window(state:.invalid) }
            for minute in Set(dep).sorted() {
                if emptyToday && minute >= walk+buffer { break }
                guard let time = cal.date(byAdding:.minute,value:minute,to:day), time > date else { continue }
                guard reaches(time,at:date) else { missed = time; continue }
                rides.append(time)
                if rides.count == 2 { break }
            }
            if rides.count == 2 { break }
        }
        guard let firstRide = rides.first else {
            if emptyToday && missed == nil {
                return Window(state:special ? .holiday:.noService,exception:special)
            }
            return Window(state:missed == nil ? .lastPassed:.missed,missed:missed,exception:special)
        }
        let leave = firstRide.addingTimeInterval(-Double(walk+buffer)*60)
        let daysAhead = cal.dateComponents([.day],from:today,to:calDay(leave)).day ?? 0
        let delta = leave.timeIntervalSince(date)
        let state:State
        if delta < 0 { state = .reduced }
        else if delta == 0 { state = .go }
        else if daysAhead > 1 { state = .otherDay }
        else if daysAhead == 1 { state = .tomorrow }
        else { state = .waiting }
        return Window(state:state,departures:rides,leave:leave,minutes:Int(ceil(max(0,delta)/60)),missed:missed,exception:special)
    }
    private func calDay(_ date:Date) -> Date { CampusClock.istanbul.startOfDay(for:date) }
    static let exampleMoment = CampusClock.date(2026,12,28,18,5)
    static var example:Self {
        let day = CampusClock.date(2026,12,28)
        let sample = CampusRoute(id:"sample",name:"Kadıköy",station:"Kampüs",outbound:true,first:day,last:day,
                                 checked:day,byDay:[2:[1110,1170]])
        return .init(custom:[sample],favorite:sample.id)
    }
}
