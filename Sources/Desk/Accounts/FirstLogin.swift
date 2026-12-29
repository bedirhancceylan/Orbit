import SwiftUI
import CommonCrypto
import CryptoKit
import LocalAuthentication

/// Per-macOS-user admission for new layouts. A pre-existing layout remains usable
/// offline. The authenticated friends server is the sole authority for sharing.
struct MacProfile:Codable,Equatable {
    var first:String
    var last:String
    var email:String
    var salt=Data()
    var verifier=Data()
    var remembered:Data?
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
    static func create(first:String,last:String,email:String,password:String) throws->Self {
        guard let a=name(first),let b=name(last),let mail=normalized(email) else{throw Issue.invalid}
        guard password.count>=15,password.utf8.count<=512,!password.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{throw Issue.password}
        let salt=try random(16)
        return try Self(first:a,last:b,email:mail,salt:salt,verifier:derive(password,salt:salt))
    }
    func verifies(_ pass:String)->Bool {
        guard host==nil,verifier.count==32,let proposed=try? Self.derive(pass,salt:salt) else{return false}
        return zip(proposed,verifier).reduce(UInt8(0)){$0 | ($1.0 ^ $1.1)} == 0
    }
    func accepts(_ session:String)->Bool {
        guard let remembered,!session.isEmpty else{return false}
        return Data(SHA256.hash(data:Data(session.utf8))) == remembered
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
            if profile.host==nil,profile.remembered != nil,
               let value=OrbitSessionVault.fetch(MacProfile.localKey),profile.accepts(value) {return false}
            if let host=profile.host,host==social.origin {
                social.resume()
            }
        }
        let space=NSScreen.main?.visibleFrame.size ?? CGSize(width:1000,height:700)
        let width=route == .fresh ? min(908,space.width-32):510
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
    @State private var first=""
    @State private var last=""
    @State private var email=""
    @State private var pass=""
    @State private var confirmation=""
    @State private var remember=true
    @State private var busy=false
    @State private var reset=false
    @State private var issue=""
    @FocusState private var focus:Int?
    private var signUp:Bool {stored==nil}
    private var isRemote:Bool {remote || stored?.host != nil}
    var body:some View {
        VStack(spacing:0) {
            if welcome && !useAccount && stored==nil && !invalid {
                InkWelcome(local:{
                    if !desk.beginLocalWorkspace() {issue=orbitText("Profil değişti. Orbit’i yeniden aç.","The profile changed. Reopen Orbit.")}
                },account:{
                    guard OrbitAdmission.inspect(desk.file) == .fresh else {
                        issue=orbitText("Profil değişti. Orbit’i yeniden aç.","The profile changed. Reopen Orbit.")
                        return
                    }
                    useAccount=true
                })
                if !issue.isEmpty {Text(issue).foregroundStyle(.orange)}
            } else if isRemote {
                CommunitySheet(desk:desk,model:social,required:true,onBack:stored==nil ? {remote=false}:nil)
                    .onChange(of:social.me,initial:true) {_,me in
                        guard let me,let host=social.origin else{return}
                        if let stored,(stored.friendID != me.code || stored.host != host) {
                            issue="Bu düzene bağlı ilk hesapla giriş yap."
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
                    Button("Mac kimliğini doğrula ve çevrimdışı aç") {
                        guard !busy else{return}
                        busy=true
                        Task {
                            defer{busy=false}
                            if (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Bu Mac’teki kayıtlı Orbit düzenini aç.")) == true {
                                guard social.me==nil, !social.busy else{return}
                                social.suspendSession()
                                desk.admit(localOnly:true)
                            }
                        }
                    }.disabled(busy).padding(.vertical,8)
                }
                if !issue.isEmpty {Text(issue).foregroundStyle(.orange).padding(.horizontal)}
            } else {
                ZStack(alignment:.leading) {
                    OrbitBackdrop(mode:1)
                    HStack(spacing:14) {
                        Image(nsImage:OrbitMark.icon).resizable().frame(width:57,height:57)
                        VStack(alignment:.leading,spacing:4) {
                            Text("Orbit").font(.system(size:28,weight:.bold,design:.rounded))
                            Text(signUp ? "Çalışma alanını oluştur":"Tekrar hoş geldin").font(.headline)
                        }
                    }.foregroundStyle(.white).padding(.horizontal,30)
                }.frame(height:112).clipped()
                ScrollView {
                    VStack(alignment:.leading,spacing:13) {
                        if invalid {
                            Label("Hesap kaydı okunamadı. Mevcut dosyalar korunuyor.",systemImage:"exclamationmark.lock").padding()
                        } else {
                            if signUp {
                                Button {issue="";pass="";confirmation="";remote=true} label:{
                                    HStack {
                                        Image(systemName:"person.2.fill").foregroundStyle(Color.accentColor)
                                        Text("Arkadaş davetim veya sunucu hesabım var")
                                        Spacer()
                                        Image(systemName:"chevron.right")
                                    }.font(.system(size:13,weight:.semibold)).padding(12).background(.tint.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
                                }.buttonStyle(.plain)
                                Text("Bu Mac’te hesap oluştur").font(.title3.bold())
                                HStack(spacing:12) {
                                    field("Ad",text:$first,index:0)
                                    field("Soyad",text:$last,index:1)
                                }
                                field("E-posta",text:$email,index:2)
                            } else if let stored {
                                Text(stored.first+" "+stored.last).font(.title2.bold())
                                Text(stored.email).foregroundStyle(.secondary)
                            }
                            field(signUp || reset ? "Parola · en az 15 karakter":"Parola",text:$pass,index:3,secret:true)
                            if signUp || reset {field("Parola tekrarı",text:$confirmation,index:4,secret:true)}
                            Toggle("Bu Mac’te oturumumu açık tut",isOn:$remember)
                            if !issue.isEmpty {Text(issue).font(.callout).foregroundStyle(.orange)}
                            Button(action:submit) {
                                HStack {
                                    if busy {ProgressView().controlSize(.small)}
                                    Text(signUp ? "Hesap oluştur ve başla":reset ? "Parolayı yenile":"Giriş yap").fontWeight(.semibold)
                                }.frame(maxWidth:.infinity).frame(height:28)
                            }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                            if !signUp {
                                Button(reset ? "Girişe dön":"Parolamı unuttum") {pass="";confirmation="";issue="";reset.toggle()}
                                .buttonStyle(.link)
                            }
                            Text(signUp ? "Yerel hesabın ve çalışmaların bu Mac’te saklanır. Arkadaşlarınla paylaşmak için daha sonra sunucuya bağlanabilirsin.":"Parolanı sıfırlamak için Mac’in kimlik doğrulaması gerekir.")
                                .foregroundStyle(.secondary).font(.caption).fixedSize(horizontal:false,vertical:true)
                        }
                    }.disabled(busy).padding(.horizontal,30).padding(.vertical,16).textFieldStyle(.roundedBorder)
                }
            }
            HStack {
                if welcome && useAccount && !remote {
                    Button(orbitText("Geri","Back")){useAccount=false;pass="";confirmation="";issue=""}
                        .buttonStyle(.link).disabled(busy)
                }
                Spacer();Button("Orbit’ten çık"){NSApp.terminate(nil)}.buttonStyle(.link).keyboardShortcut("q",modifiers:.command)}.padding(.horizontal,28).padding(.bottom,12)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(Color(nsColor:.windowBackgroundColor))
    }
    private func field(_ title:String,text:Binding<String>,index:Int,secret:Bool=false)->some View {
        VStack(alignment:.leading,spacing:4){
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            Group {
                if secret {SecureField("",text:text)}
                else {TextField("",text:text)}
            }.controlSize(.large).focused($focus,equals:index).accessibilityLabel(title)
             .onSubmit{if index < 3 || (index==3 && (signUp || reset)) {focus=index+1} else {submit()}}
        }
    }
    private func save(_ profile:MacProfile) {
        do {
            if welcome && OrbitAdmission.inspect(desk.file) != .fresh {throw MacProfile.Issue.unavailable}
            try profile.save(desk.profileURL)
            DispatchQueue.main.async {desk.admit()}
        } catch {issue="Hesap kaydedilemedi. Disk alanını ve erişimi kontrol et."}
    }
    private func submit() {
        guard !busy,!invalid,!isRemote else{return}
        if (signUp || reset) && confirmation != pass {issue="İki parola eşleşmiyor.";return}
        let a=stored?.first ?? first,b=stored?.last ?? last,m=stored?.email ?? email,secret=pass,create=signUp || reset,prior=stored
        busy=true;issue=""
        Task {
            defer{busy=false}
            do {
                if reset {
                    let approved=try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Yerel Orbit parolanı yenile.")
                    guard approved else{return}
                }
                var value=try await Task.detached(priority:.userInitiated) { () throws -> MacProfile in
                    if create {return try MacProfile.create(first:a,last:b,email:m,password:secret)}
                    guard let prior,prior.verifies(secret) else{throw MacProfile.Issue.password}
                    return prior
                }.value
                value.remembered=nil
                if remember {
                    let nonce=try MacProfile.random(32).base64EncodedString()
                    if OrbitSessionVault.put(nonce,for:MacProfile.localKey) {value.remembered=Data(SHA256.hash(data:Data(nonce.utf8)))}
                } else {OrbitSessionVault.remove(MacProfile.localKey)}
                pass="";confirmation=""
                save(value)
            } catch MacProfile.Issue.invalid {issue="Ad, soyad ve geçerli bir e-posta adresi gir."}
            catch MacProfile.Issue.password {issue=create ? "Parolan 15 ile 512 bayt arasında olmalı ve en az 15 karakter içermeli.":"Parola doğru değil."}
            catch {issue="Doğrulama tamamlanamadı. Tekrar dene."}
        }
    }
}
