import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import UserNotifications

private let orbitSignature:OSType=0x4F524254
final class OrbitKeys {
    private var handler:EventHandlerRef?
    private var key:EventHotKeyRef?
    private var token:UInt32=0
    private let signature:OSType
    init(_ signature:OSType=orbitSignature) {self.signature=signature}
    var call:(()->Void)?
    static let choices=[Int(kVK_ANSI_O),Int(kVK_ANSI_K),Int(kVK_ANSI_J),Int(kVK_ANSI_B),Int(kVK_Space)]
    static let names=["⌃⌥O","⌃⌥K","⌃⌥J","⌃⌥B","⌃⌥Space"]
    func replace(_ index:Int?)->Bool {
        guard let index else{stop();return true}
        guard Self.choices.indices.contains(index) else{return false}
        if handler==nil {
            var type=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
            let result=InstallEventHandler(GetApplicationEventTarget(),{_,event,ctx in
                guard let ctx, let event else{return OSStatus(eventNotHandledErr)}
                let owner=Unmanaged<OrbitKeys>.fromOpaque(ctx).takeUnretainedValue()
                var hit=EventHotKeyID()
                guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&hit)==noErr,
                      hit.signature==owner.signature, hit.id==owner.token else{return OSStatus(eventNotHandledErr)}
                owner.call?();return noErr
            },1,&type,Unmanaged.passUnretained(self).toOpaque(),&handler)
            guard result==noErr else{return false}
        }
        var fresh:EventHotKeyRef?
        let id=EventHotKeyID(signature:signature,id:token &+ 1)
        guard RegisterEventHotKey(UInt32(Self.choices[index]),UInt32(controlKey|optionKey),id,GetApplicationEventTarget(),0,&fresh)==noErr else{return false}
        if let key {UnregisterEventHotKey(key)}
        key=fresh;token=id.id
        return true
    }
    func stop(){
        if let key {UnregisterEventHotKey(key);self.key=nil}
        if let handler {RemoveEventHandler(handler);self.handler=nil}
    }
    deinit {stop()}
}
final class OrbitHubPanel:NSPanel {
    weak var owner:Desktop?
    /// The card that somebody was typing on.
    weak var card:DeskPanel?
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {false}
    override func cancelOperation(_ sender:Any?){owner?.closeHub(restore:true)}
    override func sendEvent(_ event:NSEvent){
        if event.type == .keyDown && event.keyCode==53 {cancelOperation(nil);return}
        super.sendEvent(event)
    }
    override func resignKey(){
        super.resignKey()
        DispatchQueue.main.async{[weak self] in
            guard let self,isVisible,!isKeyWindow,NSApp.keyWindow==nil,!NSApp.isActive else{return}
            owner?.closeHub()
        }
    }
}
extension Desktop: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,
      withCompletionHandler completionHandler:@escaping (UNNotificationPresentationOptions)->Void) {completionHandler([.banner])}
    @objc func statusAction(){
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control)==true {
            openMenu()
        } else if catalogInMenuBar && !hubIsVisible {
            bringBackCatalog()
        } else {toggleHub()}
    }
    func openMenu(){
        guard let button=status?.button else{return}
        closeHub()
        let menu=NSMenu()
        menuNeedsUpdate(menu)
        menu.popUp(positioning:nil,at:CGPoint(x:0,y:button.bounds.height+3),in:button)
    }
    func registerShortcuts(){
        hotkeys.call={ [weak self] in self?.toggleHub() }
        coverKeys.call={ [weak self] in self?.toggleCovering() }
        let free=[hotkeys.replace(board.shortcut),coverKeys.replace(preferences.coverShortcut)]
        if free.contains(false){ message=orbitText("Kısayol kullanımda. Ayarlar’dan değiştir.","Shortcut in use. Change it in Settings.") }
    }
    func toggleHub(){
        if let placement {placement.end(at:nil);return}
        if hubIsVisible {closeHub(restore:true);return}
        guard let screen=status?.button?.window?.screen ?? NSScreen.main else{return}
        prior=NSWorkspace.shared.frontmostApplication
        let area=screen.visibleFrame
        let size=CGSize(width:min(area.width-14,692),height:min(area.height-14,582))
        let mid=status?.button?.window?.frame.midX ?? area.midX
        let origin=constrained(.init(x:mid-size.width/2,y:area.maxY-size.height-6),size:size,to:area)
        let panel=OrbitHubPanel(contentRect:CGRect(origin:origin,size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.owner=self;panel.isReleasedWhenClosed=false
        panel.backgroundColor = .clear; panel.isOpaque=false
        panel.hasShadow=true;panel.hidesOnDeactivate=false
        panel.level = .popUpMenu
        panel.collectionBehavior=[.transient,.moveToActiveSpace,.fullScreenAuxiliary]
        let host=NSHostingView(rootView:OrbitHub(desk:self))
        host.sizingOptions=[]
        panel.contentView=host
        panel.card=NSApp.keyWindow as? DeskPanel
        hub=panel;panel.makeKeyAndOrderFront(nil)
    }
    func closeHub(restore:Bool=false){
        guard let panel=hub else{return}
        let owned=panel.isKeyWindow
        hub=nil
        panel.orderOut(nil);panel.contentView=nil;panel.close()
        // An app that is in front already cannot be activated. It gets its keys back without that.
        if restore,owned {
            if let card=panel.card,card.isVisible {card.makeKey()}
            else if !DeskPanel.returnKeys(),NSApp.isActive,let prior,prior.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                prior.activate(options:[])
            }
        }
        prior=nil
    }
    func settings() {
        guard !quitting,!isDesktopIdle else{return}
        if let window,window.isVisible,!catalogInMenuBar {
            closeHub()
            window.makeKeyAndOrderFront(nil)
            settingsVisible=true
            return
        }
        guard let screen=hub?.screen ?? status?.button?.window?.screen ?? preferredDisplay else{return}
        if let panel=settingsPanel {panel.makeKeyAndOrderFront(nil);return}
        let anchor=hub?.frame ?? status?.button?.window?.frame
        closeHub()
        let size=CGSize(width:512,height:min(622,max(1,screen.visibleFrame.height-20)))
        let panel=CardPanel(desk:self,cardID:nil,size:size,anchor:anchor ?? .zero,area:screen.visibleFrame)
        let host=NSHostingView(rootView:OrbitSettings(desk:self,independent:true).ignoresSafeArea())
        host.sizingOptions=[]
        panel.title=orbitText("Orbit Ayarları","Orbit Settings")
        panel.contentView=host
        if anchor==nil {panel.center()}
        settingsPanel=panel
        panel.makeKeyAndOrderFront(nil)
    }
    func closeSettings() {
        guard let panel=settingsPanel else{settingsVisible=false;return}
        settingsPanel=nil
        panel.delegate=nil
        panel.contentView=nil
        panel.close()
        panel.restoreCaller()
    }
    func about(){
        closeHub()
        NSApp.activate(ignoringOtherApps:true)
        NSApp.orderFrontStandardAboutPanel(options:[.applicationName:"Orbit",.applicationVersion:ReleaseOffer.installed,.version:"",.credits:NSAttributedString(string:orbitText("Mac için masaüstü widget’ları","Desktop widgets for Mac"))])
    }
    func help(){
        let alert=NSAlert()
        alert.messageText=orbitText("Orbit Yardımı","Orbit Help")
        alert.informativeText=orbitText("""
        Sarı düğme veya ⌘M kataloğu menü çubuğuna küçültür. Yörüngeye tıklayarak geri getir. Diğer zamanlarda tıklama Hub’ı, sağ tıklama menüyü açar. Katalog için ⌘F ile ara, oklarla ilerle ve Return ile seç.

        Katalogdan veya masaüstü kartından tutup sürükle. Aynı boydaki iki kartı düzenleme modunda üst üste getirip yığın oluştur. Escape değişiklikleri geri alır.

        Sayaca dakika, dk:sn veya sa:dk:sn yaz. Ders Odak’ta konu yaz ve süreyi başlat. Geçmiş düğmesinden her günün konularına ve oturumlarına ulaş. Bilgisayar uyuduğunda odak duraklar.
        ""","""
        Use the yellow button or ⌘M to minimize to the menu bar. Click the orbit to restore the catalog. Otherwise click for the Hub or right click for commands. Use ⌘F, arrows and Return in the catalog.

        Drag a card from the catalog or move it on the desktop. Overlap equally sized cards in edit mode to stack. Escape cancels edits.

        Enter minutes, m:ss or h:mm:ss. In Study Focus, enter a topic and start the timer. Open History to see each day by topic and session. Sleep pauses focus.
        """)
        alert.runInFront()
    }
}
private struct LimitAccountSettings:View {
    @ObservedObject var model:LimitSession
    @State private var confirm=false
    var body:some View {
        if model.connected {
            HStack {
                Label(orbitText("\(model.provider.name) bağlı","\(model.provider.name) connected"),systemImage:"checkmark.circle")
                Spacer()
                Button(orbitText("Çıkış yap…","Sign out…")){confirm=true}.buttonStyle(ShellButton()).disabled(model.busy)
            }.alert(model.provider.signOutQuestion,isPresented:$confirm){
                Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
                Button(orbitText("Çıkış yap","Sign out"),role:.destructive){model.perform(.logout)}
            } message:{
                Text(model.provider.signOutNote)
            }
            if let failure=model.failure {Text(failure.message(for:model.provider)).font(ShellStyle.note).foregroundStyle(.secondary)}
        }
    }
}
struct OrbitSettings:View {
    @ObservedObject var desk:Desktop
    @Environment(\.colorScheme) private var scheme
    @AppStorage(ActiveCount.declined) private var uncounted=false
    @State private var shortcutConflict=false
    @State private var coverConflict=false
    @State private var loginError=false
    @State private var signOutError=false
    @State private var login:SMAppService.Status
    private let fixture:Bool
    private let independent:Bool
    private func close() {if independent {desk.closeSettings()} else {desk.settingsVisible=false}}
    private var style:ShellStyle {ShellStyle(scheme)}
    init(desk:Desktop,login:SMAppService.Status?=nil,independent:Bool=false) {
        self.independent=independent
        self.desk=desk
        fixture=login != nil
        _login=State(initialValue:login ?? SMAppService.mainApp.status)
    }
    private var shortcuts:Binding<Int> {
        Binding(get:{desk.board.shortcut ?? -1},set:{index in
            let option=index<0 ? nil:index
            guard option != desk.board.shortcut,desk.writable,!fixture else{return}
            guard option==nil || option != desk.preferences.coverShortcut,desk.hotkeys.replace(option) else {shortcutConflict=true;return}
            shortcutConflict=false
            desk.board.shortcut=option
            desk.save()
        })
    }
    private var coverShortcut:Binding<Int> {
        Binding(get:{desk.preferences.coverShortcut ?? -1},set:{index in
            let option=index<0 ? nil:index
            guard option != desk.preferences.coverShortcut,desk.writable,!fixture else{return}
            guard option==nil || option != desk.board.shortcut,desk.coverKeys.replace(option) else {coverConflict=true;return}
            coverConflict=false
            desk.preferences.coverShortcut=option
            desk.save()
        })
    }
    private func setLogin(_ enabled:Bool) {
        guard !fixture else{return}
        do {
            if enabled {try SMAppService.mainApp.register()}
            else {try SMAppService.mainApp.unregister()}
            loginError=false
        } catch {loginError=true}
        login=SMAppService.mainApp.status
    }
    private var general:some View {
        ShellGroup(title:orbitText("Genel","General")) {
            let language=orbitText("Dil","Language")
            ShellRow(title:language) {
                Picker(language,selection:Binding(get:{desk.board.languageChoice},set:desk.selectLanguage)) {
                    ForEach(OrbitLanguageChoice.allCases){choice in Text(choice.name).tag(choice)}
                }.labelsHidden().disabled(!desk.writable)
            }
            Divider()
            let shortcut=orbitText("Hızlı erişim kısayolu","Quick access shortcut")
            ShellRow(title:shortcut) {
                Picker(shortcut,selection:shortcuts) {
                    Text(orbitText("Kapalı","Off")).tag(-1)
                    ForEach(OrbitKeys.names.indices,id:\.self) {i in Text(OrbitKeys.names[i]).tag(i)}
                }.labelsHidden().disabled(!desk.writable)
            }
            if shortcutConflict {
                Label(orbitText("Kısayol kullanımda. Önceki seçim korundu.","Shortcut unavailable. Previous shortcut kept."),
                      systemImage:"exclamationmark.circle").foregroundStyle(style.warning)
            }
            Divider()
            let title=orbitText("Girişte Orbit’i aç","Launch Orbit at login")
            ShellRow(title:title) {
                Toggle(title,isOn:Binding(get:{login == .enabled},set:setLogin)).labelsHidden()
                    .toggleStyle(.switch).disabled(login == .requiresApproval)
            }
            if loginError || login == .requiresApproval {
                Label(loginError ? orbitText("Giriş öğesi değiştirilemedi.","Login item could not be changed."):
                    orbitText("Sistem Ayarları’nda onay bekliyor.","Waiting for approval in System Settings."),
                      systemImage:loginError ? "exclamationmark.triangle":"clock")
                    .foregroundStyle(style.warning).fixedSize(horizontal:false,vertical:true)
                Button(orbitText("Sistem Ayarları’nı aç","Open System Settings")) {
                    if !fixture {SMAppService.openSystemSettingsLoginItems()}
                }.buttonStyle(ShellButton(.quiet))
            }
        }
    }
    private var appearance:some View {
        ShellGroup(title:orbitText("Görünüm","Appearance")) {
            Text(orbitText("Varsayılan stil","Default style")).foregroundStyle(style.muted)
            ShellFinishPicker(selection:Binding(get:{desk.preferences.style},set:{value in
                guard value != desk.preferences.style else{return}
                desk.changeDefaults{desk.preferences.style=value}
            }))
            Divider()
            ShellScalePicker(selection:desk.preferences.scale) {value in
                guard value != desk.preferences.scale else{return}
                desk.changeDefaults{desk.preferences.scale=value}
            }
            if let style=desk.current.style {
                ShellRow(title:desk.current.title) {Text(style.surfaceName).foregroundStyle(self.style.muted)}
            }
            if let scale=desk.current.scale {
                ShellRow(title:desk.current.title) {Text(OrbitFormat.current.percent(scale*100)).foregroundStyle(style.muted)}
            }
        }.disabled(!desk.writable)
    }
    private var placement:some View {
        ShellGroup(title:orbitText("Yerleşim","Placement")) {
            Toggle(orbitText("Taşırken kartları birbirine hizala","Align cards with each other while moving"),
                   isOn:Binding(get:{desk.alignsCards},set:desk.setAlignsCards))
                .toggleStyle(.switch)
            Text(orbitText("Kart, yakındaki bir kenara veya eşit boşluğa gelince oraya oturur. ⌘ basılıyken serbest taşınır.",
                           "A card settles on a nearby edge or an equal distance. Hold ⌘ to move it freely."))
                .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            Divider()
            IconProtectionControls(model:desk.iconProtection,desk:desk)
            Divider()
            Toggle(orbitText("Dosyalar taşındığında kartları otomatik kaydır","Move cards automatically when files move"),
                   isOn:Binding(get:{desk.preferences.autoMoveWidgets == true},set:desk.setAutoMoveWidgets))
                .toggleStyle(.switch)
            if desk.preferences.autoMoveWidgets==true {
                Text(orbitText("Finder konumları doğruladığında yalnızca simgeyle çakışan, kilidi açık kartlar geçici olarak kayar. Yer açıldığında eski konumlarına dönerler.",
                               "Once Finder confirms icon positions, only overlapping unlocked cards move temporarily. They return when the space clears."))
                    .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            }
        }.disabled(!desk.writable)
    }
    private var presenting:some View {
        ShellGroup(title:orbitText("Sunum","Presenting")) {
            let cover=orbitText("Kişisel kartları ört","Cover private cards")
            ShellRow(title:cover) {
                Toggle(cover,isOn:Binding(get:{desk.isCovering},set:{if !fixture {desk.setCovering($0)}})).labelsHidden().toggleStyle(.switch)
            }
            Text(Desktop.coverLimit).foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            Divider()
            let shortcut=orbitText("Örtme kısayolu","Cover shortcut")
            ShellRow(title:shortcut) {
                Picker(shortcut,selection:coverShortcut) {
                    Text(orbitText("Kapalı","Off")).tag(-1)
                    ForEach(OrbitKeys.names.indices,id:\.self) {i in Text(OrbitKeys.names[i]).tag(i)}
                }.labelsHidden().disabled(!desk.writable)
            }
            if coverConflict {
                Label(orbitText("Kısayol kullanımda. Önceki seçim korundu.","Shortcut unavailable. Previous shortcut kept."),
                      systemImage:"exclamationmark.circle").foregroundStyle(style.warning)
            }
            Divider()
            Text(orbitText("Notlar, pano, dosyalar, takvim, görevler, yakınlar ve hesaplar örtülür, sayaçlar açık kalır. Bir kartın seçimini sağ tık menüsündeki Sunumda ört ile değiştir.",
                           "Notes, clipboard, files, calendar, tasks, close friends and accounts are covered, timers stay in view. Right-click a card and use Cover while presenting to change it."))
                .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func signOut(_ local:MacProfile) {
        guard !fixture else{return}
        // Do not revoke a remembered login if we already know quitting
        // would drop a pending edit or if the profile has since changed.
        guard desk.saveIssue==nil else {signOutError=true;return}
        desk.flush()
        guard desk.saveIssue==nil,(try? MacProfile.read(desk.profileURL))==local else {signOutError=true;return}
        var locked=local
        locked.remembered=nil
        locked.device=nil
        do {
            try locked.save(desk.profileURL)
            OrbitSessionVault.remove(MacProfile.localKey)
            NSApp.terminate(nil)
        } catch {signOutError=true}
    }
    private var privacy:some View {
        ShellGroup(title:orbitText("Gizlilik","Privacy")) {
            Text(orbitText("Bildirimler ve veri izinleri kart ayarlarından açılır. Pano geçmişi yalnız bellekte tutulur.",
                           "Manage notifications and data access in each card’s settings. Clipboard history stays in memory."))
                .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            Button(orbitText("Yakınlar ve hesap…","Close friends and account…")){
                desk.settingsVisible=false
                DispatchQueue.main.async {desk.showCommunity()}
            }.buttonStyle(ShellButton())
            LimitAccountSettings(model:.shared)
            LimitAccountSettings(model:.claude)
            Divider()
            let count=orbitText("Etkin kurulum sayımına katıl","Take part in the count of active installations")
            ShellRow(title:count) {
                Toggle(count,isOn:Binding(get:{!uncounted},set:{if !fixture {uncounted = !$0}})).labelsHidden().toggleStyle(.switch)
            }
            Text(orbitText("Orbit günde, haftada ve ayda bir kez GitHub’dan küçük bir dosyayı ister, GitHub isteği sayar. Ad, hesap, cihaz kimliği veya ayar gönderilmez. GitHub, her indirmede olduğu gibi isteğin IP adresini görür.",
                           "Once a day, a week and a month Orbit asks GitHub for a small file, and GitHub counts the request. No name, account, device number or setting is sent. GitHub sees the IP address of the request, as with every download."))
                .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            if let local=try? MacProfile.read(desk.profileURL),local.host==nil {
                Divider()
                Button(orbitText("Yerel oturumu kapat ve Orbit’ten çık","Sign out locally and quit Orbit")) {signOut(local)}
                    .buttonStyle(ShellButton())
                if signOutError {
                    Label(orbitText("Oturum kapatılamadı. Disk erişimini kontrol et.","Couldn’t sign out. Check disk access."),
                          systemImage:"exclamationmark.triangle").foregroundStyle(style.danger)
                }
            }
        }
    }
    var body:some View {
        VStack(spacing:0) {
            ShellHeading(title:orbitText("Orbit Ayarları","Orbit Settings")) {
                Button(orbitText("Bitti","Done")) {close()}
                    .buttonStyle(ShellButton(.primary)).keyboardShortcut(.defaultAction)
            }
            ScrollView {
                VStack(alignment:.leading,spacing:24) {
                    general
                    appearance
                    placement
                    presenting
                    privacy
                    HStack(spacing:12) {
                        Button(orbitText("Orbit Hakkında","About Orbit")){desk.about()}
                        Button(orbitText("Yardım","Help")){desk.help()}
                    }.buttonStyle(ShellButton(.quiet))
                }.padding(.horizontal,CardLook.inset).padding(.bottom,CardLook.inset)
            }
        }.frame(width:512,height:independent ? nil:min(622,max(320,(desk.window?.contentLayoutRect.height ?? 674)-38)))
            .background(style.window).foregroundStyle(style.text).tint(style.accent)
            .onExitCommand {close()}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
                if !fixture {login=SMAppService.mainApp.status}
            }
    }
}
extension Desktop {
    /// Changes the general style or scale for the whole group.
    func changeDefaults(_ change:()->Void) {
        joinDefaults()
        let scales=board.profiles.map {$0.scale ?? preferences.scale}
        change()
        // Starter cards that did not fit are smaller than the general scale. Another style must not let them grow.
        let resized=zip(board.profiles,scales).filter {($0.scale ?? preferences.scale) != $1}.map {$0.0.id}
        refreshDefaults(resized:Set(resized))
    }
    /// Up to build 130 a tool kept the scale it was added with and stayed behind when the
    /// group changed. One that still stands on the general value has never chosen another.
    /// Asked only once: later the general value can come to stand on one that a card chose.
    private func joinDefaults() {
        guard preferences.toolsJoined != true else{return}
        preferences.toolsJoined=true
        for p in current.placements {
            guard let t=item(p.id),t.panel==nil else{continue}
            if !t.followsStyle && t.finish==defaultStyle {t.followsStyle=true}
            if !t.followsScale && t.scale==defaultScale {t.followsScale=true}
        }
        func joined(_ old:OrbitProfile)->OrbitProfile {
            var profile=old
            for n in profile.placements.indices {
                guard let t=item(profile.placements[n].id),t.panel==nil else{continue}
                if profile.placements[n].finish==profile.style ?? preferences.style {profile.placements[n].followsStyle=true}
                if profile.placements[n].scale==profile.scale ?? preferences.scale {profile.placements[n].followsScale=true}
            }
            return profile
        }
        for i in board.profiles.indices where board.profiles[i].id != board.active {board.profiles[i]=joined(board.profiles[i])}
        // A tool that "Undo layout" brings back would otherwise stay behind for good.
        if let undo=board.undo {board.undo=joined(undo)}
    }
    private func refreshDefaults(resized:Set<UUID>) {
        for p in current.placements {
            guard let t=item(p.id) else{continue}
            if t.followsStyle && t.finish != defaultStyle {t.finish=defaultStyle}
            if resized.contains(current.id) && t.followsScale && t.scale != defaultScale {t.scale=defaultScale}
        }
        var next=board
        for i in next.profiles.indices where resized.contains(next.profiles[i].id) {
            let scale=next.profiles[i].scale ?? preferences.scale
            for n in next.profiles[i].placements.indices where next.profiles[i].placements[n].followsScale {
                next.profiles[i].placements[n].scale=scale
            }
        }
        board=next
        save()
    }
}
