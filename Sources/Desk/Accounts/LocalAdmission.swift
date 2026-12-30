import SwiftUI

/// Input belongs to this sheet, never to an archived layout. Leaving a local
/// entry route also discards the confirmation, even when the name is retained.
struct LocalAdmission {
    enum Field: Int { case first, last, email, password, confirmation }
    enum Mode {
        case create, signIn, reset
        var title:String {
            switch self {
            case .create:return orbitText("Bu Mac’te hesap oluştur","Create a local account")
            case .signIn:return orbitText("Bu Mac’e giriş","Sign in on this Mac")
            case .reset:return orbitText("Yerel parolayı yenile","Reset local password")
            }
        }
        var action:String {
            switch self {
            case .create:return orbitText("Hesap oluştur ve başla","Create account and start")
            case .signIn:return orbitText("Giriş yap","Sign in")
            case .reset:return orbitText("Parolayı yenile","Reset password")
            }
        }
    }

    var first="",last="",email="",password="",confirmation=""
    var remember=true

    static var rule:String {orbitText("En az 15 karakter, en fazla 512 bayt.","At least 15 characters, up to 512 bytes.")}
    static var mismatch:String {orbitText("İki parola eşleşmiyor.","The passwords do not match.")}
    static var incorrect:String {orbitText("Parola doğru değil.","Incorrect password.")}
    static var identity:String {orbitText("Ad, soyad ve geçerli bir e-posta adresi gir.","Enter a first name, a last name and a valid email address.")}

    mutating func discardPasswords() {
        password=""
        confirmation=""
    }

    func invalidField(for mode:Mode)->Field? {
        if mode == .create {
            if MacProfile.name(first)==nil {return .first}
            if MacProfile.name(last)==nil {return .last}
            if MacProfile.normalized(email)==nil {return .email}
        }
        if mode == .signIn {return password.isEmpty ? .password:nil}
        if !MacProfile.acceptablePassword(password) {return .password}
        return password==confirmation ? nil:.confirmation
    }

    func message(_ field:Field,mode:Mode)->String {
        switch field {
        case .first,.last,.email:return Self.identity
        case .password:return mode == .signIn ? Self.incorrect:Self.rule
        case .confirmation:return Self.mismatch
        }
    }
}

struct AdmissionColors {
    let scheme:ColorScheme
    var background:Color {scheme == .dark ? .rgb(0x17191E):.rgb(0xF5F6F8)}
    var panel:Color {scheme == .dark ? .rgb(0x252932):.white}
    var input:Color {scheme == .dark ? .rgb(0x14161B):.white}
    var primary:Color {scheme == .dark ? .rgb(0xF7F9FC):.rgb(0x151920)}
    var secondary:Color {scheme == .dark ? .rgb(0xBBC2CF):.rgb(0x505969)}
    var accent:Color {scheme == .dark ? .rgb(0x91F5D2):.rgb(0x096B58)}
    var onAccent:Color {scheme == .dark ? .rgb(0x0D211C):.white}
    var error:Color {scheme == .dark ? .rgb(0xFF958D):.rgb(0xB62B24)}
}

struct AdmissionAction:ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration:Configuration)->some View {
        let colors=AdmissionColors(scheme:scheme)
        return configuration.label
            .font(.system(size:13,weight:.semibold))
            .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            .padding(.horizontal,14).padding(.vertical,9).frame(maxWidth:.infinity,minHeight:38)
            .foregroundStyle(enabled ? colors.onAccent:colors.secondary)
            .background(enabled ? colors.accent.opacity(configuration.isPressed ? 0.79:1):colors.primary.opacity(0.10),
                        in:RoundedRectangle(cornerRadius:12,style:.continuous))
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil:.easeOut(duration:0.09),value:configuration.isPressed)
    }
}

struct LocalAdmissionPanel: View {
    let mode:LocalAdmission.Mode
    let profile:MacProfile?
    @Binding var input:LocalAdmission
    @FocusState.Binding var focus:LocalAdmission.Field?
    let busy:Bool
    let problem:LocalAdmission.Field?
    let issue:String
    var compact=false
    let submit:()->Void
    let changeRoute:()->Void
    @Environment(\.colorScheme) private var scheme
    private var colors:AdmissionColors {AdmissionColors(scheme:scheme)}

    private var displayedProblem:LocalAdmission.Field? {
        guard let problem else{return nil}
        return mode == .signIn || input.invalidField(for:mode)==problem ? problem:nil
    }

