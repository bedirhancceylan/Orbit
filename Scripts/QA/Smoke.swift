import AppKit
import SwiftUI
import Engine

/// Local NSPanel events only. Does not inject events into other applications.
@main @MainActor
struct TimerSmoke {
    struct Failure: Error, CustomStringConvertible { let description:String }

    static func require(_ condition: Bool,_ name: String) throws {
        guard condition else { throw Failure(description:name) }
        print("✓",name)
    }
    static func settle(_ window:NSWindow) {
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        RunLoop.main.run(until:Date().addingTimeInterval(0.10))
    }
    static func offscreen(_ window:NSWindow) throws {
        let left = NSScreen.screens.map { $0.frame.minX }.min() ?? 0
        window.alphaValue = 0.01
        window.setFrameOrigin(CGPoint(x:left-window.frame.width-4096,y:0))
        guard NSScreen.screens.allSatisfy({ !$0.frame.intersects(window.frame) }) else { throw Failure(description:"Test penceresi ekran dışında değil.") }
        window.orderFrontRegardless()
        settle(window)
    }
    static func event(_ window:NSWindow,_ x:Double,_ y:Double,_ type:NSEvent.EventType) throws {
        guard let e = NSEvent.mouseEvent(with:type,location:CGPoint(x:x,y:y),modifierFlags:[],
                         timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,
                         context:nil,eventNumber:1,clickCount:1,pressure:type == .leftMouseDown ? 1 : 0)
        else { throw Failure(description:"Olay üretilemedi") }
        window.sendEvent(e)
    }
    static func press(_ panel:NSWindow,_ x:Double,_ y:Double) throws {
        for e:NSEvent.EventType in [.leftMouseDown,.leftMouseUp] { try event(panel,x,y,e) }
        settle(panel)
    }
    static func main() {
        do {
            if CommandLine.arguments.contains("--presentation") {try presentation()}
            else if CommandLine.arguments.contains("--local-readings") {try localReadings()}
            else {try check();try integration()}
        } catch {
            FileHandle.standardError.write(Data("Smoke test başarısız — \(error)\n".utf8))
            exit(1)
        }
    }

