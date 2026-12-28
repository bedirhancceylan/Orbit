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
    let minutes: Int?
    let remaining: Double
    let reset: Date?
    func expired(at now: Date) -> Bool { reset.map { $0 <= now } ?? false }
    func title(_ index: Int) -> String {
        guard let m = minutes else {return index == 0 ? orbitText("Ana limit","Primary") : orbitText("Ek limit","Secondary")}
        if m == 10080 { return orbitText("Haftalık","Weekly") }
        if m % 1440 == 0 { return String(m/1440) + orbitText(" günlük"," days") }
        if m % 60 == 0 { return String(m/60) + orbitText(" saatlik"," hours") }
        return String(m) + orbitText(" dakikalık"," minutes")
    }
}

struct LimitReading: Equatable, Sendable {
    let windows: [LimitWindow]
    let date: Date
    func isStale(at now: Date) -> Bool { now < date || now.timeIntervalSince(date) >= 900 }

    /// Select only the Codex bucket. A missing value must never become a full allowance.
    static func parse(_ payload: [String:Any], now: Date = .now) throws -> Self {
        typealias Object = [String:Any]
        let groups = payload["rateLimitsByLimitId"] as? Object
        guard let bucket = (groups?["codex"] ?? payload["rateLimits"]) as? Object,
              (bucket["limitId"] as? String ?? "codex") == "codex" else { throw LimitFailure.unavailable }
        let windows = ["primary","secondary"].compactMap { key -> LimitWindow? in
            guard let raw = bucket[key] as? Object,
                  let used = raw["usedPercent"] as? NSNumber, CFGetTypeID(used) != CFBooleanGetTypeID(),
                  used.doubleValue.isFinite, used.doubleValue >= 0 else { return nil }
            let duration = raw["windowDurationMins"] as? Int
            let seconds = raw["resetsAt"] as? Double
            let reset = seconds.flatMap { (1..<253402300800).contains($0) ? Date(timeIntervalSince1970:$0) : nil }
            return LimitWindow(minutes:duration.flatMap { (1...525600).contains($0) ? $0:nil },
                               remaining:max(0,100-used.doubleValue),reset:reset)
        }
        guard !windows.isEmpty else { throw LimitFailure.unavailable }
        return Self(windows:windows,date:now)
    }
}

enum LimitFailure: Error, Equatable {
    case missingCLI, signedOut, unsupported, unavailable, service, timeout, browser, storage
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
            } else if value as? Int == -25307 {return .missingKeychain}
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
    var message: String {
        switch self {
        case .missingCLI: return orbitText("İmzalı Codex aracı bulunamadı. Limitlerini tarayıcıda görebilirsin.","Signed Codex tool not found. View your limits in the browser.")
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
