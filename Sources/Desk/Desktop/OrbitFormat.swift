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
