import SwiftUI
import Darwin

// A new local start requires positive evidence of an empty workspace. A
// failed directory read, dangling account link or recovery copy is not empty.
enum OrbitAdmission:Equatable {
    case fresh, legacy, account(MacProfile), blocked

    static let protectionFile=".orbit-account-required"
    static func inspect(_ layout:LayoutFile)->Self {
        let folder=layout.url.deletingLastPathComponent()
        var info=stat()
        if lstat(folder.path,&info) != 0 {return errno==ENOENT ? .fresh:.blocked}
        guard (info.st_mode & S_IFMT)==S_IFDIR,
              let entries=try? FileManager.default.contentsOfDirectory(atPath:folder.path) else{return .blocked}
        if entries.contains("account.json") {
            guard let account=try? MacProfile.read(folder.appendingPathComponent("account.json")) else{return .blocked}
            return .account(account)
        }
        guard !entries.contains(protectionFile),!entries.contains(where:{$0.hasPrefix("account.")}) else{return .blocked}
        // Accountless layouts predate admission. They still go through the
        // original layout reader, migration and read-only recovery checks.
        if entries.contains(layout.url.lastPathComponent) {
            guard lstat(layout.url.path,&info)==0,(info.st_mode & S_IFMT)==S_IFREG else{return .blocked}
            return .legacy
        }
        // The summary for the widgets of macOS can be there before the first card.
        return entries.allSatisfy{$0=="Widgets"} ? .fresh:.blocked
    }
    static func noteProtection(in folder:URL) {
        let marker=folder.appendingPathComponent(protectionFile)
        let fd=Darwin.open(marker.path,O_CREAT|O_EXCL|O_WRONLY|O_NOFOLLOW,0o600)
        if fd>=0 {Darwin.close(fd)}
    }
}

struct InkWelcome:View {
    let local:()->Void
    let account:()->Void
    @Environment(\.colorScheme) private var scheme
    private var style:ShellStyle {ShellStyle(scheme)}
    /// It is shown once in the life of an Orbit, so it may come as a wave: the greeting first, the way on and then the cards.
    private let parts=7
    var body:some View {
        GeometryReader { proxy in
            let scale=min(1,min(proxy.size.width/908,proxy.size.height/580))
            ZStack {
                style.window
                Arriving(ready:true) {run in
                    ZStack {
                        ForEach(0..<3,id:\.self){i in
                            Ellipse().stroke(style.text.opacity(0.07),lineWidth:1)
                                .frame(width:390+CGFloat(48*i),height:680+CGFloat(48*i))
                                .rotationEffect(.degrees(34)).offset(x:201,y:25)
                        }
                        HStack(spacing:4){
                            words(run).frame(width:336,height:500)
                            cards(run).frame(width:448)
                        }
                    }
                }.environment(\.cardIsLive,true)
                    .frame(width:908,height:580).scaleEffect(scale).frame(width:proxy.size.width,height:proxy.size.height)
            }.foregroundStyle(style.text)
        }.ignoresSafeArea()
    }

    private func words(_ run:Double)->some View {
        VStack(alignment:.leading,spacing:16){
            HStack(spacing:8){
                OrbitSymbol().frame(width:28,height:28)
                Text("Orbit").font(ShellStyle.section)
            }
            Spacer()
            Text(orbitText("Orbit’e\nhoş geldin.","Welcome\nto Orbit."))
                .font(CardLook.Role.hero.font).tracking(CardLook.Role.hero.tracking)
                .modifier(ShellWave(run:run,index:0,count:parts))
            Text(orbitText("Kartlarını seç, masaüstüne ekle ve ilk çalışma turunu başlat.",
                           "Choose your widgets, add them to the desktop and start a focus session."))
                .font(.system(size:15)).foregroundStyle(style.muted).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                .modifier(ShellWave(run:run,index:1,count:parts))
            Button(action:local){
                HStack(spacing:16) {
                    Text(orbitText("Bu Mac’te başla","Start on this Mac"))
                    Image(systemName:"arrow.right")
                }.font(ShellStyle.section).padding(.horizontal,20).frame(height:44)
                .foregroundStyle(style.onAccent).background(style.accent,in:RoundedRectangle(cornerRadius:12,style:.continuous))
            }.buttonStyle(CardPress()).keyboardShortcut(.defaultAction).padding(.top,8)
                .modifier(ShellWave(run:run,index:2,count:parts))
            VStack(alignment:.leading,spacing:4) {
                Text(orbitText("Hesap açmadan bu Mac’te çalışabilirsin.","Use Orbit on this Mac without an account."))
                    .font(ShellStyle.body).foregroundStyle(style.muted)
                Button(orbitText("Hesapla devam et","Continue with an account"),action:account)
                    .buttonStyle(ShellButton(.quiet)).padding(.leading,-8)
            }.modifier(ShellWave(run:run,index:3,count:parts))
            Spacer()
        }
    }
    private func cards(_ run:Double)->some View {
        VStack(spacing:16){
            InkPreview(design:.timer,active:true).offset(x:-35).modifier(ShellWave(run:run,index:4,count:parts))
            InkPreview(design:.study,active:true).offset(x:55).modifier(ShellWave(run:run,index:5,count:parts))
            InkPreview(design:.music,active:true).offset(x:-48).modifier(ShellWave(run:run,index:6,count:parts))
        }.environment(\.cardIsLive,false).allowsHitTesting(false).accessibilityHidden(true)
    }
}