    static func edit<V:View>(_ content: V, seconds:Int, text:String) throws {
        let host = NSHostingView(rootView:TimeSettingsPanel { content })
        let size = host.fittingSize
        guard size.width == 384, size.height > 0 else { throw Failure(description:"Süre ayarları boyutu geçersiz: \(size)") }
        let win = NSPanel(contentRect:CGRect(origin:.zero,size:size),styleMask:[.titled,.nonactivatingPanel],backing:.buffered,defer:false)
        win.isReleasedWhenClosed = false
        defer { win.orderOut(nil); win.close() }
        host.sizingOptions = []; win.contentView = host
        try offscreen(win)
        win.makeKey()
        settle(win)
        func durationField(in view:NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable, field.isEnabled,
               !field.isHiddenOrHasHiddenAncestor, field.bounds.intersects(field.visibleRect),
               field.stringValue == DurationText.display(seconds) { return field }
            for child in view.subviews {
                if let field = durationField(in:child) { return field }
            }
            return nil
        }
        guard let field = durationField(in:host) else { throw Failure(description:"Düzenlenebilir süre alanı bulunamadı: \(seconds) sn") }
        // SwiftUI's unclipped ancestors can make visibleRect larger than the actual input.
        let bounds = field.convert(field.bounds.intersection(field.visibleRect),to:nil)
        try press(win,bounds.midX,bounds.midY)
        guard let editor = win.firstResponder as? NSTextView, editor === field.currentEditor() else {
            let hit=host.hitTest(NSPoint(x:bounds.midX,y:bounds.midY))
            throw Failure(description:"Süre alanına yazı odağı gelmedi: \(String(describing:win.firstResponder)), alan \(field), \(bounds), pencere \(size), hedef \(String(describing:hit))")
        }
        editor.selectAll(nil)
        for character in text {
            editor.insertText(String(character),replacementRange:editor.selectedRange())
            settle(win)
        }
        guard editor.string == text else { throw Failure(description:"Yazılan süre değişti: \(text) → \(editor.string)") }
        _ = win.makeFirstResponder(nil)
        settle(win)
    }
    static func check() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let file = LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at:file.url) }
        let desk = Desktop(file:file)
        let commands = NSMenu()
        desk.menuNeedsUpdate(commands)
        try require(["Kart ekle…","Hızlı erişim","Yakınlar ve hesap…","Bağlantılar…","Kartları gizle"].allSatisfy { commands.item(withTitle:$0) != nil },"Menü çubuğu komutları")
        let add=commands.item(withTitle:"Hızlı ekle")?.submenu
        try require(["Kadranlı sayaç","Ders Odak","Nova","Dosya İskelesi","Pomodoro…","Başlangıç düzeni ekle"].allSatisfy {add?.item(withTitle:$0) != nil},"Hızlı ekle alt menüsü")
        // Entry path used by 3.0 and 3.1 cards, including the old preference
        // that selected built-in samples. Never grant an external opt-in.
        for id in PanelID.allCases {
            var row=id.record()
            row.options["meterLive"]="0"
            let item=Tile(row)
            let probe=DeskPanel(item,desk:desk,show:false)
            try offscreen(probe)
            probe.present();settle(probe)
            try require(!item.sample && item.stateLabel != "Örnek" && item.forecasts.request == nil &&
                        !item.market.connected && !item.trackingClipboard && item.musicSource == nil &&
                        probe.contentView?.bounds.size == id.size,
                        "Yerleştirilen kart · \(id.name) · sentetik veri ve izinsiz bağlantı yok")
            probe.dispose()
        }
        for style in Finish.surfaces {
        for kind in PanelID.galleryOrder {
            let item = Tile(kind.record(style:style), preview:true)
            let probe = DeskPanel(item,desk:desk,show:false)
            try offscreen(probe)
            probe.present()
            settle(probe)
            let context = probe.context()
            let actions = ["Kart ayarları…","Konumu kilitle","Görünüm","Çoğalt…","Kaldır…"]
            try require(probe.isVisible && probe.level == DeskPanel.desktopLevel &&
                        probe.frame.size == kind.size && probe.contentView?.bounds.size == kind.size &&
                        actions.allSatisfy { context.item(withTitle:$0) != nil },
                        "Panel, ölçü ve bağlam menüsü · \(style.surfaceName) · \(kind.rawValue) · \(kind.name)")
            probe.dispose()
        }
        for (id,key) in [(PanelID.timer,"focus"),(.calendar,"upcoming")] {
            let item=Tile(id.record(style:style),preview:true)
            let probe=DeskPanel(item,desk:desk,show:false)
            try offscreen(probe)
            item.setMode(key);settle(probe)
            try require(item.mode==key && probe.contentView?.bounds.size==id.size,"Mod · \(key) · \(style.surfaceName)")
            item.setMode("");settle(probe)
            try require(item.mode.isEmpty,"Geri dönüş · \(key) · \(style.surfaceName)")
            probe.dispose()
        }
        }
        var record = PanelID.timer.record()
        record.label = "Ders"
        record.timer.configure(minutes:90); record.timer.tone = .silent
        let tile = Tile(record,preview:true)
        let panel = DeskPanel(tile,desk:desk,show:false)
        defer { panel.dispose() }
        try require(!panel.isVisible && panel.styleMask.contains(.nonactivatingPanel) && !panel.hasShadow,"Gizli ve gölgesiz NSPanel")
        try require(panel.frame.size == CGSize(width:252,height:118),"2 × 1")
        try require(panel.level == DeskPanel.desktopLevel && panel.level.rawValue < NSWindow.Level.normal.rawValue,"Masaüstü pencere seviyesi")
        try require(panel.collectionBehavior.contains(.canJoinAllSpaces),"Spaces")
        try require(tile.timer.display(at:.now) == "90:00","90 dk")
        try offscreen(panel)
        panel.present()
        settle(panel)
        try require(panel.isVisible && panel.childWindows?.first?.isVisible == true &&
                    panel.childWindows?.first?.ignoresMouseEvents == true, "Dış gölge tıklamayı almıyor")
        panel.conceal()
        try require(!panel.isVisible && panel.childWindows?.first?.isVisible != true, "Gölge ve panel gizlendi")
        panel.present()
        try press(panel,42,75)
        try require(tile.timer.running && tile.timer.remaining(at:.now)>5390,"Başlat")
        try press(panel,42,75)
        let left = tile.timer.remaining(at:.now)
        try require(tile.timer.paused && tile.timer.remaining(at:.now+60) == left,"Duraklat")
        try press(panel,33,26)
        try require(tile.timer.phase == .paused(remaining:left),"Duraklatılmış tur önayardan korunuyor")
        try press(panel,42,75)
        try require(tile.timer.running && tile.timer.remaining(at:.now)<left,"Devam et")
        try press(panel,33,26)
        try require(tile.timer.running && tile.timer.activeDuration == 5400,"Çalışan tur önayardan korunuyor")
        try press(panel,223,75)
        try require(tile.timer.phase == .ready && tile.timer.display(at:.now) == "90:00","Sıfırla")
        for style in Finish.surfaces {
            tile.finish = style; settle(panel)
            for (i,n) in Countdown.presets.enumerated() {
                try press(panel,32+46.7*Double(i),26)
                try require(tile.timer.phase == .ready && tile.timer.activeDuration == n*60,"\(style.surfaceName) önayar \(n)")
            }
            try press(panel,42,75); try require(tile.timer.running,"\(style.surfaceName) başlat")
            try press(panel,223,75); try require(tile.timer.phase == .ready,"\(style.surfaceName) sıfırla")
        }
        tile.locked = true
        try press(panel,42,75); try require(tile.timer.running,"Kilitli kontrol")
        try press(panel,42,75)
        let paused = tile.timer.phase
        panel.orderOut(nil)
        tile.compact = true; panel.arrange()
        try require(panel.frame.size == CGSize(width:118,height:118) && tile.timer.phase == paused,"Kareye geçişte süre korundu")
        try offscreen(panel)
        try press(panel,59,44)
        try require(tile.timer.running,"Kompakt başlat")
        try press(panel,59,44)
        try require(tile.timer.paused,"Kompakt duraklat")
        tile.timer.start(minutes:1,at:.now-61)
        tile.check(.now)
        try require(tile.timer.ringing && tile.timer.tone == .silent,"Sessiz alarm")
        try press(panel,29,83)
        try require(tile.timer.phase == .finished,"Boş alana tıklayarak susturma")
        panel.orderOut(nil)
        guard let screen = NSScreen.main else { throw Failure(description:"Ekran yok") }
        tile.locked = false; tile.scale = 1.5; tile.origin = CGPoint(x:screen.visibleFrame.midX-100,y:screen.visibleFrame.midY-100)
        panel.arrange()
        try require(panel.frame.size == CGSize(width:177,height:177),"Tüm yüzeyi ölçekleme")
        let initial = panel.frame.origin
        try event(panel,80,170,.leftMouseDown)
        try event(panel,110,180,.leftMouseDragged)
        try event(panel,80,170,.leftMouseUp)
        try require(tile.origin == panel.frame.origin && abs(tile.origin.x-initial.x-30)<1 && abs(tile.origin.y-initial.y-10)<1,"Sürükleme bitiş konumu")
        var result: CGPoint?
        let preview = PlacementPanel(source:tile) { pos in result = pos }
        let center = CGPoint(x:screen.visibleFrame.midX,y:screen.visibleFrame.midY)
        preview.follow(center)
        try require(abs(preview.frame.midX-center.x)<1 && abs(preview.frame.midY-center.y)<1,"Tam ekran katman olmadan yerleşim önizleme")
        preview.end(at:nil)
        try require(result == nil,"Yerleşimi iptal")
        let second = Tile(PanelID.timer.record(),preview:true)
        let now = Date()
        tile.timer.start(minutes:90,at:now)
        second.timer.start(minutes:3,at:now)
        second.timer.tone = .silent
        try file.save([tile.record,second.record],preferences:Preferences(style:.clear,scale:1,hidden:true))
        desk.restore()
        for item in desk.items { item.check(now+183,restoring:true) }
        try require(desk.items.count == 2 && desk.items[0].timer.display(at:now+183) == "86:57" && desk.items[1].timer.ringing,"İki sayaç yeniden açılışı")
        try require(desk.preferences.hidden && desk.panels.values.allSatisfy{!$0.isVisible},"Gizlilik durumu yeniden açılışı")
        try require(desk.panels[tile.id]?.tile.spot?.screen == screen.displayKey,"Ekranı geri yükleme")
        for p in desk.panels.values { p.dispose() }
        for tone in Tone.allCases where tone != .silent {
            try require((Tile.makeSound(tone)?.duration ?? 0)>0,"\(tone.rawValue) yüklendi")
        }
        let timerChoice = panel.context().item(withTitle:"Alarm sesi")?.submenu
        try require(timerChoice?.items.count == 15, "Timer ses menüsünde 14 ses ve Sessiz")
        tile.timer.tone = .ping
        (timerChoice?.item(withTitle:"Sessiz") as? CommandItem)?.run()
        try require(tile.timer.tone == .silent && Tile(tile.record,preview:true).timer.tone == .silent, "Timer ses seçimi kaydedildi")
        let editorTile = Tile(PanelID.timer.record(),preview:true)
        try edit(TimerEditor(tile:editorTile),seconds:editorTile.timer.duration,text:"1:30:12")
        try require(editorTile.timer.duration == 5412,"Timer alanına saat, dakika ve saniye yazıldı")
        try edit(TimerEditor(tile:editorTile),seconds:editorTile.timer.duration,text:"18:78")
        try require(editorTile.timer.duration == 5412,"Geçersiz saniye önceki süreyi bozmadı")
        let pomodoro = Tile(Desk.Record(kind:.pomodoro),preview:true)
        try edit(PhaseEditor(tile:pomodoro),seconds:pomodoro.phaseSeconds("focus",25),text:"26:20")
        try require(pomodoro.phaseSeconds("focus",25) == 1580,"Pomodoro alanına dakika ve saniye yazıldı")
        let pomodoroPanel = DeskPanel(pomodoro,desk:desk,show:false)
        defer { pomodoroPanel.dispose() }
        let phaseChoice = pomodoroPanel.context().item(withTitle:"Alarm sesi")?.submenu
        try require(phaseChoice?.items.count == 15, "Pomodoro ses menüsünde 14 ses ve Sessiz")
        (phaseChoice?.item(withTitle:"Sessiz") as? CommandItem)?.run()
        let restoredPhase = Tile(pomodoro.record,preview:true)
        try require(restoredPhase.phaseTone == .silent && restoredPhase.phaseSeconds("focus",25) == 1580,
                    "Pomodoro süre ve ses seçimini korudu")
    }
}
