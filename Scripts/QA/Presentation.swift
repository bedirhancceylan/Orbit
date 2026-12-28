import AppKit
import SwiftUI
import Combine

/// Run in its own short-lived process. Send actions only to the windows and
/// status item created by this test. No Accessibility or screen capture needed.
extension TimerSmoke {
    static func presentation() throws {
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        let file=LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var record=PanelID.timer.record()
        record.timer.tone = .silent
        record.timer.start(minutes:90,at:Date())
        try file.save([record])
        let desk=Desktop(file:file)
        let event=NSAppleEventDescriptor(eventClass:AEEventClass(kCoreEventClass),eventID:AEEventID(kAEOpenApplication),targetDescriptor:nil,returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        try require(!Desktop.backgroundLaunch(event),"Kullanıcı açılışı ön planda")
        event.setParam(NSAppleEventDescriptor(boolean:true),forKeyword:AEKeyword(keyAELaunchedAsLogInItem))
        try require(Desktop.backgroundLaunch(event),"Giriş öğesi sessiz")
        let service=NSAppleEventDescriptor(eventClass:AEEventClass(kCoreEventClass),eventID:AEEventID(kAEOpenApplication),targetDescriptor:nil,returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        service.setParam(NSAppleEventDescriptor(enumCode:OSType(keyAELaunchedAsServiceItem)),forKeyword:AEKeyword(keyAEPropData))
        try require(Desktop.backgroundLaunch(service),"Servis açılışı sessiz")
        // Observe the transition itself. Under load the first queued check
        // may run after the entire 1.62-second animation has already ended.
        var startedOpening=false
        let opening=desk.$opening.compactMap{$0}.sink{_ in startedOpening=true}
        defer {opening.cancel()}
        app.delegate=desk
        var failure:Error?
        var started=false
        // AppKit delivers the initial open event in NSApplication.run(), not
        // in a bare RunLoop. Wait until the delegate has installed its menus.
        @MainActor func exercise() {
            guard !started else{return}
            started=true
            Task { @MainActor in
                do {try await checkWindow(app,desk,record,startedOpening:startedOpening)}
                catch {failure=error}
                app.stop(nil)
                if let wake=NSEvent.otherEvent(with:.applicationDefined,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,subtype:0,data1:0,data2:0) {
                    app.postEvent(wake,atStart:true)
                }
            }
        }
        let token=NotificationCenter.default.addObserver(forName:NSApplication.didFinishLaunchingNotification,object:app,queue:.main){_ in
            DispatchQueue.main.async {exercise()}
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+4) {exercise()}
        app.run()
        NotificationCenter.default.removeObserver(token)
        desk.closeLibrary()
        desk.applicationWillTerminate(Notification(name:NSApplication.willTerminateNotification))
        app.delegate=nil
        for path in [file.url,file.backup,file.staged,file.url.appendingPathExtension("lock")] {
            try? FileManager.default.removeItem(at:path)
        }
        if let failure {throw failure}
    }

    static func checkWindow(_ app:NSApplication,_ desk:Desktop,_ record:Desk.Record,startedOpening:Bool) async throws {
        guard let win=desk.window as? CatalogWindow,let status=desk.status?.button,
            let panel=desk.panels[record.id],let yellow=win.standardWindowButton(.miniaturizeButton)
        else { throw Failure(description:"Katalog=\(desk.window != nil) sayaç=\(desk.panels.count) menü=\(desk.status != nil) hata=\(desk.failure ?? "yok")") }
        let run=panel.tile.timer.runID
        let initial=panel.tile.timer.remaining(at:.now)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            try require(startedOpening,"Elle açılışta yörünge animasyonu başlatıldı")
        }
        try await Task.sleep(for:.milliseconds(140))
        try require(win.isVisible && app.activationPolicy() == .regular && status.window != nil,"Katalog ön planda, Dock politikası regular, menü öğesi görünür")
        try await Task.sleep(for:.seconds(OrbitLaunchFrame.duration+0.4))
        try require(desk.opening==nil,"Açılış görünümü ve animasyon zaman çizelgesi kaldırıldı")
        desk.query="sayac";desk.editing=panel.tile
        let view=win.contentView
        try require(win.isMiniaturizable && yellow.target === win && yellow.action == #selector(NSWindow.performMiniaturize(_:)),"Sarı düğme katalog penceresine bağlı")
        if yellow.isEnabled {
            yellow.performClick(nil)
            print("Sarı düğme · performClick")
        } else {
            // System presentation modes can disable the standard traffic light
            // for every app. Exercise its actual target without changing macOS.
            guard app.currentSystemPresentationOptions.contains(.hideDock) else {
                throw Failure(description:"Sarı düğme beklenmedik şekilde pasif")
            }
            try require(yellow.sendAction(yellow.action,to:yellow.target),"Sistem Dock’u gizliyor. Sarı düğmenin eylemi doğrudan gönderildi.")
        }
        try await Task.sleep(for:.milliseconds(140))
        print("Sarı düğme · menü=\(desk.catalogInMenuBar) görünür=\(win.isVisible) küçük=\(win.isMiniaturized) accessory=\(app.activationPolicy() == .accessory)")
        try require(desk.catalogInMenuBar && !win.isVisible && !win.isMiniaturized && app.activationPolicy() == .accessory,
                    "Sarı düğme, Dock’ta küçültülmüş pencere bırakmadan accessory moduna geçti")
        try require(status.window != nil && panel.isVisible && panel.tile.timer.runID==run,"Menü, masaüstü ve aynı Timer etkin")
        desk.statusAction()
        try await Task.sleep(for:.milliseconds(140))
        try require(win.isVisible && desk.window===win && win.contentView===view && desk.editing===panel.tile && desk.query=="sayac" &&
                    app.activationPolicy() == .regular && desk.opening==nil,"Tek tıkla aynı katalog, seçim ve arama geri geldi")
        guard let key=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.command,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,characters:"m",charactersIgnoringModifiers:"m",isARepeat:false,keyCode:46)
        else {throw Failure(description:"⌘M")}
        try require(win.performKeyEquivalent(with:key) && desk.catalogInMenuBar,"⌘M aynı küçültme yolunu kullanıyor")
        _=desk.applicationShouldHandleReopen(app,hasVisibleWindows:true)
        try await Task.sleep(for:.milliseconds(140))
        try require(!desk.catalogInMenuBar && win.isVisible && desk.editing===panel.tile && !desk.hubIsVisible,"Uygulamayı tekrar açmak aynı pencereyi geri getiriyor")
        guard let item=app.mainMenu?.items.compactMap({$0.submenu}).flatMap({$0.items}).first(where:{$0.keyEquivalent=="m"}),
              let action=item.action else{throw Failure(description:"Pencere menüsünde ⌘M eksik")}
        try require(app.sendAction(action,to:item.target,from:item) && desk.catalogInMenuBar,"Pencere menüsü aynı kataloğu küçülttü")
        desk.statusAction()
        win.parkAfterFullScreen=true
        desk.windowDidFailToExitFullScreen(win)
        try require(win.isVisible && !win.parkAfterFullScreen,"Tam ekrandan çıkılamazsa gizleme isteği iptal ediliyor")
        win.parkAfterFullScreen=true
        desk.windowDidExitFullScreen(Notification(name:NSWindow.didExitFullScreenNotification,object:win))
        try require(desk.catalogInMenuBar && !win.isVisible && !win.parkAfterFullScreen,"Tam ekrandan çıkış bildirimi sonrasında küçültme")
        desk.statusAction()
        desk.show(preserveSelection:true,animateLaunch:true)
        let early=desk.opening
        win.miniaturize(nil)
        try require(!win.isVisible && desk.opening==nil,"Animasyon sırasında küçültme animasyonu iptal etti")
        desk.statusAction()
        desk.show(preserveSelection:true,animateLaunch:true)
        if let early {
            desk.dismissOpening(early)
            try require(desk.opening != nil && desk.opening != early,"Eski açılışın bitişi yeni oynatmayı etkilemiyor")
        }
        desk.dismissOpening()
        for _ in 0..<5 {
            win.performMiniaturize(nil)
            desk.statusAction()
            try await Task.sleep(for:.milliseconds(140))
        }
        try require(desk.window===win && panel.tile.timer.runID==run && panel.tile.timer.remaining(at:.now)<initial && desk.panels.count==1,"Beş tur sonunda tek pencere ve ilerleyen Timer")
        desk.showConnections()
        for _ in 0..<35 where win.attachedSheet == nil {try await Task.sleep(for:.milliseconds(40))}
        try require(desk.connectionsVisible && win.attachedSheet != nil,"Bağlantılar sayfası gerçek pencereye bağlandı")
        desk.connectionsVisible=false
        for _ in 0..<35 where win.attachedSheet != nil {try await Task.sleep(for:.milliseconds(40))}
        try require(win.attachedSheet==nil && panel.tile.timer.runID==run,"Bağlantıları kapatınca aynı oturum çalışıyor")
        desk.settings()
        for _ in 0..<35 where win.attachedSheet == nil {try await Task.sleep(for:.milliseconds(40))}
        let settingsSheet=win.attachedSheet
        try require(desk.settingsVisible && settingsSheet != nil,"Ayarlar açıldı")
        try await Task.sleep(for:.milliseconds(260))
        desk.showCommunity()
        for _ in 0..<35 where win.attachedSheet === settingsSheet {try await Task.sleep(for:.milliseconds(40))}
        for _ in 0..<35 where win.attachedSheet == nil {try await Task.sleep(for:.milliseconds(40))}
        try require(desk.socialVisible && win.attachedSheet != nil && win.attachedSheet !== settingsSheet && !desk.settingsVisible && !desk.social.sharing,"Arkadaşlar paylaşım kapalı açıldı")
        desk.socialVisible=false
        for _ in 0..<35 where win.attachedSheet != nil {try await Task.sleep(for:.milliseconds(40))}
        try require(win.attachedSheet==nil && panel.tile.timer.runID==run,"Hesabı kapatınca Timer devam ediyor")
        win.performClose(nil)
        try await Task.sleep(for:.milliseconds(140))
        try require(desk.window==nil && !desk.catalogInMenuBar && app.activationPolicy() == .accessory && panel.isVisible,"Kırmızı düğme kataloğu kapattı, widget yerinde")
        desk.statusAction()
        try require(desk.hubIsVisible && app.activationPolicy() == .accessory,"Kapatma sonrasında Hub menü çubuğundan açılıyor")
        desk.closeHub()
    }
}
