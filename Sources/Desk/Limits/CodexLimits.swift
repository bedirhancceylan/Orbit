import Foundation

enum LimitProvider: String, CaseIterable, Identifiable {
    case codex, claude, cursor, copilot
    var id: String { rawValue }
    var name: String {
        switch self {
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .cursor: return "Cursor"
        case .copilot: return "GitHub Copilot"
        }
    }
    var dashboard: URL {
        let address: String
        switch self {
        case .codex: address = "https://chatgpt.com/codex/settings/usage"
        case .claude: address = "https://claude.ai/settings/usage"
        case .cursor: address = "https://cursor.com/dashboard/spending"
        case .copilot: address = "https://github.com/settings/copilot"
        }
        return URL(string:address)!
    }
}

extension Tile {
    var limitProvider: LimitProvider {
        get { LimitProvider(rawValue:options["limitsProvider"] ?? "") ?? .codex }
        set { options["limitsProvider"] = newValue.rawValue }
    }
}

struct LimitWindow: Equatable, Sendable {
    /// A meter that is not described by its length alone.
    enum Scope: Equatable, Sendable { case session, named(String) }
    let minutes: Int?
    let remaining: Double
    let reset: Date?
    // A partial notification must not make another period appear freshly measured.
    var measuredAt: Date? = nil
    var scope: Scope? = nil
    func expired(at now: Date) -> Bool { reset.map { $0 <= now } ?? false }
    func title(_ index: Int) -> String {
        switch scope {
        case .session: return orbitText("Oturum","Session")
        case .named(let name): return minutes == 10080 ? orbitText("\(name) · haftalık","\(name) · weekly") : name
        case nil: return Self.title(minutes:minutes,index:index)
        }
    }
    static func title(minutes:Int?,index:Int) -> String {
        guard let m = minutes else {return index == 0 ? orbitText("Ana limit","Primary") : orbitText("Ek limit","Secondary")}
        if m == 10080 { return orbitText("Haftalık","Weekly") }
        let format=OrbitFormat.current
        if m % 1440 == 0 { return format.number(Double(m/1440)) + orbitText(" günlük",m==1440 ? " day":" days") }
        if m % 60 == 0 { return format.number(Double(m/60)) + orbitText(" saatlik",m==60 ? " hour":" hours") }
        return format.number(Double(m)) + orbitText(" dakikalık",m==1 ? " minute":" minutes")
    }
}

struct LimitReading: Equatable, Sendable {
    let windows: [LimitWindow]
    let date: Date
    // Keep an explicitly reported period with no usable percentage distinct
    // from a period the provider did not report at all.
    struct Unmeasured:Equatable,Sendable {
        let index:Int
        let minutes:Int?
        let reset:Date?
    }
    var unmeasured:Unmeasured?=nil
    var firstIndex:Int=0
    /// JSON booleans also bridge to NSNumber and are never a measurement.
    static func number(_ raw:Any?) -> Double? {
        guard let value=raw as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
              value.doubleValue.isFinite else {return nil}
        return value.doubleValue
    }
    /// A card reads its clock once a second, so a reading that just arrived can lie a
    /// moment ahead of it. Much further ahead means that the clock was set back.
    static func holds(_ measured: Date, at now: Date) -> Bool { (-5..<900).contains(now.timeIntervalSince(measured)) }
    func isStale(at now: Date) -> Bool { !Self.holds(date, at: now) }

    /// Select only the Codex bucket. A missing value must never become a full allowance.
    static func parse(_ payload: [String:Any], now: Date = .now) throws -> Self {
        typealias Object = [String:Any]
        let groups = payload["rateLimitsByLimitId"] as? Object
        guard let bucket = (groups?["codex"] ?? payload["rateLimits"]) as? Object,
              (bucket["limitId"] as? String ?? "codex") == "codex" else { throw LimitFailure.unavailable }
        var windows=[LimitWindow]()
        var unmeasured:Unmeasured?
        var firstIndex=0
        for (index,key) in ["primary","secondary"].enumerated() {
            guard let raw=bucket[key] as? Object else {continue}
            func number(_ key:String) -> Double? {Self.number(raw[key])}
            let duration = number("windowDurationMins").flatMap(Int.init(exactly:)).flatMap { (1...525600).contains($0) ? $0:nil }
            let seconds = number("resetsAt")
            let reset = seconds.flatMap { (1..<253402300800).contains($0) ? Date(timeIntervalSince1970:$0) : nil }
            guard let used = number("usedPercent"), used >= 0 else {
                if duration != nil || reset != nil {
                    unmeasured=Unmeasured(index:index,minutes:duration,reset:reset)
                }
                continue
            }
            if windows.isEmpty {firstIndex=index}
            windows.append(LimitWindow(minutes:duration,remaining:max(0,100-used),reset:reset))
        }
        guard !windows.isEmpty else { throw LimitFailure.unavailable }
        return Self(windows:windows,date:now,unmeasured:unmeasured,firstIndex:firstIndex)
    }
}

