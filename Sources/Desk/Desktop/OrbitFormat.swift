import Foundation
import Observation

enum OrbitLanguageChoice:String,CaseIterable,Codable,Identifiable {
    case system, turkish, english
    var id:Self { self }
    var name:String {
        switch self {
        case .system:
            let resolved=OrbitFormat(choice:.system).english ? "English":"Türkçe"
            return orbitText("Sistem","System")+" (\(resolved))"
        case .turkish:return "Türkçe"
        case .english:return "English"
        }
    }
}

/// A snapshot for displaying values. Capture one at the start of numeric
/// input. Never use display strings as identifiers or wire-format data.
struct OrbitFormat:Equatable,Sendable {
    let choice:OrbitLanguageChoice
    let english:Bool
    let locale:Locale
    let numberLocale:Locale
    let firstWeekday:Int
    let twelveHour:Bool

    private static let englishFormats=Set(Locale.availableIdentifiers.filter{$0.hasPrefix("en_")})
    static var current:Self {OrbitLanguage.snapshot}
    init(choice:OrbitLanguageChoice,languages:[String]=Locale.preferredLanguages,
         region:Locale = .current,displayLanguage:String?=nil) {
        self.choice=choice
        let list=languages.isEmpty ? [displayLanguage ?? region.identifier]:languages
        let supported=list.lazy.compactMap { id -> String? in
            let family=Locale(identifier:id).language.languageCode?.identifier
            return family=="tr" || family=="en" ? family:nil
        }.first
        let isEnglish=choice == .english || (choice == .system && supported != "tr")
        english=isEnglish
        // A region by itself must never select the interface language.
        // macOS combines display language and region (e.g. en_TR).
        // A supported English format must itself use the English decimal
        // separator. Keep the regional calendar and hour cycle if it does.
        let englishRegion=region.region.flatMap { code -> Locale? in
            let id="en_"+code.identifier
            guard Self.englishFormats.contains(id) else {return nil}
            let candidate=Locale(identifier:id)
            return candidate.decimalSeparator=="." ? candidate:nil
        }
        locale=isEnglish ? (englishRegion ?? Locale(identifier:"en_US")):Locale(identifier:"tr_TR")
        numberLocale=choice == .system ? region:locale
        var calendar=Calendar(identifier:.gregorian)
        calendar.locale=numberLocale
        firstWeekday=calendar.firstWeekday
        switch numberLocale.hourCycle {
        case .zeroToEleven,.oneToTwelve:twelveHour=true
        default:twelveHour=false
        }
    }

    func usesTwelveHour(_ override:String?)->Bool {
        switch override {
        case "1":return true
        case "0":return false
        default:return twelveHour
        }
    }

    func time(_ date:Date,zone:TimeZone = .autoupdatingCurrent,twelveHour:Bool?=nil,seconds:Bool=false)->String {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        let parts=calendar.dateComponents([.hour,.minute,.second],from:date)
        let h=parts.hour ?? 0
        let twelve=twelveHour ?? self.twelveHour
        let hour=twelve ? String((h+11)%12+1):String(format:"%02d",h)
        let minute=String(format:":%02d",parts.minute ?? 0)
        let second=seconds ? String(format:":%02d",parts.second ?? 0):""
        let value=hour+minute+second
        guard twelve else {return value}
        if english {return value+(h<12 ? " AM":" PM")}
        return (h<12 ? "ÖÖ ":"ÖS ")+value
    }

    /// Two times share one AM, PM, ÖÖ or ÖS while they stand in the same half of a day.
    func range(_ start:Date,_ end:Date,zone:TimeZone = .autoupdatingCurrent,twelveHour:Bool?=nil)->String {
        var a=time(start,zone:zone,twelveHour:twelveHour),b=time(end,zone:zone,twelveHour:twelveHour)
        if abs(end.timeIntervalSince(start))<12*3600 {
            if a.suffix(3)==b.suffix(3),[" AM"," PM"].contains(a.suffix(3)) {a.removeLast(3)}
            if a.prefix(3)==b.prefix(3),["ÖÖ ","ÖS "].contains(a.prefix(3)) {b.removeFirst(3)}
        }
        return a+" – "+b
    }

