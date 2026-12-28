import AppKit
import SwiftUI
import Engine

private struct SlowFixture:ForecastProviding {
    func read(_ id:PanelID, at coordinates:String) async throws -> ForecastResult {
        try? await Task.sleep(for:.milliseconds(coordinates=="stale" ? 320:110))
        if coordinates=="stale" {throw URLError(.timedOut)}
        return .example(id)
    }
}

extension TimerSmoke {
    static func integration() throws {
        let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:temp)}
        let file=LayoutFile(url:temp.appendingPathComponent("test.json"))
        let desk=Desktop(file:file)
        desk.restore()
        try require(desk.firstRun && desk.items.isEmpty && desk.panels.isEmpty,"O01 · onay öncesi boş alan")
        let win=CatalogWindow(contentRect:CGRect(x:0,y:0,width:1110,height:742),styleMask:[.titled,.fullSizeContentView],backing:.buffered,defer:false)
        win.owner=desk;win.isReleasedWhenClosed=false
        let host=NSHostingView(rootView:Library(desk:desk))
        host.sizingOptions=[]
        win.contentView=host;desk.window=win
        try offscreen(win)
        win.makeKey()
        func key(_ code:UInt16,_ text:String,_ flags:NSEvent.ModifierFlags=[],window:NSWindow?=nil) throws {
            let w=window ?? win
            guard let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:w.windowNumber,context:nil,characters:text,charactersIgnoringModifiers:text,isARepeat:false,keyCode:code) else{throw Failure(description:"keyboard")}
            if flags.isEmpty || !w.performKeyEquivalent(with:event) {w.sendEvent(event)}
            settle(w)
        }
        try key(3,"f",.command)
        guard let editor=win.firstResponder as? NSTextView else {throw Failure(description:"⌘F odak vermedi")}
        editor.insertText("servisx",replacementRange:editor.selectedRange());settle(win)
        try key(51,"\u{7F}")
        try require(desk.query=="servis" && desk.items.isEmpty,"O24 · ⌘F, yazma ve Delete yalnız aramayı değiştirdi")
        try key(125,"\u{F701}");try key(36,"\r")
        try require(desk.editing?.panel == .shuttle,"O24 · ok ve Return ile servis seçimi")
        try key(53,"\u{1b}")
        try require(desk.editing==nil,"O24 · Escape ayrıntıyı kapattı")
        desk.closeLibrary()
        desk.query=""
        let a=Tile(PanelID.timer.record()), b=Tile(PanelID.timer.record()),c=Tile(PanelID.limits.record())
        a.timer.tone = .silent;b.timer.tone = .silent
        let rows=[a.record,b.record,c.record]
        desk.preferences.hidden=true
        desk.board=OrbitBoard(rows)
        for t in [a,b,c]{desk.track(t,restoring:false)}
        desk.applyProfile()
        a.timer.start(minutes:90,at:.now);b.timer.start(minutes:3,at:.now)
        desk.tick()
        let run=a.timer.runID
        desk.join(a.id,c.id)
        try require(desk.current.stacks.isEmpty,"O12 · boyut uyuşmazlığı reddedildi")
        desk.join(a.id,b.id)
        try require(desk.panels.count==2 && desk.stack(for:b.id)?.selected==a.id,"O12 · bir yığın için tek pencere")
        desk.rotate(a.id,by:-1)
        desk.reorder(a.id)
        try require(desk.current.stacks.first?.members.first==a.id && desk.panels[b.id] != nil,"O12 · döndür ve sırala")
        desk.split(b.id);desk.undoLayout()
        try require(desk.panels.count==2 && desk.current.stacks.count==1 && a.timer.runID==run,"O12 · düzeni geri alırken süre korunur")
        desk.detach(b);desk.undoLayout()
        try require(desk.item(b.id)===b && a.timer.running && b.timer.running,"O07 · kaldır ve geri al kimliği korudu")
        let profile=desk.current.id
        let other=desk.board.profiles[1].id
        try key(19,"2",.command)
        try require(desk.board.active==other && desk.current.placements.count==5,"Ders profili ve beş kart")
        desk.selectProfile(profile)
        try require(desk.items.count==8 && desk.item(a.id)===a && desk.panels.count==2,"Aktif karta dönüldü")
        desk.toggleFavorite(.limits);desk.togglePin(a)
        desk.flush()
        try require(desk.failure==nil,"O04 · birleştirilmiş gerçek kayıt diske yazıldı")
        let snapshot=try file.load()
        try require(snapshot?.items.count==8 && snapshot?.board?.current.stacks.first?.members.first==a.id && snapshot?.board?.favorites==[.limits],"Yeniden açılan arşivde profil, yığın ve favoriler")
        let hub=OrbitHubPanel(contentRect:CGRect(x:0,y:0,width:560,height:430),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        hub.owner=desk;desk.hub=hub;hub.isReleasedWhenClosed=false
        hub.contentView=NSHostingView(rootView:OrbitHub(desk:desk))
        try offscreen(hub)
        try key(53,"\u{1b}",window:hub)
        try require(!hub.isVisible && desk.hub==nil && a.timer.runID==run,"O15 · Hub Escape ile kapandı, sayaç korundu")
        desk.applicationWillTerminate(Notification(name:NSApplication.willTerminateNotification))
        let second=Desktop(file:LayoutFile(url:file.url));second.restore()
        try require(second.items.count==8 && second.activeTimers.count==2 && second.preferences.hidden && second.failure==nil,"O28 · çıkış ve ikinci açılış")
        let slow=Tile(PanelID.weather.record())
        second.track(slow,restoring:false)
        for i in 0...1 {second.board.profiles[i].put(OrbitLocation(slow.record))}
        second.reconcile()
        let retained=second.panels[slow.id]
        let window=OrbitHubPanel(contentRect:CGRect(x:0,y:0,width:560,height:430),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false;window.owner=second;second.hub=window
        second.board.pinned.insert(slow.id)
        window.contentView=NSHostingView(rootView:OrbitHub(desk:second))
        try offscreen(window)
        slow.forecasts.provider=SlowFixture()
        slow.forecasts.load(.weather,"stale")
        RunLoop.main.run(until:.now+0.015)
        slow.forecasts.load(.weather,"latest")
        for _ in 0..<20 {
            autoreleasepool {
                second.selectProfile(other)
                second.selectProfile(profile)
            }
        }
        RunLoop.main.run(until:.now+0.55)
        try require(slow.forecasts.value != nil && slow.forecasts.error.isEmpty && slow.forecasts.location=="latest" &&
                    second.current.id==profile && second.panels[slow.id]===retained && retained != nil &&
                    second.panels.count==second.current.exposed.count && second.items.count==9,
                    "O11 · Hub, gecikmiş yanıt ve 20 A → B → A çevriminde tek pencere, son değer")
        second.closeHub()
        second.flush()
        try require(second.failure==nil,"O11 · son profil diskte")
        second.applicationWillTerminate(Notification(name:NSApplication.willTerminateNotification))
    }
}