/// A presentation snapshot keeps each measured window paired with its own
/// title and reset. The observation order and provider payload stay untouched.
struct LimitWindowDisplay: Identifiable, Equatable {
    let id:Int
    let label:String
    let remaining:Double?
    let renewal:String?
    var refreshing=false
    var reset:Date?=nil
    var percentage:String { Self.percentage(remaining) }

    /// The share with its direction. A bare number can be read as what is used.
    static func left(_ value:Double?)->String? {
        guard let value,value.isFinite,(0...100).contains(value) else{return nil}
        return percentage(value)+" "+leftWord
    }
    static var leftWord:String {orbitText("kaldı","left")}

    static func percentage(_ value:Double?)->String {
        guard let value,value.isFinite,(0...100).contains(value) else{return "—"}
        let format=OrbitFormat.current
        var digits=value.rounded()==value ? 0:1
        // A non-empty or partially used quota must never look empty or full.
        while digits<16 && value>0 && value<100 {
            let scale=pow(10,Double(digits))
            let rounded=(value*scale).rounded(.toNearestOrEven)
            if rounded>0 && rounded<100*scale {break}
            digits+=1
        }
        if digits == 1 && (value*10).rounded(.toNearestOrEven).truncatingRemainder(dividingBy:10)==0 {digits=0}
        return format.percent(value,digits:digits)
    }
}

extension LimitReading {
    func presentation(at now:Date,zone:TimeZone = .autoupdatingCurrent)->[LimitWindowDisplay] {
        let format=OrbitFormat.current
        func display(_ index:Int,_ label:String,_ remaining:Double?,_ reset:Date?,_ measured:Date?=nil)->LimitWindowDisplay {
            let stamp=measured ?? date
            let stale = !LimitReading.holds(stamp,at:now)
            let expired=reset.map{$0<=now} ?? false
            let renewal=expired ? orbitText("Yenileniyor","Refreshing"):reset.map {
                format.date($0,zone:zone,template:"d MMM")+" · "+format.time($0,zone:zone)
            }
            return LimitWindowDisplay(id:index,label:label,
                                      remaining:expired || stale ? nil:remaining,renewal:renewal,refreshing:expired,reset:reset)
        }
        var values=windows.enumerated().map {index,w in
            display(firstIndex+index,w.title(firstIndex+index),w.remaining,w.reset,w.measuredAt)
        }
        if let unmeasured {
            values.insert(display(unmeasured.index,LimitWindow.title(minutes:unmeasured.minutes,index:unmeasured.index),nil,unmeasured.reset),at:unmeasured.index)
        }
        // Partition only the valid, exhausted windows. Keep primary and
        // secondary order stable inside each group, even for equal dates.
        return values.filter{$0.remaining==0}+values.filter{$0.remaining != 0}
    }

    /// Redraw at a reset boundary without issuing a new provider request.
    func displayDates(from now:Date = .now)->[Date] {
        var dates=windows.compactMap(\.reset)+[date+900]
        dates += windows.compactMap(\.measuredAt).map{$0+900}
        if let reset=unmeasured?.reset {dates.append(reset)}
        return [now]+Set(dates.filter{$0>now}).sorted()
    }
}

