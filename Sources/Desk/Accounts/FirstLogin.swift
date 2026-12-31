import SwiftUI
import CommonCrypto
import CryptoKit
import LocalAuthentication
import IOKit

/// Per-macOS-user admission for new layouts. A pre-existing layout remains usable
/// offline. The authenticated friends server is the sole authority for sharing.
struct MacProfile:Codable,Equatable {
    var first:String
    var last:String
    var email:String
    var salt=Data()
    var verifier=Data()
    var remembered:Data?
    /// Set by "Remember me". Valid on this Mac for this macOS user only.
    var device:Data?
    var host:URL?
    var friendID:String?
    static let localKey=URL(string:"orbit-local://account/session")!
    static let work:UInt32=600_000
    enum Issue:Error {case invalid, password, unavailable}
    static func name(_ input:String)->String? {
        let s=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard (1...60).contains(s.count),s.rangeOfCharacter(from:.letters) != nil,
              s.rangeOfCharacter(from:.controlCharacters)==nil else{return nil}
        return s
    }
    static func normalized(_ input:String)->String? {
        let s=input.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard s.utf8.count<=254,s.range(of:#"^[a-z0-9._%+\-]+@[a-z0-9.\-]+\.[a-z]{2,63}$"#,options:.regularExpression) != nil else{return nil}
        return s
    }
    static func random(_ count:Int) throws -> Data {
        var bytes=[UInt8](repeating:0,count:count)
        guard SecRandomCopyBytes(kSecRandomDefault,count,&bytes)==errSecSuccess else {throw Issue.unavailable}
        return Data(bytes)
    }
    private static func derive(_ pass:String,salt:Data) throws->Data {
        guard salt.count==16,pass.utf8.count<=512 else{throw Issue.password}
        var output=[UInt8](repeating:0,count:32)
        let code=pass.withCString { ptr in
            salt.withUnsafeBytes { raw in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),ptr,pass.utf8.count,
                    raw.bindMemory(to:UInt8.self).baseAddress,16,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),work,&output,32)
            }
        }
        guard code==kCCSuccess else{throw Issue.unavailable}
        return Data(output)
    }
    static func acceptablePassword(_ password:String)->Bool {
        password.count>=15 && password.utf8.count<=512 && !password.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    }
    static func create(first:String,last:String,email:String,password:String) throws->Self {
        guard let a=name(first),let b=name(last),let mail=normalized(email) else{throw Issue.invalid}
        guard acceptablePassword(password) else{throw Issue.password}
        let salt=try random(16)
        return try Self(first:a,last:b,email:mail,salt:salt,verifier:derive(password,salt:salt))
    }
    func verifies(_ pass:String)->Bool {
        guard host==nil,verifier.count==32,let proposed=try? Self.derive(pass,salt:salt) else{return false}
        return zip(proposed,verifier).reduce(UInt8(0)){$0 | ($1.0 ^ $1.1)} == 0
    }
    /// The mark is no secret and opens nothing outside Orbit, so it lives in
    /// the profile. A Keychain item belongs to one exact build. After every
    /// update macOS would ask for the Mac password to hand it over.
    static func mark(_ verifier:Data,machine:String?=MacProfile.machine,user:uid_t=getuid())->Data? {
        guard verifier.count==32,let machine,!machine.isEmpty else{return nil}
        let text="orbit.remember.1\n\(user)\n\(machine)"
        return Data(HMAC<SHA256>.authenticationCode(for:Data(text.utf8),using:SymmetricKey(data:verifier)))
    }
    static var machine:String? {
        let service=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOPlatformExpertDevice"))
        guard service != 0 else{return nil}
        defer{IOObjectRelease(service)}
        return IORegistryEntryCreateCFProperty(service,kIOPlatformUUIDKey as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? String
    }
    /// Earlier versions kept the other half of `remembered` in Keychain. Their
    /// choice still counts, and the next save replaces it with the mark.
    func opensWithoutPassword(machine:String?=MacProfile.machine,user:uid_t=getuid())->Bool {
        guard host==nil,verifier.count==32 else{return false}
        if let device {return device==Self.mark(verifier,machine:machine,user:user)}
        return remembered?.count==32
    }
    func allowsDeviceUnlock(hasUser:Bool,authenticated:Bool,offline:Bool,busy:Bool)->Bool {
        host != nil && !hasUser && !busy && (offline || !authenticated)
    }
    static func read(_ url:URL)throws->Self {
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard info.isRegularFile==true,info.isSymbolicLink != true,(info.fileSize ?? 0)<16384 else{throw Issue.unavailable}
        let value=try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
        if let host=value.host {
            guard CommunityAPI.origin(host.absoluteString)==host,value.friendID?.isEmpty==false else {throw Issue.invalid}
        } else if value.verifier.count != 32 || value.salt.count != 16 {throw Issue.invalid}
        return value
    }
    func save(_ url:URL)throws {
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let data=try JSONEncoder().encode(self)
        try data.write(to:url,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        OrbitAdmission.noteProtection(in:url.deletingLastPathComponent())
    }
}

extension Desktop {
    var profileURL:URL {file.url.deletingLastPathComponent().appendingPathComponent("account.json")}
    @MainActor func requireFirstLogin()->Bool {
        let route=OrbitAdmission.inspect(file)
        if route == .legacy {return false}
        let profile:MacProfile?
        if case .account(let saved)=route {
            profile=saved
            OrbitAdmission.noteProtection(in:profileURL.deletingLastPathComponent())
        } else {profile=nil}
        if let profile {
            if profile.opensWithoutPassword() {
                if profile.device==nil,let mark=MacProfile.mark(profile.verifier) {
                    var renewed=profile
                    renewed.device=mark
                    try? renewed.save(profileURL)
                }
                return false
            }
            if let host=profile.host,host==social.origin {
                social.resume()
            }
        }
        if profile != nil {WidgetBridge(beside:file.url)?.clear()}
        let space=NSScreen.main?.visibleFrame.size ?? CGSize(width:1000,height:700)
        let width=min(route == .fresh ? 908:510,space.width-32)
        let window=NSWindow(contentRect:CGRect(x:0,y:0,width:width,height:min(616,space.height-56)),
                            styleMask:[.titled,.fullSizeContentView,.miniaturizable],backing:.buffered,defer:false)
        admissionWindow=window
        window.title="Orbit"
        window.titlebarAppearsTransparent=true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed=false
        window.isMovableByWindowBackground=true
        let host=NSHostingView(rootView:FirstLogin(desk:self,social:social,stored:profile,invalid:route == .blocked,welcome:route == .fresh))
        host.sizingOptions=[]
        window.contentView=host
        NSApp.setActivationPolicy(.regular)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        return true
    }
    @MainActor func beginLocalWorkspace()->Bool {
        guard admissionWindow != nil,!hasStarted,!quitting,OrbitAdmission.inspect(file) == .fresh else{return false}
        admit(localOnly:true)
        return true
    }
    @MainActor func admit(localOnly:Bool=false) {
        guard let window=admissionWindow else{return}
        window.orderOut(nil)
        admissionWindow=nil
        window.contentView=nil
        window.close()
        finishLaunching(resumeFriends:!localOnly)
        if self.window==nil {show(animateLaunch:true)}
    }
}

struct FirstLogin:View {
    let desk:Desktop
    @ObservedObject var social:Community
    let stored:MacProfile?
    var invalid=false
    var welcome=false
    @State private var useAccount=false
    @State private var remote=false
    @State private var input=LocalAdmission()
    @State private var busy=false
    @State private var reset=false
    @State private var issue=""
    @State private var problem:LocalAdmission.Field?
    @FocusState private var focus:LocalAdmission.Field?
    @Environment(\.colorScheme) private var scheme
    private var colors:AdmissionColors {AdmissionColors(scheme:scheme)}
    private var mode:LocalAdmission.Mode {stored==nil ? .create:reset ? .reset:.signIn}
    private var isRemote:Bool {remote || stored?.host != nil}
    private var sessionChanged:String {
        orbitText("Profil değişti. Orbit’i yeniden aç.","The profile changed. Reopen Orbit.")
    }

    var body:some View {
        VStack(spacing:0) {
            if invalid {
                unavailable
            } else {
                if welcome && !useAccount && stored==nil {
                    InkWelcome(local:{
                        if !desk.beginLocalWorkspace() {issue=sessionChanged}
                    },account:{
                        guard OrbitAdmission.inspect(desk.file) == .fresh else {issue=sessionChanged;return}
                        clearEntry()
                        useAccount=true
                    })
                    message
                } else if isRemote {
                    server
                } else {
                    local
                }
                HStack {
                    if welcome && useAccount && !remote {
                        Button(orbitText("Geri","Back")){clearEntry();useAccount=false}
                            .buttonStyle(.link).disabled(busy)
                    }
                    Spacer()
                    quit.buttonStyle(.plain).foregroundStyle(colors.secondary)
                }.padding(.horizontal,28).padding(.vertical,13)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(colors.background)
        .foregroundStyle(colors.primary)
        .tint(colors.accent)
    }

    private var brand:some View {
        HStack(spacing:7) {
            OrbitSymbol().frame(width:35,height:35).accessibilityHidden(true)
            Text("Orbit").font(.system(size:22,weight:.bold)).tracking(-0.7)
            Spacer()
        }
    }

    private var local:some View {
        GeometryReader {geometry in
            let compact=geometry.size.height<510
            ScrollView {
                VStack(alignment:.leading,spacing:compact ? 8:mode == .create ? 14:20) {
                    brand
                    LocalAdmissionPanel(mode:mode,profile:stored,input:$input,focus:$focus,
                        busy:busy,problem:problem,issue:issue,compact:compact,submit:submit) {
                            clearEntry()
                            if stored==nil {remote=true} else {reset.toggle()}
                        }
                }
                .frame(maxWidth:440)
                .padding(.horizontal,30).padding(.top,compact ? 28:36).padding(.bottom,compact ? 8:14)
                .frame(maxWidth:.infinity)
            }
        }
    }

    private var quit:some View {
        Button(orbitText("Orbit’ten çık","Quit Orbit")){NSApp.terminate(nil)}
            .keyboardShortcut("q",modifiers:.command)
    }

    private var unavailable:some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing:geometry.size.height<430 ? 10:14) {
                    brand
                    Spacer(minLength:0)
                    ZStack {
                        ForEach(0..<3) {i in
                            Circle().stroke(colors.accent.opacity(0.20-Double(i)*0.045),lineWidth:1)
                                .padding(CGFloat(i*16))
                        }
                        Image(systemName:"lock.fill").font(.system(size:39,weight:.medium)).foregroundStyle(colors.accent)
                    }
                    .frame(width:124,height:124).scaleEffect(geometry.size.height<430 ? 0.76:1)
                    .frame(height:geometry.size.height<430 ? 96:124).accessibilityHidden(true)
                    Text(orbitText("Hesap açılamadı","Account unavailable"))
                        .font(.system(size:28,weight:.bold)).accessibilityAddTraits(.isHeader)
                    Text(orbitText("Hesap kaydı okunamadı. Mevcut dosyalar korunuyor. Orbit’i yeniden aç.",
                                   "The account could not be read. Existing files are preserved. Reopen Orbit."))
                        .font(.system(size:13)).lineSpacing(2).foregroundStyle(colors.secondary)
                        .frame(maxWidth:340).fixedSize(horizontal:false,vertical:true)
                    quit.buttonStyle(AdmissionAction()).frame(maxWidth:180).padding(.top,8)
                    Spacer(minLength:0)
                }
                .multilineTextAlignment(.center).padding(.horizontal,30).padding(.top,36).padding(.bottom,14)
                .frame(maxWidth:.infinity,minHeight:geometry.size.height)
            }
        }
    }

    @ViewBuilder private var message:some View {
        if !issue.isEmpty {
            Label(issue,systemImage:"exclamationmark.circle").font(.system(size:13,weight:.medium))
                .foregroundStyle(colors.error).fixedSize(horizontal:false,vertical:true).padding(.horizontal,20)
        }
    }

    private var server:some View {
        VStack(spacing:0) {
            CommunitySheet(desk:desk,model:social,required:true,onBack:stored==nil ? {clearEntry();remote=false}:nil)
                .onChange(of:social.me,initial:true) {_,me in
                    guard let me,let host=social.origin else{return}
                    if let stored,(stored.friendID != me.code || stored.host != host) {
                        issue=orbitText("Bu düzene bağlı ilk hesapla giriş yap.","Sign in with the original account for this layout.")
                        Task{await social.logout()}
                        return
                    }
                    if stored != nil {
                        DispatchQueue.main.async {desk.admit()}
                        return
                    }
                    save(MacProfile(first:me.name,last:"",email:me.email,host:host,friendID:me.code))
                }
                .disabled(busy)
            if let stored,stored.allowsDeviceUnlock(hasUser:social.me != nil,authenticated:social.authenticated,
                                                   offline:social.offline,busy:social.busy) {
                VStack(alignment:.leading,spacing:9) {
                    Label(orbitText("Çevrimdışı aç","Open offline"),systemImage:"lock")
                        .font(.system(size:15,weight:.semibold))
                    Text(orbitText("Bu Mac’teki düzen açılır. Özel hesap oturumu ve paylaşım başlamaz.",
                                   "Opens the layout on this Mac without signing in to the private account or starting sharing."))
                        .font(.system(size:13)).foregroundStyle(colors.secondary).lineSpacing(2)
                        .fixedSize(horizontal:false,vertical:true)
                    Button(orbitText("Mac kimliğini doğrula ve çevrimdışı aç","Authenticate on this Mac and open offline"),action:openOffline)
                        .buttonStyle(AdmissionAction()).disabled(busy)
                }.padding(15).background(colors.panel,in:RoundedRectangle(cornerRadius:15,style:.continuous))
                    .overlay(RoundedRectangle(cornerRadius:15,style:.continuous).strokeBorder(colors.primary.opacity(0.19)))
                    .padding(.horizontal,24).padding(.vertical,8)
            }
            message
        }.frame(maxWidth:510)
    }

    private func openOffline() {
        guard !busy,let stored,
              stored.allowsDeviceUnlock(hasUser:social.me != nil,authenticated:social.authenticated,
                                        offline:social.offline,busy:social.busy) else{return}
        busy=true
        Task {
            defer{busy=false}
            let reason=orbitText("Bu Mac’teki kayıtlı Orbit düzenini aç.","Open the saved Orbit layout on this Mac.")
            if (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication,localizedReason:reason)) == true {
                guard stored.allowsDeviceUnlock(hasUser:social.me != nil,authenticated:social.authenticated,
                                                offline:social.offline,busy:social.busy) else{return}
                social.suspendSession()
                desk.admit(localOnly:true)
            }
        }
    }

    private func clearEntry() {
        input.discardPasswords()
        issue=""
        focus=nil
        problem=nil
    }

    private func save(_ profile:MacProfile) {
        do {
            if welcome && OrbitAdmission.inspect(desk.file) != .fresh {throw MacProfile.Issue.unavailable}
            try profile.save(desk.profileURL)
            DispatchQueue.main.async {desk.admit()}
        } catch {
            issue=orbitText("Hesap kaydedilemedi. Disk alanını ve erişimi kontrol et.",
                            "The account could not be saved. Check disk space and permissions.")
        }
    }

    private func report(_ field:LocalAdmission.Field) {
        problem=field
        issue=input.message(field,mode:mode)
        focus=field
    }

    private func submit() {
        guard !busy,!invalid,!isRemote else{return}
        if let field=input.invalidField(for:mode) {report(field);return}
        let a=stored?.first ?? input.first,b=stored?.last ?? input.last,m=stored?.email ?? input.email
        let secret=input.password,create=mode != .signIn,prior=stored
        busy=true;issue="";problem=nil
        Task {
            defer{busy=false}
            do {
                if reset {
                    let reason=orbitText("Yerel Orbit parolanı yenile.","Reset your local Orbit password.")
                    let approved=try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,localizedReason:reason)
                    guard approved else{return}
                }
                var value=try await Task.detached(priority:.userInitiated) { () throws -> MacProfile in
                    if create {return try MacProfile.create(first:a,last:b,email:m,password:secret)}
                    guard let prior,prior.verifies(secret) else{throw MacProfile.Issue.password}
                    return prior
                }.value
                value.remembered=nil
                value.device=input.remember ? MacProfile.mark(value.verifier):nil
                input.discardPasswords()
                save(value)
            } catch MacProfile.Issue.invalid {issue=LocalAdmission.identity}
            catch MacProfile.Issue.password {
                busy=false
                report(.password)
            } catch {
                issue=orbitText("Doğrulama tamamlanamadı. Tekrar dene.","Verification could not be completed. Try again.")
            }
        }
    }
}
