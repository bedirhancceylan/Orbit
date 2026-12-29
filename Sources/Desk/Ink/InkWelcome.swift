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
        return entries.isEmpty ? .fresh:.blocked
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
    private var dark:Bool {scheme == .dark}
    var body:some View {
        GeometryReader { proxy in
            let scale=min(1,min(proxy.size.width/908,proxy.size.height/580))
            ZStack {
                LinearGradient(colors:dark ? [Color.rgb(0x191a1e),Color.rgb(0x222533)]:[Color.rgb(0xfbfaf7),Color.rgb(0xe7ebf5)],
                               startPoint:.leading,endPoint:.trailing)
                ZStack {
                    ForEach(0..<3,id:\.self){i in
                        Ellipse().stroke(Color.primary.opacity(0.068),lineWidth:1)
                            .frame(width:390+CGFloat(48*i),height:680+CGFloat(48*i))
                            .rotationEffect(.degrees(34)).offset(x:201,y:25)
                    }
                    HStack(spacing:4){
                        VStack(alignment:.leading,spacing:17){
                            HStack(spacing:9){
                                Image(nsImage:OrbitMark.icon).resizable().frame(width:38,height:38)
                                Text("Orbit").font(.system(size:24,weight:.bold))
                            }
                            Spacer()
                            Text(orbitText("Orbit’e\nhoş geldin.","Welcome\nto Orbit."))
                                .font(.system(size:60,weight:.bold)).tracking(-2.6)
                            Text(orbitText("Kartlarını seç, masaüstüne ekle ve ilk çalışma turunu başlat.",
                                           "Choose your widgets, add them to the desktop and start a focus session."))
                                .font(.system(size:16)).foregroundStyle(.secondary).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                            Button(action:local){
                                HStack(spacing:20) {
                                    Text(orbitText("Bu Mac’te başla","Start on this Mac"))
                                    Image(systemName:"arrow.right")
                                }.font(.system(size:15,weight:.semibold)).padding(.horizontal,19).frame(height:47)
                                .foregroundStyle(dark ? .black:.white).background(dark ? Color.white:Color.rgb(0x16171a),in:RoundedRectangle(cornerRadius:14))
                            }.buttonStyle(.plain).keyboardShortcut(.defaultAction).padding(.top,6)
                            Text(orbitText("Hesap açmadan bu Mac’te çalışabilirsin.","Use Orbit on this Mac without an account.")).font(.system(size:13)).foregroundStyle(.secondary)
                            Button(orbitText("Hesapla devam et","Continue with an account"),action:account)
                                .buttonStyle(.plain).font(.system(size:14,weight:.semibold)).padding(.top,2)
                            Spacer()
                        }.frame(width:336,height:500)
                        VStack(spacing:16){
                            InkSurface(state:InkDesign.timer.sample).offset(x:-35)
                            InkSurface(state:.timer(left:540,total:1500,running:true,caption:orbitText("Fizik","Physics"),study:true,rest:false,canSet:false)).offset(x:55)
                            InkSurface(state:InkDesign.music.sample).offset(x:-48)
                        }.allowsHitTesting(false).accessibilityHidden(true)
                            .shadow(color:.black.opacity(0.14),radius:13,y:10).scaleEffect(0.89).frame(width:448)
                    }
                }.frame(width:908,height:580).scaleEffect(scale).frame(width:proxy.size.width,height:proxy.size.height)
            }
        }.ignoresSafeArea()
    }
}