extension LimitProvider {
    static var usageAction:String {orbitText("Kullanımı aç","View usage")}
    static var installAction:String {orbitText("Aracı indir","Get the tool")}
    /// Where a missing or old tool is installed. Codex keeps its usage page.
    var helpPage:URL {self == .claude ? URL(string:"https://code.claude.com/docs/en/setup")!:dashboard}
    var helpAction:String {self == .claude ? Self.installAction:Self.usageAction}
    /// Claude signs in inside Claude Code itself, so name that program.
    var signIn:String {
        self == .claude ? orbitText("Claude Code ile giriş yap","Sign in with Claude Code"):orbitText("ChatGPT ile giriş yap","Sign in with ChatGPT")
    }
    var signOut:String {
        self == .claude ? orbitText("Orbit’teki Claude oturumunu kapat","Sign out of Claude in Orbit"):orbitText("Orbit’teki Codex oturumunu kapat","Sign out of Codex in Orbit")
    }
    var signOutQuestion:String {
        self == .claude ? orbitText("Claude oturumu kapatılsın mı?","Sign out of Claude?"):orbitText("Codex oturumu kapatılsın mı?","Sign out of Codex?")
    }
    var signOutNote:String {
        self == .claude ? orbitText("Bu Mac’teki tüm Orbit kartları bağlantıyı kesecek. Kendi Claude Code oturumun açık kalır.","Disconnect all Orbit widgets on this Mac. Your own Claude Code stays signed in.")
            :orbitText("Bu Mac’teki tüm Orbit kartları bağlantıyı kesecek. Editöründeki oturum açık kalır.","Disconnect all Orbit widgets on this Mac. Your editor stays signed in.")
    }
}
extension LimitFailure {
    var needsTool:Bool {self == .missingCLI || self == .outdatedCLI}
}

enum LimitFailure: Error, Equatable {
    case missingCLI, outdatedCLI, signedOut, unsupported, unavailable, service, timeout, browser, storage
    case missingKeychain, keychain
    var involvesKeychain:Bool {self == .missingKeychain || self == .keychain}
    /// The provider can return a string, an RPC error or a nested failure.
    /// Classify only, never retain, present or log the provider's payload.
    static func classify(_ error:Any?,fallback:Self) -> Self {
        func inspect(_ value:Any?,depth:Int) -> Self? {
            if let text=value as? String {
                let detail=text.prefix(4096).lowercased()
                if detail.contains("default keychain") || detail.contains("errsecnodefaultkeychain") ||
                    detail.contains("-25307") {return .missingKeychain}
                if detail.contains("keyring") || detail.contains("keychain") ||
                    detail.contains("persist_failed") || detail.contains("failed to persist oauth") {return .keychain}
                if ["invalid_grant","token_expired","invalid_token","not_authenticated","unauthorized",
                    "not authenticated","authentication required","login required","refresh_token_expired"].contains(where:detail.contains) {return .signedOut}
            } else if value as? Int == 401 {return .signedOut}
            else if value as? Int == -25307 {return .missingKeychain}
            else if depth<3,let info=value as? [String:Any] {
                var match:Self?
                for key in ["message","error","code","data","detail","reason","additionalDetails"] {
                    if let found=inspect(info[key],depth:depth+1) {
                        if found == .missingKeychain {return found}
                        match=found
                    }
                }
                return match
            }
            return nil
        }
        return inspect(error,depth:0) ?? fallback
    }
    func message(for provider:LimitProvider) -> String {
        guard provider == .claude else {return message}
        switch self {
        case .missingCLI: return orbitText("İmzalı Claude Code bulunamadı. Kurduktan sonra tekrar dene.","Signed Claude Code not found. Install it, then try again.")
        case .outdatedCLI: return orbitText("Claude Code sürümün eski. Güncelledikten sonra tekrar dene.","Your Claude Code is out of date. Update it, then try again.")
        case .signedOut: return orbitText("Claude oturumu kapalı veya süresi doldu. Tekrar giriş yap.","Your Claude session ended. Sign in again to see your limits.")
        case .unsupported: return orbitText("Bu oturumda Claude aboneliği yok. Pro veya Max hesabınla giriş yap.","This session has no Claude subscription. Sign in with your Pro or Max account.")
        case .unavailable: return orbitText("Claude bu hesap için limit bildirmedi.","Claude did not return limits for this account.")
        case .service: return orbitText("Claude limitleri alınamadı. Orbit kendiliğinden yeniden deneyecek.","Could not get your Claude limits. Orbit will try again.")
        default: return message
        }
    }
    var message: String {
        switch self {
        case .missingCLI: return orbitText("İmzalı Codex aracı bulunamadı. Limitlerini tarayıcıda görebilirsin.","Signed Codex tool not found. View your limits in the browser.")
        case .outdatedCLI: return orbitText("Aracın sürümü eski. Güncelledikten sonra tekrar dene.","The tool is out of date. Update it, then try again.")
        case .signedOut: return orbitText("Oturum kapalı. Tekrar giriş yap.","Sign in again to see your limits.")
        case .unsupported: return orbitText("Bu oturum ChatGPT limitlerini desteklemiyor.","This session does not support ChatGPT limits.")
        case .unavailable: return orbitText("Codex bu hesap için limit bildirmedi.","Codex did not return limits for this account.")
        case .service: return orbitText("Codex’e bağlanılamadı. Bağlantını kontrol edip tekrar dene.","Could not reach Codex. Check your connection and try again.")
        case .timeout: return orbitText("İstek zaman aşımına uğradı. Tekrar dene.","Request timed out. Try again.")
        case .browser: return orbitText("Giriş sayfası açılamadı. Tarayıcını kontrol et.","Could not open sign-in. Check your browser.")
        case .storage: return orbitText("Orbit’in yerel oturum alanı açılamadı.","Could not open local session storage.")
        case .missingKeychain: return orbitText("Anahtar Zinciri Erişimi’nde oturum açma zincirinin varlığını kontrol edip tekrar dene.","Check for your login keychain in Keychain Access, then try again.")
        case .keychain: return orbitText("Anahtar Zinciri Erişimi’nde oturum açma zincirinin kilidini kontrol edip tekrar dene.","Check that your login keychain is unlocked in Keychain Access, then try again.")
        }
    }
}

