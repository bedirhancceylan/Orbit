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
                      hit.signature==orbitSignature, hit.id==owner.token else{return OSStatus(eventNotHandledErr)}
                owner.call?();return noErr
            },1,&type,Unmanaged.passUnretained(self).toOpaque(),&handler)
            guard result==noErr else{return false}
        }
        var fresh:EventHotKeyRef?
        let id=EventHotKeyID(signature:orbitSignature,id:token &+ 1)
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
        if !hotkeys.replace(board.shortcut){ message=orbitText("Kısayol kullanımda. Ayarlar’dan değiştir.","Shortcut in use. Change it in Settings.") }
    }
    func toggleHub(){
        if let placement {placement.end(at:nil);return}
        if hubIsVisible {closeHub(restore:true);return}
        guard let screen=status?.button?.window?.screen ?? NSScreen.main else{return}
        prior=NSWorkspace.shared.frontmostApplication
        let area=screen.visibleFrame
        let size=CGSize(width:min(area.width-14,560),height:min(area.height-14,430))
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
        hub=panel;panel.makeKeyAndOrderFront(nil)
    }
    func closeHub(restore:Bool=false){
        guard let panel=hub else{return}
        let owned=panel.isKeyWindow
        hub=nil
        panel.orderOut(nil);panel.contentView=nil;panel.close()
        if restore,owned,NSApp.isActive,let prior,prior.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            prior.activate(options:[])
        }
        prior=nil
    }
    func settings(){show();settingsVisible=true}
    func about(){
        closeHub()
        NSApp.activate(ignoringOtherApps:true)
        NSApp.orderFrontStandardAboutPanel(options:[.applicationName:"Orbit",.applicationVersion:(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "4.1.0"),.credits:NSAttributedString(string:orbitText("Mac için masaüstü widget’ları","Desktop widgets for Mac"))])
    }
    func help(){
        let alert=NSAlert()
        alert.messageText=orbitText("Orbit Yardımı","Orbit Help")
        alert.informativeText=orbitText("""
        Sarı düğme veya ⌘M kataloğu menü çubuğuna küçültür. Yörüngeye tıklayarak geri getir. Diğer zamanlarda tıklama Hub’ı, sağ tıklama menüyü açar. Katalog için ⌘F ile ara, oklarla ilerle ve Return ile seç.

        Katalogdan veya masaüstü kartından tutup sürükle. Aynı boydaki iki kartı düzenleme modunda üst üste getirip yığın oluştur. Escape değişiklikleri geri alır.

        Timer’a dakika, dk:sn veya sa:dk:sn yaz. Ders Odak’ta konu yaz ve süreyi başlat. Geçmiş düğmesinden her günün konularına ve oturumlarına ulaş. Bilgisayar uyuduğunda odak duraklar.
        ""","""
        Use the yellow button or ⌘M to minimize to the menu bar. Click the orbit to restore the catalog. Otherwise click for the Hub or right click for commands. Use ⌘F, arrows and Return in the catalog.

        Drag a card from the catalog or move it on the desktop. Overlap equally sized cards in edit mode to stack. Escape cancels edits.

        Enter minutes, m:ss or h:mm:ss. In Study Focus, enter a topic and start the timer. Open History to see each day by topic and session. Sleep pauses focus.
        """)
        NSApp.activate(ignoringOtherApps:true);alert.runModal()
    }
}
private struct LimitAccountSettings:View {
    @ObservedObject private var model=LimitSession.shared
    @State private var confirm=false
    var body:some View {
        if model.connected {
            HStack {
                Label(orbitText("Codex bağlı","Codex connected"),systemImage:"checkmark.circle")
                Spacer()
                Button(orbitText("Çıkış yap…","Sign out…")){confirm=true}.disabled(model.busy)
            }.alert(orbitText("Orbit’teki Codex oturumu kapatılsın mı?","Sign out of Codex in Orbit?"),isPresented:$confirm){
                Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
                Button(orbitText("Çıkış yap","Sign out"),role:.destructive){model.perform(.logout)}
            } message:{
                Text(orbitText("Bu Mac’teki tüm Orbit kartları bağlantıyı kesecek. Editöründeki oturum açık kalır.","Disconnect all Orbit widgets on this Mac. Your editor stays signed in."))
            }
            if let failure=model.failure {Text(failure.message).font(.caption).foregroundStyle(.secondary)}
        }
    }
}
struct OrbitSettings:View {
    @ObservedObject var desk:Desktop
    @State private var status=""
    @State private var login=SMAppService.mainApp.status
    var body:some View {
        VStack(spacing:0) {
            HStack { Text(orbitText("Orbit Ayarları","Orbit Settings")).font(.title2.bold());Spacer()
                Button(orbitText("Bitti","Done")){desk.settingsVisible=false}.keyboardShortcut(.defaultAction) }.padding(20)
            Form {
                Section(orbitText("Genel","General")){
                    Picker(orbitText("Dil","Language"),selection:Binding(get:{desk.board.english},set:{v in OrbitLanguage.english=v;desk.board.english=v;desk.save()})){
                        Text("Türkçe").tag(false);Text("English").tag(true)
                    }
                    Picker(orbitText("Hub kısayolu","Hub shortcut"),selection:Binding(get:{desk.board.shortcut ?? -1},set:{ index in
                        let option=index<0 ? nil:index
                        guard option != desk.board.shortcut else{return}
                        if desk.hotkeys.replace(option) {desk.board.shortcut=option;desk.save();status=""}
                        else {status=orbitText("Kısayol kullanımda. Önceki seçim korundu.","Shortcut unavailable. Previous shortcut kept.")}
                    })){
                        Text(orbitText("Kapalı","Off")).tag(-1)
                        ForEach(OrbitKeys.names.indices,id:\.self){i in Text(OrbitKeys.names[i]).tag(i)}
                    }
                    Toggle(orbitText("Girişte Orbit’i aç","Launch Orbit at login"),isOn:Binding(get:{login == .enabled || login == .requiresApproval},set:{on in
                        do {if on {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()};status=""}
                        catch {status=orbitText("Giriş öğesi değiştirilemedi.","Login item could not be changed.")}
                        login=SMAppService.mainApp.status
                    }))
                    if login == .requiresApproval {Text(orbitText("Sistem Ayarları’nda onay bekliyor.","Waiting for approval in System Settings."))}
                    if !status.isEmpty {Text(status).foregroundStyle(.orange)}
                }
                Section(orbitText("Yerleşim","Placement")) {
                    IconProtectionControls(model:desk.iconProtection,desk:desk)
                    Toggle(orbitText("Dosyalar taşındığında widget’ları otomatik kaydır",
                                     "Move widgets automatically when files move"),
                           isOn:Binding(get:{desk.preferences.autoMoveWidgets == true},set:desk.setAutoMoveWidgets))
                        .disabled(!desk.writable)
                    Text(orbitText("Finder konumları doğruladığında yalnızca simgeyle çakışan, kilidi açık kartlar geçici olarak kayar. Yer açıldığında eski konumlarına dönerler.",
                                   "Once Finder confirms icon positions, only overlapping unlocked widgets move temporarily. They return when the space clears."))
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
                Section(orbitText("Görünüm","Appearance")){
                    Picker(orbitText("Varsayılan stil","Default style"),selection:$desk.preferences.style){
                        ForEach(Finish.surfaces,id:\.self){Text($0.surfaceName).tag($0)}
                    }.onChange(of:desk.preferences.style){_,_ in desk.refreshDefaults()}
                    Picker(orbitText("Ölçek","Scale"),selection:$desk.preferences.scale){
                        ForEach(Metrics.scales,id:\.self){Text("%\(Int(($0*100).rounded()))").tag($0)}
                    }.onChange(of:desk.preferences.scale){_,_ in desk.refreshDefaults()}
                }
                Section(orbitText("Gizlilik","Privacy")){
                    LimitAccountSettings()
                    if let local=try? MacProfile.read(desk.profileURL),local.host==nil {
                        Button("Yerel oturumu kapat ve Orbit’ten çık") {
                            var locked=local
                            locked.remembered=nil
                            do {
                                try locked.save(desk.profileURL)
                                OrbitSessionVault.remove(MacProfile.localKey)
                                NSApp.terminate(nil)
                            } catch {status="Oturum kapatılamadı. Disk erişimini kontrol et."}
                        }
                    }
                    Button(desk.social.origin == nil ? orbitText("Arkadaşlar için sunucu bağla…","Connect a friends server…") : orbitText("Hesap ve arkadaşlar…","Account and friends…")){
                        desk.showCommunity()
                    }
                    Text(orbitText("Bildirimler ve veri izinleri ilgili widget’ın ayarlarından ayrı ayrı açılır. Pano geçmişi yalnız bellekte tutulur.","Notifications and data access are enabled individually in each widget. Clipboard history stays in memory.")).font(.callout)
                    HStack {Button(orbitText("Orbit Hakkında","About Orbit")){desk.about()};Button(orbitText("Yardım","Help")){desk.help()}}
                }
            }.formStyle(.grouped)
        }.frame(width:486,height:510)
    }
}
extension Desktop {
    func refreshDefaults() {
        for p in current.placements {
            guard let t=item(p.id) else{continue}
            if t.followsStyle && t.finish != defaultStyle {t.finish=defaultStyle}
            if t.followsScale && t.scale != defaultScale {t.scale=defaultScale}
        }
        var next=board
        for i in next.profiles.indices {
            let scale=next.profiles[i].scale ?? preferences.scale
            for n in next.profiles[i].placements.indices where next.profiles[i].placements[n].followsScale {
                next.profiles[i].placements[n].scale=scale
            }
        }
        board=next
        save()
    }
}
