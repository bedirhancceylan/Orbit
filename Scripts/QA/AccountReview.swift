import SwiftUI
import AppKit
@testable import Desk

private struct OfflineRelay: OrbitPeerRelay {
    func publish(_ packet:Packet) async throws { preconditionFailure("No live messages in account fixtures") }
    func listen(topics:[String],receive:@escaping Receiver) async throws { preconditionFailure("No live subscriptions in account fixtures") }
}

#if !ACCOUNT_REVIEW_BASELINE
private struct FormExample:View {
    let mode:LocalAdmission.Mode
    let profile:MacProfile
    let error:LocalAdmission.Field?
    @FocusState private var focus:LocalAdmission.Field?
    @Environment(\.colorScheme) private var scheme

    var body:some View {
        let fake=String(repeating:"•",count:16)
        let entry=LocalAdmission(first:profile.first,last:profile.last,email:profile.email,
                                 password:fake,confirmation:error == .confirmation ? String(fake.dropLast()):fake,remember:false)
        LocalAdmissionPanel(mode:mode,profile:mode == .create ? nil:profile,input:.constant(entry),focus:$focus,busy:false,
                            problem:error,issue:error.map{entry.message($0,mode:mode)} ?? "",
                            submit:{preconditionFailure("Static example")},changeRoute:{preconditionFailure("Static example")})
            .padding(.horizontal,30).frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(AdmissionColors(scheme:scheme).background)
            .tint(AdmissionColors(scheme:scheme).accent)
    }
}
#endif

#if !ORBIT_COMPONENT_REVIEW
@main
#endif
@MainActor enum AccountReview {
    static let env=ProcessInfo.processInfo.environment
    static let output=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
    static var count=0

    static func capture<Content:View>(_ view:Content, _ name:String, _ size:CGSize, dark:Bool, scale:Int) throws {
        try autoreleasepool {
            let root=view.frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(Color(nsColor:.windowBackgroundColor))
                .environment(\.colorScheme,dark ? .dark:.light)
                .environment(\.displayScale,CGFloat(scale))
                .environment(\.locale, Locale(identifier:OrbitLanguage.english ? "en_US":"tr_TR"))
            let host=NSHostingView(rootView:root)
            host.sizingOptions=[]
            let bounds=CGRect(origin:.zero,size:size)
            let window=NSWindow(contentRect:bounds,styleMask:[.borderless],backing:.buffered,defer:false)
            window.appearance=NSAppearance(named:dark ? .darkAqua:.aqua)
            window.isReleasedWhenClosed=false
            host.frame=bounds
            window.contentView=host
            defer {window.contentView=nil;window.close()}
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:.now+0.11)
            host.layoutSubtreeIfNeeded()
            guard let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width)*scale,pixelsHigh:Int(size.height)*scale,
                bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else {throw CocoaError(.fileWriteUnknown)}
            image.size=size
            host.cacheDisplay(in:host.bounds,to:image)
            guard let png=image.representation(using:.png,properties:[:]) else {throw CocoaError(.fileWriteUnknown)}
            try png.write(to:output.appendingPathComponent(name+".png"),options:.atomic)
            count+=1
            print(name, image.pixelsWide, image.pixelsHigh, png.count)
        }
    }

    static func prepare() throws -> String {
        setbuf(stdout,nil)
        guard CommandLine.arguments.count >= 2, let dir=env["ORBIT_TEST_ROOT"],dir==env["TMPDIR"],env["HOME"]==env["CFFIXED_USER_HOME"],
              let home=env["HOME"],home.hasPrefix(dir+"/") else {throw CocoaError(.fileReadNoPermission)}
        _=NSApplication.shared
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        return dir
    }

    static func main() throws {
        let dir=try prepare()
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:dir).appendingPathComponent("AccountReview/layout.json")))
        let prefs=UserDefaults(suiteName:"OrbitFixture."+UUID().uuidString)!
        let social=Community(focus:desk.focus,defaults:prefs,serviceURL:nil,circle:OrbitPeerCircle(relay:OfflineRelay(),vault:nil),
                             fetchOptions:{_ in preconditionFailure("No real providers in account fixtures")})
        let linked=Community(focus:desk.focus,defaults:prefs,serviceURL:"https://example.invalid",
                            circle:OrbitPeerCircle(relay:OfflineRelay(),vault:nil),
                            fetchOptions:{_ in CommunityResponse(version:1,inviteEnabled:true)})
        let methods=try CommunityMethods(CommunityResponse(version:1,inviteEnabled:true))
        let matrix=CommandLine.arguments.contains("--matrix")
        for english in [false,true] {
            OrbitLanguage.english=english
            for dark in [false,true] {
                for scale in [1,2] {
                    for long in [false,true] {
                        if !matrix && (scale != (long ? 2:1) || dark != (english != long)) {continue}
                        let suffix=(english ? "en":"tr")+"-"+(dark ? "dark":"light")+"-\(scale)x"+(long ? "-long":"")
                        let profile=MacProfile(first:long ? "Deniz Taylan Aksu":"Deniz",last:long ? "Örnek İkinci Adı Uzun":"Örnek",
                                              email:long ? "uzun.deniz.taylan.ornekdeneme+yerel.hesap@ogrenci.example.invalid":"deniz@example.invalid")
                        var remote=profile
                        remote.host=URL(string:"https://example.invalid")
                        remote.friendID="fixture"
                        func shot<Content:View>(_ view:Content,_ key:String,_ width:CGFloat,_ height:CGFloat) throws {
                            try capture(view,key+"-"+suffix,CGSize(width:width,height:height),dark:dark,scale:scale)
                        }
                        try shot(FirstLogin(desk:desk,social:social,stored:nil),"register",long ? 510:908,long ? 506:616)
                        try shot(FirstLogin(desk:desk,social:social,stored:profile),"login",510,long ? 465:616)
                        try shot(FirstLogin(desk:desk,social:social,stored:remote),"offline",510,long ? 506:616)
                        try shot(FirstLogin(desk:desk,social:linked,stored:remote),"linked",long ? 416:510,long ? 506:616)
                        try shot(FirstLogin(desk:desk,social:social,stored:nil,invalid:true),"blocked",510,long ? 380:616)
                        try shot(AccountForm(model:social,methods:methods).padding(24).background(Color(nsColor:.windowBackgroundColor)),"server",510,366)
                        try shot(CommunitySheet(desk:desk,model:social),"peers",374,385)
                        #if !ACCOUNT_REVIEW_BASELINE
                        let w:CGFloat=long ? 400:510
                        try shot(FormExample(mode:.reset,profile:profile,error:nil),"reset",w,525)
                        try shot(FormExample(mode:.create,profile:profile,error:.confirmation),"mismatch",w,545)
                        try shot(FormExample(mode:.signIn,profile:profile,error:.password),"incorrect",w,448)
                        #endif
                    }
                }
            }
        }
        precondition(!desk.hasStarted && desk.items.isEmpty && !FileManager.default.fileExists(atPath:desk.profileURL.path))
        precondition(!social.authenticated && social.circle.people.isEmpty)
        precondition(!linked.authenticated && linked.circle.people.isEmpty)
        print("PASS",count,"synthetic account windows")
    }
}