/// Stdio protocol. Never request access tokens, chat data, usage logs or an inference.
struct LimitsRPC {
    enum Action { case connect, refresh, logout }
    typealias Object = [String:Any]
    let action: Action
    private(set) var nextID = 0
    private(set) var loginID: String?
    private(set) var retryDelay:TimeInterval?
    private(set) var finished = false
    private(set) var authenticated = false
    private(set) var reading: LimitReading?
    init(_ action:Action) {self.action=action}
    var hello: Object {["method":"initialize","id":0,"params":["clientInfo":["name":"orbit","title":"Orbit","version":"4.1.0"]]]}
    enum Step { case send([Object]), browse(URL), wait, end }
    private mutating func request(_ method:String,_ params:Object = [:]) -> Object {
        nextID += 1
        var message:Object=["method":method,"id":nextID]
        if !params.isEmpty {message["params"]=params}
        return message
    }
    static func loginURL(_ raw:String) -> URL? {
        guard let u=URL(string:raw),u.scheme=="https",u.user==nil,u.password==nil,
              u.port==nil,let host=u.host?.lowercased(),
              ["auth.openai.com","auth0.openai.com","chatgpt.com","auth.chatgpt.com"].contains(host) else{return nil}
        return u
    }
    mutating func refreshRequest() -> Object {
        precondition(authenticated && finished)
        finished=false
        return request("account/rateLimits/read")
    }
    mutating func receive(_ message:Object) throws -> Step {
        guard !finished else {return .end}
        if message["method"] != nil {
            guard message["method"] as? String == "account/login/completed",
                  let loginID,let params=message["params"] as? Object,
                  params["loginId"] as? String == loginID else {return .wait}
            self.loginID=nil
            guard params["success"] as? Bool == true else {
                throw LimitFailure.classify(params["error"],fallback:.signedOut)
            }
            authenticated=true
            return .send([request("account/rateLimits/read")])
        }
        guard let id=message["id"] as? Int,id==nextID,loginID==nil else {return .wait}
        guard let result=message["result"] as? Object,message["error"]==nil else {
            retryDelay=LimitSync.retryDelay(message["error"])
            throw LimitFailure.classify(message["error"],fallback:.service)
        }
        switch id {
        case 0:
            let ready:Object=["method":"initialized","params":Object()]
            let call=action == .logout ? request("account/logout") : request("account/read",["refreshToken":false])
            return .send([ready,call])
        case 1 where action == .logout:
            finished=true
            return .end
        case 1:
            if let account=result["account"] as? Object {
                guard account["type"] as? String == "chatgpt" else {throw LimitFailure.unsupported}
                authenticated=true
                return .send([request("account/rateLimits/read")])
            }
            guard result["account"] is NSNull,action == .connect else {throw LimitFailure.signedOut}
            return .send([request("account/login/start",["type":"chatgpt"])])
        case 2 where !authenticated && action == .connect:
            guard let token=result["loginId"] as? String,!token.isEmpty,
                  let raw=result["authUrl"] as? String,let url=Self.loginURL(raw) else {throw LimitFailure.browser}
            loginID=token
            return .browse(url)
        default:
            guard authenticated else {throw LimitFailure.service}
            reading=try LimitReading.parse(result)
            finished=true
            return .end
        }
    }
}
