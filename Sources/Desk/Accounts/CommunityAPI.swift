import Foundation
import AuthenticationServices
import CryptoKit
import Security

enum FriendState:String, Codable {
    case idle, study, away, rest = "break"
    var label:String {
        switch self {
        case .idle: return orbitText("Çevrimiçi","Online")
        case .study: return orbitText("Çalışıyor","Studying")
        case .rest: return orbitText("Molada","On a break")
        case .away: return orbitText("Dışarıda","Away")
        }
    }
    init(_ light:FocusStore.StudyLight) {
        switch light {case .work:self = .study;case .rest:self = .rest;case .idle:self = .idle}
    }
    static func duration(_ total:Int)->String {
        let safe=min(90000,max(0,total))
        let format=OrbitFormat.current
        if safe<60 {return format.number(Double(safe))+" "+orbitText("sn","s")}
        return format.duration(minutes:safe/60)
    }
}
struct CommunityProfile:Decodable,Equatable {
    let name,code,email:String
    let sharing:Bool
    var readableCode:String {Self.display(code)}
    static func display(_ code:String) -> String {
        stride(from:0,to:code.count,by:4).map{String(code.dropFirst($0).prefix(4))}.joined(separator:"-")
    }
    static func canonicalCode(_ raw:String, length:Int=12) -> String? {
        guard raw.utf8.count<=160,raw.unicodeScalars.allSatisfy({$0.isASCII}) else{return nil}
        let clean=raw.filter{!$0.isWhitespace && $0 != "-"}.uppercased()
        guard clean.utf8.count==length,clean.allSatisfy({$0.isHexDigit}) else{return nil}
        return clean
    }
    static func name(first:String,last:String) -> String? {
        let parts=[first,last].map{$0.trimmingCharacters(in:.whitespacesAndNewlines).precomposedStringWithCanonicalMapping}
        let name=parts.joined(separator:" ")
        guard !parts.contains(""),name.utf16.count<=48,
              name.rangeOfCharacter(from:CharacterSet.controlCharacters.union(.newlines))==nil else{return nil}
        return name
    }
}
struct StudyPeer:Decodable,Equatable,Identifiable {
    enum Relation:String,Decodable {case sent,received,friend}
    var id:String {code}
    let code,name:String
    let relation:Relation
    var state:FriendState
    var seconds:Int?
}

/// Only the server's public options response can enable an authentication
/// method. An unknown version or an omitted method never grants access.
struct CommunityMethods:Equatable {
    let email:Bool
    let google:Bool
    let invitation:Bool
    init(_ response:CommunityResponse) throws {
        guard response.version==1,response.error==nil else {throw CommunityIssue("server")}
        invitation=response.inviteEnabled==true
        email=response.emailEnabled==true || invitation
        google=response.googleEnabled==true
        guard !invitation || (!google && response.emailEnabled != true) else{throw CommunityIssue("server")}
        guard email || google else {throw CommunityIssue("methods")}
    }
    func allows(_ method:String) -> Bool {
        switch method {
        case "google": return google
        case "login","signup","reset": return email
        default: return false
        }
    }
}