    /// 14:30’a kadar, 14:46’ya kadar, Until 2:30 PM.
    func until(_ date:Date,zone:TimeZone = .autoupdatingCurrent,twelveHour:Bool?=nil)->String {
        let value=time(date,zone:zone,twelveHour:twelveHour)
        return english ? "Until "+value:value+"’"+ending(date,zone:zone,twelveHour:twelveHour).to+" kadar"
    }
    /// 14:30’da boş, 14:44’te boş, Free at 2:30 PM.
    func free(_ date:Date,zone:TimeZone = .autoupdatingCurrent,twelveHour:Bool?=nil)->String {
        let value=time(date,zone:zone,twelveHour:twelveHour)
        return english ? "Free at "+value:value+"’"+ending(date,zone:zone,twelveHour:twelveHour).at+" boş"
    }
    /// A Turkish ending follows the number that is spoken last.
    private func ending(_ date:Date,zone:TimeZone,twelveHour:Bool?)->(to:String,at:String) {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        let parts=calendar.dateComponents([.hour,.minute],from:date),h=parts.hour ?? 0,m=parts.minute ?? 0
        let spoken=m>0 ? m:twelveHour ?? self.twelveHour ? (h+11)%12+1:h
        // sıfır, bir, iki … dokuz and sıfır, on, yirmi, otuz, kırk, elli
        let ones=[("a","da"),("e","de"),("ye","de"),("e","te"),("e","te"),("e","te"),("ya","da"),("ye","de"),("e","de"),("a","da")]
        let tens=[("a","da"),("a","da"),("ye","de"),("a","da"),("a","ta"),("ye","de")]
        return spoken%10>0 ? ones[spoken%10]:tens[spoken/10]
    }

    func date(_ date:Date,zone:TimeZone = .autoupdatingCurrent,template:String="EEEE d MMMM")->String {
        // Date order follows regional preferences. Month and weekday names
        // always come from the resolved interface language.
        let fields=template.filter{!$0.isWhitespace}
        let pattern=DateFormatter.dateFormat(fromTemplate:fields,options:0,locale:numberLocale) ?? fields
        let formatter=DateFormatter()
        formatter.locale=locale
        formatter.calendar=Calendar(identifier:.gregorian)
        formatter.timeZone=zone
        formatter.dateFormat=pattern
        return formatter.string(from:date)
    }

    func number(_ value:Double,digits:Int=0,grouping:Bool=false)->String {
        guard value.isFinite else{return "—"}
        return value.formatted(.number.locale(numberLocale)
            .grouping(grouping ? .automatic:.never)
            .precision(.fractionLength(min(16,max(digits,0)))))
    }

    /// Input is a percentage, e.g. 75 denotes three quarters.
    func percent(_ value:Double,digits:Int=0)->String {
        guard value.isFinite else{return "—"}
        let result=number(value,digits:digits)
        return english ? result+"%":"%"+result
    }
    func minutes(_ count:Int)->String {String(count)+(english ? " min":" dk")}
    func duration(minutes count:Int)->String {
        let hours=count/60,rest=count%60
        if hours==0 {return minutes(rest)}
        if rest==0 {return String(hours)+(english ? " h":" saat")}
        return String(hours)+(english ? " h ":" sa ")+minutes(rest)
    }
}

/// All SwiftUI views reading orbitText or a display format observe the same
/// invalidation. A language change must never replace the view's identity.
enum OrbitLanguage {
    private final class State:Observable,@unchecked Sendable {
        private let observers=ObservationRegistrar()
        private let lock=NSLock()
        private var value=OrbitFormat(choice:.turkish)
        var snapshot:OrbitFormat {
            get {
                observers.access(self,keyPath:\.snapshot)
                return lock.withLock {value}
            }
            set {
                guard lock.withLock({value != newValue}) else{return}
                observers.withMutation(of:self,keyPath:\.snapshot) {
                    lock.withLock {value=newValue}
                }
            }
        }
    }
    private static let state=State()
    static var snapshot:OrbitFormat {
        get {state.snapshot}
        set {state.snapshot=newValue}
    }
    static var english:Bool {
        get {snapshot.english}
        set {snapshot=OrbitFormat(choice:newValue ? .english:.turkish)}
    }
    #if ORBIT_INK_QA
    static var reviewingShell=false
    static var reviewText:((String)->String)?
    #endif
}

func orbitText(_ tr:String,_ en:String)->String {
    let text=OrbitLanguage.english ? en:tr
    #if ORBIT_INK_QA
    if let transform=OrbitLanguage.reviewText {return transform(text)}
    #endif
    return text
}