    var body:some View {
        VStack(alignment:.leading,spacing:compact ? 7:mode == .create ? 11:15) {
            Text(mode.title).font(.system(size:28,weight:.bold))
                .fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
            if mode == .create {
                detail(orbitText("Yerel hesabın ve çalışmaların bu Mac’te saklanır.","Your local account and your work are saved on this Mac."))
                HStack(alignment:.bottom,spacing:12) {
                    field(orbitText("Ad","First name"),.first,$input.first)
                    field(orbitText("Soyad","Last name"),.last,$input.last)
                }
                field(orbitText("E-posta","Email"),.email,$input.email)
            } else if let profile {
                identity(profile)
                if mode == .reset {
                    HStack(alignment:.firstTextBaseline,spacing:9) {
                        Image(systemName:"lock.fill").foregroundStyle(colors.accent).accessibilityHidden(true)
                        detail(orbitText("Parolanı sıfırlamak için Mac’in kimlik doğrulaması gerekir.","Resetting your password requires authentication on this Mac."))
                    }
                }
            }
            if mode == .signIn {
                password
            } else {
                ViewThatFits(in:.horizontal) {
                    HStack(alignment:.bottom,spacing:12) {
                        password.frame(minWidth:147)
                        confirmation.frame(minWidth:147)
                    }
                    VStack(alignment:.leading,spacing:10) {password;confirmation}
                }
                detail(LocalAdmission.rule)
            }
            Toggle(isOn:$input.remember) {
                Text(orbitText("Bu Mac’te oturumumu açık tut","Keep me signed in on this Mac"))
                    .fixedSize(horizontal:false,vertical:true)
            }.toggleStyle(.checkbox)
            if mode == .signIn && !input.remember {
                detail(orbitText("Bir sonraki açılışta bu Mac’te tekrar giriş yapman gerekir.","You’ll need to sign in again the next time you open Orbit on this Mac."))
            }
            if !issue.isEmpty && (problem == nil || displayedProblem != nil) {
                Label(issue,systemImage:"exclamationmark.circle")
                    .font(.system(size:13,weight:.medium)).foregroundStyle(colors.error)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Button(action:submit) {
                HStack(spacing:8) {
                    if busy {ProgressView().controlSize(.small)}
                    Text(mode.action)
                }
            }.buttonStyle(AdmissionAction()).keyboardShortcut(.defaultAction)
                .disabled(mode != .signIn && displayedProblem != nil)
            if mode == .create {
                Button(action:changeRoute) {
                    HStack(spacing:10) {
                        Image(systemName:"person.2").foregroundStyle(colors.accent)
                        Text(orbitText("Özel sunucu hesabım var","I have a private server account")).fixedSize(horizontal:false,vertical:true)
                        Spacer(minLength:0)
                        Image(systemName:"chevron.right").foregroundStyle(colors.secondary)
                    }.font(.system(size:13,weight:.medium)).padding(.top,13).padding(.bottom,4)
                        .overlay(alignment:.top){Rectangle().fill(colors.primary.opacity(0.12)).frame(height:1)}
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            } else {
                Button(mode == .reset ? orbitText("Girişe dön","Back to sign in"):orbitText("Parolamı unuttum","Forgot password"),action:changeRoute)
                    .buttonStyle(.link).foregroundStyle(colors.accent).frame(maxWidth:.infinity)
            }
        }
        .font(.system(size:13)).foregroundStyle(colors.primary)
        .disabled(busy).frame(maxWidth:458,alignment:.leading)
    }

    private var password:some View {field(orbitText("Parola","Password"),.password,$input.password)}
    private var confirmation:some View {field(orbitText("Parola tekrarı","Confirm password"),.confirmation,$input.confirmation)}

    private func detail(_ text:String)->some View {
        Text(text).font(.system(size:13)).lineSpacing(2).foregroundStyle(colors.secondary)
            .fixedSize(horizontal:false,vertical:true)
    }

    private func identity(_ profile:MacProfile)->some View {
        let name=profile.first+" "+profile.last
        let initials=String(profile.first.prefix(1))+String(profile.last.prefix(1))
        return HStack(spacing:9) {
            Text(initials.uppercased()).font(.system(size:12,weight:.bold)).lineLimit(1).minimumScaleFactor(0.75)
                .frame(width:32,height:32).foregroundStyle(Color.rgb(0x292042))
                .background(LinearGradient(colors:[.rgb(0xF9EBFF),.rgb(0xCCB6FF)],startPoint:.topLeading,endPoint:.bottomTrailing),in:Circle())
                .accessibilityHidden(true)
            Text(name).fontWeight(.semibold).help(name)
            Spacer(minLength:0)
            Text(profile.email).foregroundStyle(colors.secondary).truncationMode(.middle).help(profile.email)
        }
        .lineLimit(1).padding(.vertical,4)
        .accessibilityElement(children:.combine)
    }

    private func field(_ name:String,_ key:LocalAdmission.Field,_ value:Binding<String>)->some View {
        let selected=focus==key
        let hasError=displayedProblem==key && !issue.isEmpty
        let border=hasError ? colors.error:selected ? colors.accent:colors.primary.opacity(0.19)
        let shape=RoundedRectangle(cornerRadius:8,style:.continuous)
        return VStack(alignment:.leading,spacing:5) {
            Text(name).font(.system(size:13,weight:.semibold)).fixedSize(horizontal:false,vertical:true)
                .accessibilityHidden(true)
            Group {
                if key == .password || key == .confirmation {
                    SecureField("",text:value)
                } else {
                    TextField("",text:value)
                }
            }
            .textFieldStyle(.plain).font(.system(size:14)).focused($focus,equals:key)
            .accessibilityLabel(name).accessibilityHint(hasError ? issue:"")
            .padding(.horizontal,11).frame(maxWidth:.infinity,minHeight:compact ? 34:36)
            .background(colors.input,in:shape)
            .overlay(shape.strokeBorder(border,lineWidth:selected || hasError ? 2:1).allowsHitTesting(false))
            .onSubmit {
                if key == .confirmation || (key == .password && mode == .signIn) {submit()}
                else {focus=LocalAdmission.Field(rawValue:key.rawValue+1)}
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