struct CommunityResponse:Decodable {
    var me:CommunityProfile?
    var friends:[StudyPeer]?
    var token:String?
    var cursor:String?
    var url:String?
    var challenge:String?
    var ok:Bool?
    var version:Int?
    var emailEnabled:Bool?
    var googleEnabled:Bool?
    var inviteEnabled:Bool?
    var error:String?
    static func validToken(_ value:String)->Bool {
        value.utf8.count==43 && value.utf8.allSatisfy { b in
            (65...90).contains(b) || (97...122).contains(b) || (48...57).contains(b) || b==45 || b==95
        }
    }
    private func valid(_ name:String,_ code:String)->Bool {
        guard (1...48).contains(name.utf16.count),name==name.trimmingCharacters(in:.whitespacesAndNewlines),
              name.rangeOfCharacter(from:CharacterSet.controlCharacters.union(.newlines))==nil else{return false}
        return code.utf8.count==12 && code.utf8.allSatisfy{(48...57).contains($0) || (65...70).contains($0)}
    }
    var validView:Bool {
        guard let me,valid(me.name,me.code),me.email.utf8.count<=254,let friends,friends.count<=150,let cursor,Self.validToken(cursor) else{return false}
        var codes:Set<String>=[me.code]
        return friends.allSatisfy { p in
            codes.insert(p.id).inserted && valid(p.name,p.id) &&
            (p.relation == .friend || p.state == .away) && (p.state == .away ? p.seconds==nil:(0...90000).contains(p.seconds ?? -1))
        }
    }
}
struct CommunityIssue:LocalizedError {
    let code:String
    init(_ code:String){self.code=code}
    var errorDescription:String? {
        switch code {
        case "email":return orbitText("Geçerli bir e-posta adresi gir.","Enter a valid email address.")
        case "login":return orbitText("E-posta veya parola doğru değil.","Check your email and password.")
        case "methods":return orbitText("Bu sunucuda kullanılabilir bir giriş yöntemi yok.","No sign-in methods are available on this server.")
        case "mail":return orbitText("Doğrulama e-postası gönderilemiyor. Sunucunun e-posta ayarını kontrol et.","Verification email is unavailable. Check server mail settings.")
        case "google":return orbitText("Google oturumu açılamadı. Sunucu yapılandırmasını kontrol et veya yeniden dene.","Google sign-in unavailable. Check server configuration or try again.")
        case "session":return orbitText("Oturumun sona erdi. Tekrar giriş yap.","Your session expired. Sign in again.")
        case "code":return orbitText("Kod geçersiz veya süresi doldu. En son kodu kullan.","Invalid or expired code. Use the latest code.")
        case "name":return orbitText("Adını ve soyadını gir. Toplam uzunluk 48 karakteri geçmemeli.","Enter your first and last names, up to 48 characters in total.")
        case "invite":return orbitText("Kod geçersiz veya süresi dolmuş. Sunucu sahibinden bu e-posta adresi için yeni kod iste.","Invalid or expired code. Ask the server owner for a new code for this email.")
        case "password":return orbitText("En az 15 karakterlik bir parola seç.","Choose a password with at least 15 characters.")
        case "mismatch":return orbitText("Parolalar aynı değil.","Passwords do not match.")
        case "friend":return orbitText("Arkadaş kodunu ve istek durumunu kontrol et.","Check the friend code and request status.")
        case "duplicate":return orbitText("Bu istek zaten var veya arkadaş sınırına ulaşıldı.","Request exists or friend limit reached.")
        case "use_login":return orbitText("Bu adres kayıtlı. İlk kayıt yöntemini kullan.","Email already registered. Use your original sign-in method.")
        case "limit","busy":return orbitText("Çok fazla deneme. Biraz sonra tekrar dene.","Too many attempts. Please try again later.")
        case "locked":return orbitText("Yeni sürüm kayıtlı oturumu açamadı. Bir kez daha giriş yap.","The new version can’t open the saved session. Sign in once more.")
        case "vault":return orbitText("Keychain oturumu kaydedemedi. Yeniden açınca tekrar giriş yap.","Keychain unavailable. Sign in again on next launch.")
        case "disabled":return orbitText("Paylaşım durdu. Yeniden açabilirsin.","Sharing stopped. Turn it on again if needed.")
        default:return orbitText("Orbit sunucusuna bağlanılamadı. Adresi veya bağlantını kontrol et.","Cannot connect to the Orbit service. Check your connection and server address.")
        }
    }
}

// This session is completely separate from public widget feeds. Never forward
// Authorization, passwords, or verification codes to redirect destinations.
private final class CommunityTransport:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){completionHandler(nil)}
}
final class CommunityAPI {
    let base:URL
    let client:URLSession
    static func origin(_ input:String)->URL? {
        let text=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.contains("\\"),!text.contains("%"),let c=URLComponents(string:text),
              c.scheme=="https",let host=c.host,!host.isEmpty,c.user==nil,c.password==nil,
              c.query==nil,c.fragment==nil,c.path=="" || c.path=="/",(1...65535).contains(c.port ?? 443)
        else{return nil}
        var cleaned=c;cleaned.path=""
        return cleaned.url
    }
    init(base:URL,configuration:URLSessionConfiguration = .ephemeral) {
        self.base=base
        configuration.urlCache=nil;configuration.urlCredentialStorage=nil;configuration.httpCookieStorage=nil
        configuration.httpShouldSetCookies=false;configuration.waitsForConnectivity=false
        client=URLSession(configuration:configuration,delegate:CommunityTransport(),delegateQueue:nil)
    }
    deinit {client.invalidateAndCancel()}
    func post(_ path:String,_ data:[String:Any]=[:],token:String?=nil) async throws -> CommunityResponse {
        var request=URLRequest(url:base.appendingPathComponent("v1/"+path),cachePolicy:.reloadIgnoringLocalCacheData,
                               timeoutInterval:path=="view" ? 32:22)
        request.httpMethod="POST"
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        if let token {request.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")}
        request.httpBody=try JSONSerialization.data(withJSONObject:data)
        let (stream,response)=try await client.bytes(for:request)
        guard let http=response as? HTTPURLResponse,response.mimeType=="application/json",
              response.expectedContentLength<=131072 else{throw CommunityIssue("server")}
        var body=Data()
        for try await byte in stream {
            guard body.count<131072 else {throw CommunityIssue("server")}
            body.append(byte)
        }
        let dto=try JSONDecoder().decode(CommunityResponse.self,from:body)
        guard http.statusCode==200,dto.error==nil else {throw CommunityIssue(dto.error ?? "server")}
        return dto
    }
    static func presence(_ state:FriendState,seconds:Int,enable:Bool=false)->[String:Any] {
        if state == .away {return ["state":"away"]}
        return ["state":state.rawValue,"seconds":max(0,min(90000,seconds)),"enable":enable]
    }
}
/// macOS ties an item to the exact build that saved it and asks for the Mac
/// password when another build reads it. Orbit never opens that window by
/// itself. An item it can not read quietly counts as signed out.
enum OrbitSessionVault {
    enum Answer:Equatable {case found(String),locked,missing}
    private static let gate=NSLock()
    private static func quietly<T>(_ work:()->T)->T {
        gate.lock();defer{gate.unlock()}
        var before=DarwinBoolean(true)
        SecKeychainGetUserInteractionAllowed(&before)
        SecKeychainSetUserInteractionAllowed(false)
        defer{SecKeychainSetUserInteractionAllowed(before.boolValue)}
        return work()
    }
    private static func key(_ origin:URL)->[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"local.kiyi.desktop.OrbitSession",
         kSecAttrAccount as String:origin.absoluteString,kSecAttrSynchronizable as String:false]
    }
    static func fetch(_ origin:URL)->Answer {
        var q=key(origin);q[kSecReturnData as String]=true
        var value:CFTypeRef?
        let status=quietly{SecItemCopyMatching(q as CFDictionary,&value)}
        if status==errSecItemNotFound {return .missing}
        guard status==errSecSuccess,let bytes=value as? Data,let text=String(data:bytes,encoding:.utf8),!text.isEmpty else{return .locked}
        return .found(text)
    }
    static func put(_ token:String,for origin:URL)->Bool {
        let attributes=[kSecValueData as String:Data(token.utf8),kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String:Any]
        // Any build can change an item, but only the build that made it can
        // read it. Replace the item, so that it belongs to this build.
        let saved=quietly {
            erase(origin)
            return SecItemAdd(key(origin).merging(attributes){_,new in new} as CFDictionary,nil)==errSecSuccess
        }
        return saved && fetch(origin) == .found(token)
    }
    static func remove(_ origin:URL) {quietly{erase(origin)}}
    /// SecItemDelete refuses an item of another build and would leave the
    /// session behind. The item itself can always be deleted.
    private static func erase(_ origin:URL) {
        var q=key(origin);q[kSecReturnRef as String]=true
        var found:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&found)==errSecSuccess,let found else{return}
        SecKeychainItemDelete(found as! SecKeychainItem)
    }
}

