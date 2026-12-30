import SwiftUI

struct AccountForm:View {
    @ObservedObject var model:Community
    let methods:CommunityMethods
    @State private var mode="login"
    @State private var email=""
    @State private var firstName=""
    @State private var lastName=""
    @State private var password=""
    @State private var repeatPassword=""
    @State private var code=""
    @State private var updated=false
    private var checking:Bool {model.challenge != nil && !methods.invitation}
    private var creating:Bool {mode=="signup"}
    private var resetting:Bool {mode=="reset"}
    private var needsCode:Bool {mode != "login" && !methods.invitation && !checking}
    private var address:String {email.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var action:String {
        if mode=="login" {return orbitText("Giriş yap","Sign in")}
        if needsCode {return orbitText("Doğrulama kodu gönder","Send verification code")}
        return creating ? orbitText("Hesabımı oluştur","Create account"):orbitText("Parolamı yenile","Reset password")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            if methods.email && !resetting && !checking {
                Picker("",selection:Binding(get:{mode},set:change)){
                    Text(orbitText("Giriş yap","Sign in")).tag("login")
                    Text(orbitText("Hesap oluştur","Create account")).tag("signup")
                }.pickerStyle(.segmented).labelsHidden().controlSize(.large)
                    .accessibilityLabel(orbitText("Özel sunucu ve hesap","Private server and account"))
            }
            if methods.google && !resetting && !checking {
                Button{Task{await model.signIn(method:"google")}}label:{
                    HStack{Image(systemName:"globe");Text(orbitText("Google ile devam et","Continue with Google")).fontWeight(.semibold)}
                        .frame(maxWidth:.infinity,minHeight:31)
                }.controlSize(.large)
                if methods.email {
                    HStack{Rectangle().fill(.secondary.opacity(0.25)).frame(height:1);Text(orbitText("veya e-posta","or email")).font(.caption).foregroundStyle(.secondary).fixedSize();Rectangle().fill(.secondary.opacity(0.25)).frame(height:1)}
                }
            }
            if methods.email {emailFields}
            Divider()
            Label(orbitText("Çalışma durumunu paylaşmak için ayrıca izin verirsin.","Sharing your study status requires a separate opt-in."),systemImage:"lock.shield").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !model.bundled {Button(orbitText("Sunucuyu değiştir","Change server")){change("login");model.changeServer()}.buttonStyle(.borderless).font(.callout)}
        }.textFieldStyle(.roundedBorder).controlSize(.large).padding(.vertical,5)
        .onDisappear{password="";repeatPassword="";code="";model.challenge=nil}
    }
    @ViewBuilder private var emailFields:some View {
        if resetting {
            Button{change("login")} label:{Label(orbitText("Girişe dön","Back to sign in"),systemImage:"chevron.left")}.buttonStyle(.borderless)
            Text(orbitText("Parolanı yenile","Reset your password")).font(.title2.bold())
        }
        if updated {Label(orbitText("Parola yenilendi. Yeniden giriş yap.","Password reset. Sign in again."),systemImage:"checkmark.circle").foregroundStyle(.green)}
        if checking {
            Text(orbitText("E-postandaki 8 haneli kodu 10 dakika içinde gir.","Enter the eight-digit email code within ten minutes.")).fixedSize(horizontal:false,vertical:true)
            HStack{Text(address).lineLimit(1).truncationMode(.middle).help(address);Spacer(minLength:0);Button(orbitText("Değiştir","Change")){change(mode)}}
            TextField(orbitText("Doğrulama kodu","Verification code"),text:$code).textContentType(.oneTimeCode)
        } else {
            if creating {
                HStack {
                    TextField(orbitText("Ad","First name"),text:$firstName).textContentType(.givenName)
                    TextField(orbitText("Soyad","Last name"),text:$lastName).textContentType(.familyName)
                }
            }
            TextField(orbitText("E-posta","Email"),text:$email).textContentType(.emailAddress)
            SecureField(mode=="login" ? orbitText("Parola","Password"):orbitText("Parola · en az 15 karakter","Password · 15 or more characters"),text:$password)
                .textContentType(mode=="login" ? .password:.newPassword)
            if mode != "login" {
                SecureField(orbitText("Parolayı yinele","Repeat password"),text:$repeatPassword).textContentType(.newPassword)
                if methods.invitation {
                    SecureField(creating ? orbitText("Davet kodu","Invitation code"):orbitText("Sıfırlama kodu","Reset code"),text:$code)
                        .textContentType(.oneTimeCode)
                    Text(creating
                         ? orbitText("Sunucu sahibinden e-posta adresine özel davet kodunu iste. Kod 24 saat geçerlidir.","Ask the server owner for a code for your email address. It expires in 24 hours.")
                         : orbitText("Sunucu sahibinden hesabına özel sıfırlama kodunu iste. Kod 15 dakika geçerlidir.","Ask the server owner for a reset code for your account. It expires in 15 minutes."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
        Button(action:submit){Text(action)}
            .buttonStyle(AdmissionAction()).disabled(address.isEmpty || password.isEmpty).keyboardShortcut(.defaultAction)
        if mode=="login" {
            Button(orbitText("Parolamı unuttum","Forgot password")){change("reset")}.buttonStyle(.borderless)
        } else if checking {
            Button(orbitText("Yeni kod gönder","Resend code")){code="";Task{await model.emailCode(email:address,purpose:mode)}}.buttonStyle(.borderless)
        }
    }
    private func change(_ next:String) {
        mode=next;code="";password="";repeatPassword="";model.challenge=nil;model.notice=nil;updated=false
    }
    private func submit(){
        guard !model.busy else{return}
        if creating && CommunityProfile.name(first:firstName,last:lastName)==nil {
            model.notice=CommunityIssue("name").localizedDescription;return
        }
        if mode != "login" {
            guard password.unicodeScalars.count>=15,password.utf16.count<=512,
                  !password.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{model.notice=CommunityIssue("password").localizedDescription;return}
            guard password==repeatPassword else{model.notice=CommunityIssue("mismatch").localizedDescription;return}
            if needsCode {
                Task{await model.emailCode(email:address,purpose:mode)}
                return
            }
            if checking && (code.count != 8 || !code.allSatisfy({$0.isASCII && $0.isNumber})) {
                model.notice=CommunityIssue("code").localizedDescription;return
            }
        }
        Task{
            await model.signIn(method:mode,email:address,firstName:firstName,lastName:lastName,password:password,code:code)
            if model.verifiedReset {model.verifiedReset=false;change("login");updated=true}
        }
    }
}
