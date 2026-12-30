import Foundation

/// The structured `/usage` report of an unmodified Claude Code. The command
/// is answered locally from the plan's usage rows and never reaches a model.
/// Its text twin can repeat an old snapshot, so only `usage_report` is read.
/// https://code.claude.com/docs/en/agent-sdk/typescript#sdkusagereport
enum ClaudeReport {
    typealias Object=[String:Any]
    /// The first release that attaches the structured report.
    static let minimumVersion=[2,1,273]

    enum Outcome:Equatable {
        case reading(LimitReading)
        case noMeters   // A reply that lists no usable meter for this plan.
        case failed     // The current rows could not be fetched.
        case absent     // No subscription in this session.
    }
    enum Account:Equatable {case signedOut,subscription,other}

    static func parse(_ output:Data,now:Date = .now)->Outcome {
        for line in output.split(separator:10) {
            guard let packet=try? JSONSerialization.jsonObject(with:Data(line)) as? Object,
                  packet["type"] as? String=="assistant",let report=packet["usage_report"] as? Object else {continue}
            guard let plan=report["rate_limits"] as? Object,let rows=plan["limits"] as? [Object] else {return .failed}
            let windows=rows.enumerated().compactMap {index,row in window(row).map{(index:index,value:$0)}}
                .sorted {rank($0.value)==rank($1.value) ? $0.index<$1.index:rank($0.value)<rank($1.value)}
                .map(\.value)
            return windows.isEmpty ? .noMeters:.reading(LimitReading(windows:windows,date:now))
        }
        return .absent
    }

    /// Classify a row on its kind. A missing or malformed percentage is
    /// dropped and can never be shown as a full or an empty allowance.
    private static func window(_ row:Object)->LimitWindow? {
        guard let kind=row["kind"] as? String,let used=LimitReading.number(row["percent"]),used>=0 else {return nil}
        let scope=row["scope"] as? Object
        let detail=(scope?["model"] as? Object ?? scope?["surface"] as? Object)?["display_name"] as? String
        let name=detail.flatMap(label)
        let left=max(0,100-used),reset=date(row["resets_at"])
        switch kind {
        case "session":return LimitWindow(minutes:nil,remaining:left,reset:reset,scope:.session)
        case "weekly_all":return LimitWindow(minutes:10080,remaining:left,reset:reset)
        default:
            guard let name else {return nil}
            return LimitWindow(minutes:row["group"] as? String=="weekly" ? 10080:nil,remaining:left,reset:reset,scope:.named(name))
        }
    }
    private static func rank(_ window:LimitWindow)->Int {
        switch window.scope {
        case .session:return 0
        case nil:return 1
        case .named:return 2
        }
    }
    private static func label(_ raw:String)->String? {
        let clean=String(String.UnicodeScalarView(raw.unicodeScalars.filter{!CharacterSet.controlCharacters.contains($0)}))
            .trimmingCharacters(in:.whitespacesAndNewlines)
        return clean.isEmpty ? nil:String(clean.prefix(24))
    }
    /// The server writes microseconds, which ISO8601DateFormatter can reject.
    static func date(_ raw:Any?)->Date? {
        guard let text=raw as? String,text.utf8.count<=40 else {return nil}
        let whole=text.replacingOccurrences(of:#"\.[0-9]+"#,with:"",options:.regularExpression)
        guard let value=ISO8601DateFormatter().date(from:whole),
              (1..<253_402_300_800).contains(value.timeIntervalSince1970) else {return nil}
        return value
    }

    /// `claude auth status --json`. Never keep the account's name or address.
    static func account(_ output:Data)->Account? {
        guard let status=try? JSONSerialization.jsonObject(with:output) as? Object,
              let signedIn=status["loggedIn"] as? Bool else {return nil}
        if !signedIn {return .signedOut}
        return status["authMethod"] as? String=="claude.ai" ? .subscription:.other
    }

    static func supported(_ output:Data)->Bool {
        let first=String(decoding:output.prefix(64),as:UTF8.self).split(whereSeparator:\.isWhitespace).first ?? ""
        let parts=first.split(separator:".",omittingEmptySubsequences:false).map{Int($0)}
        guard parts.count==3,let major=parts[0],let minor=parts[1],let patch=parts[2] else {return false}
        return !([major,minor,patch].lexicographicallyPrecedes(minimumVersion))
    }
}