@MainActor final class GoogleWindow:NSObject,ASWebAuthenticationPresentationContextProviding {
    private var session:ASWebAuthenticationSession?
    func presentationAnchor(for session:ASWebAuthenticationSession)->ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.mainWindow ?? ASPresentationAnchor()
    }
    func cancel(){session?.cancel();session=nil}
    static func validatedURL(_ value:String)->URL? {
        guard let url=URL(string:value),url.scheme=="https",url.host=="accounts.google.com",
              url.user==nil,url.password==nil,url.port==nil,url.fragment==nil,url.path=="/o/oauth2/v2/auth" else{return nil}
        return url
    }
    nonisolated static func ticket(_ callback:URL?)->String? {
        guard let callback,callback.scheme=="orbitstudy",callback.host=="auth",callback.user==nil,callback.password==nil,callback.port==nil,callback.fragment==nil,
              let parts=URLComponents(url:callback,resolvingAgainstBaseURL:false),
              parts.percentEncodedPath=="/complete",parts.queryItems?.count==1,
              let ticket=parts.queryItems?.first(where:{$0.name=="ticket"})?.value,CommunityResponse.validToken(ticket) else{return nil}
        return ticket
    }
    func authenticate(_ api:CommunityAPI) async throws -> CommunityResponse {
        var bytes=[UInt8](repeating:0,count:32)
        guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes)==errSecSuccess else{throw CommunityIssue("google")}
        let verifier=Data(bytes).base64EncodedString()
        let proof=SHA256.hash(data:Data(verifier.utf8)).map{String(format:"%02x",$0)}.joined()
        let begin=try await api.post("google/start",["challenge":proof])
        try Task.checkCancellation()
        guard let url=Self.validatedURL(begin.url ?? "") else {throw CommunityIssue("google")}
        let ticket:String=try await withCheckedThrowingContinuation{continuation in
            let auth=ASWebAuthenticationSession(url:url,callbackURLScheme:"orbitstudy"){url,error in
                guard let ticket=Self.ticket(url) else{
                    if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin || url?.absoluteString=="orbitstudy://auth/complete?error=cancelled" {
                        continuation.resume(throwing:CancellationError())
                    } else {continuation.resume(throwing:CommunityIssue("google"))}
                    return
                }
                continuation.resume(returning:ticket)
            }
            auth.prefersEphemeralWebBrowserSession=true
            auth.presentationContextProvider=self
            session=auth
            if !auth.start(){continuation.resume(throwing:CommunityIssue("google"))}
        }
        session=nil
        try Task.checkCancellation()
        return try await api.post("google/finish",["ticket":ticket,"verifier":verifier])
    }
}
