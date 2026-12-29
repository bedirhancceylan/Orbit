import AppKit
import QuartzCore
import Engine

/// Resolve the event target using WindowServer first. Calling preview.sendEvent
/// unconditionally would skip the exact hit-testing failure this test guards.
@main @MainActor
struct PlacementQA {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ condition: String) { description=condition }
    }
    static func check(_ result: Bool,_ reason: String) throws {
        if !result {throw Failure(reason)}
    }
    static func settle(_ interval: Double = 0.045) {
        RunLoop.main.run(until:Date().addingTimeInterval(interval))
    }
    static func hit(_ point: CGPoint) -> Int {
        NSWindow.windowNumber(at:point,belowWindowWithWindowNumber:0)
    }
    /// WindowServer applies movement asynchronously. Wait for presentation
    /// without pumping the live cursor tracker over the synthetic point.
    static func presented(_ window:NSWindow,at p:CGPoint)->Bool {
        CATransaction.flush()
        let deadline=ProcessInfo.processInfo.systemUptime+0.080
        repeat {
            if hit(p)==window.windowNumber {return true}
            Thread.sleep(forTimeInterval:0.001)
        } while ProcessInfo.processInfo.systemUptime<deadline
        return false
    }
    final class Sentinel: NSPanel {
        var clicks=0
        override func sendEvent(_ event:NSEvent) {
            switch event.type {
            case .leftMouseDown,.rightMouseDown: clicks += 1
            default: super.sendEvent(event)
            }
        }
    }
    final class Reference {
        weak var panel:PlacementPanel?
        init(_ panel:PlacementPanel){self.panel=panel}
    }
    static func main() {
        do {
            _=NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            NSApp.finishLaunching()
            guard let screen=NSScreen.main,let root=ProcessInfo.processInfo.environment["ORBIT_TEST_ROOT"],
                  root.hasPrefix(FileManager.default.currentDirectoryPath+"/.build/QA/run.") else {
                throw Failure("Test için etkin ekran ve ayrı geçici dizin gerekiyor.")
            }
            let bounds=screen.visibleFrame
            try check(bounds.width>550 && bounds.height>410,"Ekran test için küçük")
            let backstop=CGRect(x:bounds.midX-272,y:bounds.midY-205,width:544,height:410)
            let sentinel=Sentinel(contentRect:backstop,styleMask:[.borderless,.nonactivatingPanel],
                                  backing:.buffered,defer:false)
            sentinel.isReleasedWhenClosed=false
            sentinel.hidesOnDeactivate=false
            sentinel.level = .floating
            sentinel.hasShadow=false
            sentinel.isOpaque=false
            sentinel.backgroundColor = NSColor.black.withAlphaComponent(0.07)
            sentinel.orderFrontRegardless()
            sentinel.displayIfNeeded()
            defer {sentinel.orderOut(nil);sentinel.close()}
            settle()
            let center=CGPoint(x:bounds.midX,y:bounds.midY)
            try check(presented(sentinel,at:center),"Alt test penceresi görünmüyor")
            if !CommandLine.arguments.contains("--baseline") {
                try batteryDrop(LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("battery.json")),bounds)
            }
            if CommandLine.arguments.contains("--layout-only") {
                try collisions(LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("collision.json")),sentinel,bounds)
                try groupPlacement(LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("group.json")),bounds)
                try check(sentinel.clicks==0,"Alt pencereye tıklama geçti")
                return
            }
            let baseline=CommandLine.arguments.contains("--baseline")
            for style in Finish.surfaces {
                try grid(sentinel,center,style,baseline:baseline)
            }
            let primary:[PanelID]=[.friends,.timer]
            let all=primary+PanelID.allCases.filter{!primary.contains($0)}
            for id in baseline ? primary:all {
                let url=URL(fileURLWithPath:root).appendingPathComponent("desktop-\(id.rawValue).json")
                try installed(LayoutFile(url:url),id,center,sentinel,baseline:baseline)
            }
            if !baseline {
                print("✓ \(all.count) kart × \(Finish.surfaces.count) görünüm · 77 iç nokta, 4 dış nokta ve 5 sürükleme")
                let collisionFile=LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("collisions.json"))
                try collisions(collisionFile,sentinel,bounds)
                let file=LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("layout.json"))
                try integration(file,sentinel,bounds)
                try groupPlacement(LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("group.json")),bounds)
                try check(sentinel.clicks==0,"Olay alt test penceresine düştü")
                print("✓ Test penceresine ulaşan tıklama sayısı 0")
            }
        } catch {
            FileHandle.standardError.write(Data("Yerleşim testi başarısız — \(error)\n".utf8))
            exit(1)
        }
    }

    static func grid(_ sentinel:Sentinel,_ center:CGPoint,_ style:Finish,baseline:Bool) throws {
        let source=Tile(PanelID.friends.record(style:style))
        let panel=PlacementPanel(source:source){_ in}
        defer {panel.end(at:nil)}
        panel.follow(center)
        panel.orderFrontRegardless()
        settle(0.10)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        CATransaction.flush()
        try coverage(panel,sentinel,"Önizleme · Çalışıyorum · \(style.surfaceName)",baseline:baseline)
        if !baseline && style == .liquid {
            try FileManager.default.createDirectory(at:VisualCheck.root,withIntermediateDirectories:true)
            VisualCheck.ownWindow(panel,"PlacementTest")
        }
    }

    /// Check the empty interior as well as the text. The test uses the actual
    /// WindowServer hit API, not NSView.hitTest or the window's bounding box.
    static func coverage(_ panel:NSWindow,_ sentinel:Sentinel,_ name:String,baseline:Bool) throws {
        let area=panel.frame
        let center=CGPoint(x:area.midX,y:area.midY)
        var probes=0,pass=0,fellThrough=0
        for y in 1...7 {
            for x in 1...11 {
                let p=CGPoint(x:area.minX+area.width*CGFloat(x)/12,y:area.minY+area.height*CGFloat(y)/8)
                let receiver=hit(p)
                if receiver==panel.windowNumber {pass+=1}
                if receiver==sentinel.windowNumber {fellThrough+=1}
                probes+=1
            }
        }
        print("\(name) · kart \(pass)/\(probes) · alta geçen \(fellThrough) · merkez \(hit(center)==panel.windowNumber)")
        try check(pass+fellThrough==probes,"Beklenmeyen bir pencere test noktasını kapatıyor")
        if !baseline {
            try check(pass==probes && hit(center)==panel.windowNumber,"Kartın içindeki boş alan tıklamayı geçiriyor")
            for p in [CGPoint(x:area.maxX+15,y:center.y),CGPoint(x:area.minX-15,y:center.y),
                      CGPoint(x:center.x,y:area.minY-15),CGPoint(x:center.x,y:area.maxY+15)] {
                try check(presented(sentinel,at:p),"\(name) · Kart dışında tıklama engellendi")
            }
        }
    }

    static func pointer(_ panel:DeskPanel,_ kind:NSEvent.EventType,_ screenPoint:CGPoint) throws {
        guard let e=NSEvent.mouseEvent(with:kind,location:panel.convertPoint(fromScreen:screenPoint),
                modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
                context:nil,eventNumber:42,clickCount:1,pressure:kind == .leftMouseUp ? 0:1)
        else {throw Failure("Masaüstü olayı üretilemedi")}
        panel.sendEvent(e)
    }

    static func escape(_ panel:NSWindow) throws {
        guard let esc=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],
                  timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,
                  characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53)
        else {throw Failure("İptal olayı üretilemedi")}
        panel.sendEvent(esc)
    }

    /// Use the real panel for down/drag/up. Esc rolls each test drag back
    /// before release, including when it starts over a button.
    static func dragSamples(_ panel:DeskPanel,_ name:String) throws {
        let old=panel.frame
        let anchors:[(CGFloat,CGFloat)]=[(0.5,0.5),(0.17,0.18),(0.83,0.18),(0.17,0.75),(0.83,0.75)]
        for (x,y) in anchors {
            let start=CGPoint(x:old.minX+old.width*x,y:old.minY+old.height*y)
            let end=CGPoint(x:start.x+10,y:start.y+8)
            try check(presented(panel,at:start),"\(name) · \(x),\(y) sürükleme başlangıcı görünmüyor")
            try pointer(panel,.leftMouseDown,start)
            try pointer(panel,.leftMouseDragged,end)
            try check(panel.hasDrag && panel.frame==old.offsetBy(dx:10,dy:8),"\(name) · \(x),\(y) sürükleme başlamadı")
            try escape(panel)
            try pointer(panel,.leftMouseUp,end)
            try check(!panel.hasDrag && panel.frame==old && panel.tile.origin==old.origin,
                      "\(name) · \(x),\(y) sürükleme iptal edilemedi")
        }
    }

    static func installed(_ file:LayoutFile,_ id:PanelID,_ center:CGPoint,_ sentinel:Sentinel,baseline:Bool) throws {
        let desk=Desktop(file:file)
        desk.restore()
        desk.focus.announce={_,_ in}
        desk.focus.cancelAlert={_ in}
        defer {
            for t in desk.items where t.timer.running {t.reset()}
            desk.tick()
            desk.flush()
            desk.closeLibrary()
            desk.panels.values.forEach{$0.dispose()}
        }
        // Live controls for Timer and Studying. All other cards use local
        // fixtures to keep data sources, permissions and network disabled.
        let live=id == .friends || id == .timer
        let item=Tile(id.record(style:.clear),preview:!live)
        item.origin=CGPoint(x:center.x-item.size.width/2,y:center.y-item.size.height/2)
        item.locked=false
        item.timer.tone = .silent
        let panel=desk.install(item)
        // Raise just this test panel above the synthetic sentinel. Its content,
        // shadow and registration with the desktop are the production versions.
        panel.level = .popUpMenu
        panel.orderFrontRegardless()
        for style in Finish.surfaces {
            item.finish=style
            panel.arrange()
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            settle(0.35) // include the 200 ms surface transition
            let name="Masaüstü · \(id.name) · \(style.surfaceName)"
            try coverage(panel,sentinel,name,baseline:baseline)
            if !baseline {try dragSamples(panel,name)}
        }
        if baseline || !live {return}
        item.finish = .clear
        settle(0.3)
        let body=id == .friends ? CGPoint(x:190,y:135):CGPoint(x:140,y:58)
        let play=id == .friends ? CGPoint(x:315,y:175):CGPoint(x:42,y:75)
        enum Gesture {case move, cancel, locked, tap}
        func perform(_ gesture:Gesture,_ anchor:CGPoint,_ delta:CGPoint = .zero) throws {
            let old=panel.frame.origin
            let press=panel.convertPoint(toScreen:anchor)
            let release=CGPoint(x:press.x+delta.x,y:press.y+delta.y)
            try check(presented(panel,at:press),"Masaüstü tıklaması kartta başlamıyor")
            try pointer(panel,.leftMouseDown,press)
            if gesture != .tap {
                try pointer(panel,.leftMouseDragged,release)
                if gesture == .cancel {
                    try check(panel.frame.origin != old,"İptal öncesi sürükleme başlamadı")
                    try escape(panel)
                }
            }
            try pointer(panel,.leftMouseUp,release)
            settle(0.06)
            let expected=gesture == .move ? CGPoint(x:old.x+delta.x,y:old.y+delta.y):old
            try check(!panel.hasDrag && panel.frame.origin==expected && item.origin==expected,
                      "\(id.name) · \(gesture) · \(anchor) · yanlış hedef veya süren sürükleme")
            if gesture != .tap {
                try check(desk.items.count==1 && item.timer.phase == .ready && desk.focus.light == .idle &&
                          desk.window==nil && !desk.socialVisible,
                          "\(id.name) · \(gesture) · sürüklemede içerik tetiklendi")
            }
        }
        let delta=CGPoint(x:24,y:12)
        try perform(.move,body,delta)
        try perform(.move,play,CGPoint(x:-delta.x,y:-delta.y))
        try perform(.cancel,play,delta)
        item.locked=true
        try perform(.locked,body,delta)
        item.locked=false
        settle(0.1)
        VisualCheck.ownWindow(panel,"PlacementDesktop-\(id.rawValue)")
        try perform(.tap,play)
        if id == .friends {
            try check(desk.focus.light == .idle && desk.items.count==1 && !desk.items.contains{$0.kind.isTimer},
                      "Çalışıyorum etkileşimi gereksiz sayaç oluşturdu")
        } else {
            try check(item.timer.running,"Timer kısa tıklaması sayacı başlatmadı")
            item.locked=true
            settle(0.10)
            try perform(.tap,play)
            try check(item.timer.paused,"Kilitli Timer kısa tıklaması duraklatmadı")
        }
        print("✓ Masaüstü · \(id.name) · gövde ve düğmeden sürükleme, Esc, kilit ve kısa tıklama")
    }

    // Deliver only to the verified, local target. No event taps or OS injection.
    static func click(_ panel:PlacementPanel,_ point:CGPoint,_ button:NSEvent.EventType = .leftMouseDown,
                      displaced:Bool=false) throws {
        // A snapped card need not contain the cursor. WindowServer must still
        // hit Orbit's companion, never Finder, a desktop card or the sentinel.
        func receiver()->NSWindow? {
            guard let target=NSApp.window(withWindowNumber:hit(point)),target.isVisible else{return nil}
            if !displaced {return target===panel ? target:nil}
            guard target !== panel, target is NSPanel, !(target is Sentinel), !(target is DeskPanel),
                  target.frame.contains(point) else{return nil}
            return target
        }
        CATransaction.flush()
        let deadline=ProcessInfo.processInfo.systemUptime+0.10
        while receiver()==nil && ProcessInfo.processInfo.systemUptime<deadline {Thread.sleep(forTimeInterval:0.001)}
        guard let target=receiver() else {
            throw Failure("Tıklanacak konum önizleme penceresine ait değil")
        }
        let number=target.windowNumber
        let local=target.convertPoint(fromScreen:point)
        for type in [button, button == .rightMouseDown ? .rightMouseUp:.leftMouseUp] {
            guard target.isVisible else {break}
            guard let event=NSEvent.mouseEvent(with:type,location:local,modifierFlags:[],
                    timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:number,context:nil,
                    eventNumber:1,clickCount:1,pressure:type == button ? 1:0) else {throw Failure("Tıklama oluşturulamadı")}
            target.sendEvent(event)
        }
    }

    /// Exercise the user's left-column drop with no Finder access and a
    /// real battery window, including the saved profile after mouse-up.
    static func batteryDrop(_ file:LayoutFile,_ bounds:CGRect) throws {
        let desk=Desktop(file:file)
        desk.protectDesktopColumns=true
        var prefs=Preferences()
        prefs.avoidDesktopIcons=false
        desk.loadArchive(LayoutFile.Archive(items:[],preferences:prefs,board:OrbitBoard([])))
        defer {
            desk.interruptPlacement()
            desk.closeLibrary()
            desk.panels.values.forEach{$0.dispose()}
        }
        let card=Tile(PanelID.batteries.record(style:.dusk),preview:true)
        card.origin=CGPoint(x:bounds.midX-126,y:bounds.midY-59)
        let panel=desk.install(card)
        panel.level = .popUpMenu
        panel.orderFrontRegardless()
        let start=CGPoint(x:panel.frame.midX,y:panel.frame.midY)
        let requested=CGPoint(x:bounds.minX+48,y:bounds.maxY-294)
        let target=CGPoint(x:requested.x+panel.frame.width/2,y:requested.y+panel.frame.height/2)
        let expected=bounds.minX+min(136,floor(bounds.width/6))+6
        try pointer(panel,.leftMouseDown,start)
        try pointer(panel,.leftMouseDragged,target)
        try check(panel.frame.minX==expected && panel.frame.minY==requested.y,"Kenar koruması sürüklemede atlandı")
        try pointer(panel,.leftMouseUp,target)
        try check(panel.frame.minX==expected && card.origin==panel.frame.origin,"Kenar koruması bırakmada atlandı")
        desk.flush()
        guard let saved=try file.load(),let row=saved.items.first(where:{$0.id==card.id}) else {throw Failure("Pil kartı kaydedilmedi")}
        try check(row.origin==card.origin,"Kenar koruması kayda yansımadı")
        print("✓ Pil · Finder kapalı · sürükleme, bırakma ve kayıt x=48 → \(Int(expected-bounds.minX)) · \(Int(panel.frame.width))×\(Int(panel.frame.height))")
    }

    /// Synthetic rectangles only. The rendered previews, hit routes, drag
    /// sequences, persistence and restore all exercise production code.
    static func collisions(_ file:LayoutFile,_ sentinel:Sentinel,_ bounds:CGRect) throws {
        let desk=Desktop(file:file)
        desk.restore()
        desk.iconProtection.start(desk,observeFinder:false)
        var time:TimeInterval=0
        func icons(_ boxes:[CGRect],incomplete:Bool=false) {
            time+=0.6
            desk.iconProtection.accept(.init(boxes:boxes,incomplete:incomplete),at:time)
        }
        defer {
            desk.iconProtection.stop()
            desk.interruptPlacement()
            desk.closeLibrary()
            desk.panels.values.forEach{$0.dispose()}
        }
        let center=CGPoint(x:bounds.midX.rounded(),y:bounds.midY.rounded())
        let icon=CGRect(x:center.x-40,y:center.y-32,width:80,height:64)
        let cursor=CGPoint(x:center.x,y:center.y+12)
        try check(presented(sentinel,at:cursor),"Yerleşim denetimi öncesinde alt pencere kapalı")
        icons([icon])
        let draft=Tile(PanelID.timer.record(style:.clear),preview:true)
        desk.beginPlacement(draft)
        guard let preview=desk.placement else {throw Failure("Simge denetimi için önizleme açılamadı")}
        preview.follow(cursor)
        let shown=preview.frame
        try check(!shown.contains(cursor) && shown.minY==icon.maxY+16 && shown.midX==cursor.x &&
                  desk.iconProtection.rects.contains(where:{$0.maxY+6==shown.minY}),
                  "Simgenin hemen üstündeki en yakın boş noktaya geçilmedi")
        try click(preview,cursor,displaced:true)
        guard desk.placement==nil,desk.items.count==1,let pinned=desk.items.first,
              let fixed=desk.panels[pinned.id] else {throw Failure("İmleçten ayrılan önizleme tıklanamadı")}
        try check(fixed.frame==shown && pinned.origin==shown.origin && presented(sentinel,at:cursor),
                  "Önizleme ve bırakma konumu farklı veya tıklama yüzeyi açık kaldı")
        print("✓ Temsili Finder simgesi · 10 + 6 pt mesafe, imleç dışındaki önizleme ve tıklama")

        icons([])
        let mobile=Tile(PanelID.timer.record(style:.clear))
        mobile.origin=CGPoint(x:shown.minX,y:center.y-180)
        let moving=desk.install(mobile)
        moving.level = .popUpMenu
        moving.orderFrontRegardless()
        let initial=moving.frame
        let press=CGPoint(x:initial.midX,y:initial.midY)
        let destination=CGPoint(x:shown.midX,y:shown.midY-14)
        let expected=CGRect(x:shown.minX,y:shown.minY-6-initial.height,width:initial.width,height:initial.height)
        for cancel in [true,false] {
            try check(presented(moving,at:press),"Taşınan kartın başlangıç noktası kapalı")
            try pointer(moving,.leftMouseDown,press)
            try pointer(moving,.leftMouseDragged,destination)
            try check(moving.frame==expected && mobile.origin==initial.origin,"Kart sürüklenirken çakışma önlenmedi")
            if cancel {try escape(moving)}
            try pointer(moving,.leftMouseUp,destination)
            let end=cancel ? initial:expected
            try check(!moving.hasDrag && moving.frame==end && mobile.origin==end.origin && fixed.frame==shown,
                      "Çakışma sonrası iptal veya bırakma yanlış kartı taşıdı")
        }
        desk.flush()
        guard let saved=try file.load() else {throw Failure("Çakışmasız düzen kaydedilmedi")}
        desk.loadArchive(saved)
        try check(desk.panels[pinned.id]?.frame==shown && desk.panels[mobile.id]?.frame==expected,
                  "Yeniden açılışta çakışmasız yerleşim korunmadı")
        print("✓ Kart üstüne sürükleme · en yakın kenar, Esc, bırakma ve yeniden yükleme")
        guard let restored=desk.panels[mobile.id] else {throw Failure("Taşınan kart geri yüklenmedi")}
        restored.level = .popUpMenu
        restored.orderFrontRegardless()
        let start=CGPoint(x:expected.midX,y:expected.midY)
        try check(presented(restored,at:start),"Boş alan denetiminde kart görünmüyor")
        icons([bounds])
        try pointer(restored,.leftMouseDown,start)
        try pointer(restored,.leftMouseDragged,destination)
        try pointer(restored,.leftMouseUp,destination)
        icons([])
        try check(!restored.hasDrag && restored.frame==expected && restored.tile.origin==expected.origin &&
                  desk.panels[pinned.id]?.frame==shown && desk.items.count==2,
                  "Yer kalmayınca taşıma iptal edilmedi")
        print("✓ Dolu ekran · eski kartlar ve konumları korundu")

        guard let anchor=desk.panels[pinned.id] else {throw Failure("Sabit kart geri yüklenmedi")}
        let preferred=OrbitLocation(anchor.tile.record)
        let other=OrbitLocation(restored.tile.record)
        let undo=desk.board.undo
        let clip=CGRect(x:shown.maxX-18,y:shown.midY-12,width:24,height:24)
        let corner=CGRect(x:bounds.maxX-24,y:bounds.minY+4,width:20,height:20)
        icons([clip,corner])
        icons([corner,clip])
        desk.reconcile()
        try check(desk.preferences.autoMoveWidgets != true && anchor.frame==shown && restored.frame==expected &&
                  OrbitLocation(anchor.tile.record)==preferred && OrbitLocation(restored.tile.record)==other,
                  "Finder yenilemesi varsayılan yerleşimi değiştirdi")

        icons([corner])
        icons([corner])
        desk.setAutoMoveWidgets(true)
        icons([clip],incomplete:true)
        icons([clip,corner])
        try check(anchor.frame==shown && restored.frame==expected,"Eksik veya tek Finder yanıtı kartı taşıdı")
        icons([corner,clip])
        // The icon covers 18 pt of one card. Only that frame moves by 18+16.
        let shifted=shown.offsetBy(dx:-34,dy:0)
        for _ in 0..<2 {
            try check(anchor.frame==shifted && restored.frame==expected && desk.board.undo==undo &&
                      OrbitLocation(anchor.tile.record)==preferred && OrbitLocation(restored.tile.record)==other,
                      "Sonradan gelen simge sabit kartı, kayıtlı konumu veya geri almayı etkiledi")
            icons([clip,corner])
            desk.reconcile()
        }
        desk.toggleVisibility()
        desk.toggleVisibility()
        try check(anchor.frame==shifted && restored.frame==expected,"Gizleyip gösterme geçici konumu değiştirdi")
        icons([clip,corner])
        icons([corner,clip])
        desk.flush()
        guard let archive=try file.load(),let row=archive.items.first(where:{$0.id==pinned.id}) else {
            throw Failure("Geçici konum sırasında kayıt okunamadı")
        }
        try check(archive.preferences?.autoMoveWidgets==true && OrbitLocation(row)==preferred &&
                  archive.board?.current.placements.first(where:{$0.id==pinned.id})==preferred &&
                  archive.board?.undo==undo,"Geçici konum kayıtlı kartı, profili veya geri almayı ezdi")
        desk.loadArchive(archive)
        try check(desk.panels[pinned.id]?.frame==shifted && desk.panels[mobile.id]?.frame==expected,
                  "Aynı simgelerle geri yükleme farklı yerleşim üretti")
        icons([])
        icons([])
        try check(desk.panels[pinned.id]?.frame==shifted,"Geçici boş Finder yanıtı kartı geri taşıdı")
        icons([])
        try check(desk.panels[pinned.id]?.frame==shown && desk.panels[mobile.id]?.frame==expected,
                  "Engel kalkınca kullanıcı konumu geri gelmedi")
        print("✓ Finder · varsayılan sabit, kararlı çakışmada yalnız bir geçici kayma, kayıt ve geri dönüş")

        desk.setAutoMoveWidgets(false)
        icons([clip])
        icons([clip])
        guard let panel=desk.panels[pinned.id],desk.iconConflicts==[pinned.id],
              let resolve=panel.context().item(withTitle:orbitText("Çakışmayı gider","Move clear of icon")) as? CommandItem else {
            throw Failure("Kullanıcının seçebileceği çakışma çözümü yok")
        }
        resolve.performCommand()
        try check(panel.frame==shifted && panel.tile.origin==shifted.origin && desk.iconConflicts.isEmpty &&
                  desk.panels[mobile.id]?.frame==expected,"Elle çakışma çözümü yalnızca hedef kartı taşımadı")
        desk.undoLayout()
        try check(panel.frame==shown && OrbitLocation(panel.tile.record)==preferred && desk.iconConflicts==[pinned.id],
                  "Elle çözülen çakışma geri alınamadı")
        print("✓ Sağ tıkla çakışmayı giderme ve tek adımda geri alma")
    }

    static func groupPlacement(_ file:LayoutFile,_ bounds:CGRect) throws {
        let desk=Desktop(file:file)
        desk.restore()
        desk.iconProtection.start(desk,observeFinder:false)
        defer {
            desk.iconProtection.stop()
            desk.interruptPlacement()
            if desk.arranging {desk.finishEditing(cancel:true)}
            desk.marquee.stop()
            desk.panels.values.forEach{$0.dispose()}
        }
        let origin=CGPoint(x:bounds.midX.rounded()-220,y:bounds.midY.rounded()-137)
        func card(_ dx:CGFloat,locked:Bool=false)->DeskPanel {
            let t=Tile(PanelID.timer.record(style:.dusk))
            t.compact=true;t.locked=locked
            t.origin=CGPoint(x:origin.x+dx,y:origin.y)
            return desk.install(t)
        }
        let a=card(0),b=card(170),c=card(330,locked:true)
        let first=a.frame,second=b.frame,locked=c.frame
        let start=CGPoint(x:first.midX,y:first.midY)
        func send(_ panel:NSWindow,_ type:NSEvent.EventType,_ point:CGPoint,_ flags:NSEvent.ModifierFlags=[]) throws {
            guard let event=NSEvent.mouseEvent(with:type,location:panel.convertPoint(fromScreen:point),modifierFlags:flags,
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
                context:nil,eventNumber:2,clickCount:1,pressure:type == .leftMouseUp ? 0:1) else {throw Failure("Seçim olayı")}
            panel.sendEvent(event)
        }
        for panel in [a,b,c] {
            let point=CGPoint(x:panel.frame.midX,y:panel.frame.midY)
            for kind in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {try send(panel,kind,point,.command)}
        }
        let pair:Set<UUID>=[a.tile.id,b.tile.id]
        try check(desk.selectedWidgets==pair && a.chrome.highlighted && b.chrome.highlighted && !c.chrome.highlighted,"⌘ çoklu seçim veya kilit")
        desk.selectWidgets([])
        desk.toggleEditing()
        settle()
        guard let surface=NSApp.windows.compactMap({$0 as? MarqueePanel}).first(where:{$0.isVisible && $0.frame.contains(start)}) else {
            throw Failure("Düzenleme seçim yüzeyi açılamadı")
        }
        let corner=CGPoint(x:first.minX-18,y:first.minY-18)
        let top=CGPoint(x:locked.midX,y:locked.maxY+12)
        try send(surface,.leftMouseDown,top)
        try send(surface,.leftMouseDragged,corner)
        try check(desk.selectedWidgets==pair,"Ters yönlü dikdörtgen ile grup seçilemedi")
        try send(surface,.leftMouseUp,corner)
        let end=CGPoint(x:start.x+20,y:start.y+142)
        let icon=CGRect(x:first.maxX+30,y:first.minY+154,width:30,height:28)
        // The two protected outlines leave enough room for this icon in the gap.
        desk.iconProtection.accept(.init(boxes:[icon.insetBy(dx:10,dy:10)],incomplete:false),at:1)
        for cancel in [true,false] {
            try pointer(a,.leftMouseDown,start)
            try pointer(a,.leftMouseDragged,end)
            try check(a.frame==first.offsetBy(dx:20,dy:142) && b.frame==second.offsetBy(dx:20,dy:142) && c.frame==locked,"Grup taşınmadı veya arasındaki boşluk kullanılamadı")
            if cancel {try escape(a)}
            try pointer(a,.leftMouseUp,end)
            if cancel {
                try check(a.frame==first && b.frame==second && !a.hasDrag && !b.partOfDrag,"Esc grup konumunu geri yüklemedi")
            }
        }
        desk.finishEditing(cancel:false)
        try check(!surface.isVisible && desk.selectedWidgets.isEmpty,"Seçim yüzeyi açık kaldı")
        desk.flush()
        let saved=try file.load()
        let positions=saved?.board?.current.placements
        try check(positions?.first(where:{$0.id==a.tile.id})?.origin==a.frame.origin &&
                  positions?.first(where:{$0.id==b.tile.id})?.origin==b.frame.origin && a.frame != first && b.frame != second,"Grup kalıcı değil")
        desk.undoLayout()
        try check(a.frame==first && b.frame==second && c.frame==locked,"Grup tek adımda geri alınamadı")
        print("✓ Dikdörtgen ve ⌘ seçimi · kilit, simgeli boşluk, grup taşıma, Esc, kayıt ve tek geri alma")

        // Start a new drag with one selected card already displaced by Finder.
        // Escape restores visual frames, Undo restores the two user positions.
        let original=[a,b,c].map{OrbitLocation($0.tile.record)}
        let clips=[first,locked].map{CGRect(x:$0.maxX-8,y:$0.midY-12,width:24,height:24)}
        desk.setAutoMoveWidgets(true)
        for time in [2.0,2.6] {
            desk.iconProtection.accept(.init(boxes:clips,incomplete:false),at:time)
        }
        let shifted=first.offsetBy(dx:-24,dy:0)
        try check(a.frame==shifted && b.frame==second && c.frame==locked && desk.board.undo==nil,
                  "Otomatik kayma kilitli veya çakışmayan karta dokundu")
        let lockedMenu=c.context()
        try check(lockedMenu.item(withTitle:orbitText("Çakışmayı gider","Move clear of icon"))==nil &&
                  lockedMenu.item(withTitle:orbitText("Dosyalara erişmek için tümünü gizle","Hide all to access desktop files")) != nil,
                  "Kilitli kartta klasöre erişim menüsü yanlış")
        desk.selectWidgets(pair)
        let from=CGPoint(x:shifted.midX,y:shifted.midY)
        let to=CGPoint(x:from.x-12,y:from.y+142)
        for cancel in [true,false] {
            try pointer(a,.leftMouseDown,from)
            try pointer(a,.leftMouseDragged,to)
            try check(a.frame==shifted.offsetBy(dx:-12,dy:142) && b.frame==second.offsetBy(dx:-12,dy:142) &&
                      c.frame==locked && desk.current.placements==original,"Grup geçici çerçeveden başlayamadı")
            if cancel {try escape(a)}
            try pointer(a,.leftMouseUp,to)
            if cancel {
                try check(a.frame==shifted && b.frame==second && desk.board.undo==nil &&
                          desk.snapshot().board?.current.placements==original,"Esc geçici konumu kaydetti")
            }
        }
        try check(a.tile.origin==a.frame.origin && b.tile.origin==b.frame.origin && desk.board.undo?.placements==original,
                  "Grubun yeni konumu veya önceki kullanıcı tercihleri yanlış")
        desk.undoLayout()
        try check(a.frame==shifted && b.frame==second && c.frame==locked &&
                  desk.snapshot().board?.current.placements==original,"Geri alma geçici konumu tercih olarak kullandı")

        // Keep the obstacle in place while changing a stack's visible member.
        let left=a.tile.id,right=b.tile.id
        desk.join(right,left)
        try check(desk.panels[left]==nil && desk.panels[right]?.frame==shifted,
                  "Yığın oluşturulunca simge koruması kayboldu")
        desk.rotate(right,by:1)
        try check(desk.panels[right]==nil && desk.panels[left]?.frame==shifted &&
                  desk.item(right)?.origin==first.origin && desk.item(left)?.origin==first.origin,
                  "Yığın geçici konumu üyelerinin üzerine yazdı")
        desk.setAutoMoveWidgets(false)
        try check(desk.panels[left]?.frame==first && c.frame==locked && desk.board.undo?.placements==original,
                  "Otomatik kaydırmayı kapatmak yığın konumunu veya geri almayı bozdu")
        print("✓ Geçici konumdan grup taşıma, Esc, geri alma, kilit ve yığın değişimi")
    }

    static func integration(_ file:LayoutFile,_ sentinel:Sentinel,_ bounds:CGRect) throws {
        let desk=Desktop(file:file)
        desk.restore()
        defer {
            desk.placement?.end(at:nil)
            desk.closeLibrary()
            desk.panels.values.forEach{$0.dispose()}
        }
        let center=CGPoint(x:bounds.midX,y:bounds.midY)
        let edge=CGPoint(x:bounds.maxX-8,y:bounds.maxY-8)
        let opposite=CGPoint(x:bounds.minX+9,y:bounds.minY+9)
        let card=Tile(PanelID.friends.record(style:.clear))
        card.origin=CGPoint(x:bounds.minX+20,y:bounds.minY+20)
        card.locked=true
        let live=desk.install(card)
        let old=card.origin
        desk.beginPlacement(card)
        try check(desk.placement==nil && live.frame.origin==old,"Kilitli kart için yerleştirme başladı")
        desk.setPositionLocked(card,false)
        desk.beginPlacement(card)
        guard let panel=desk.placement else {throw Failure("Çalışıyorum önizlemesi yok")}
        settle()
        for p in [edge,opposite,center] {
            panel.follow(p)
            try check(panel.frame.contains(p) && presented(panel,at:p),"Ani harekette imleç önizleme dışında")
        }
        try check(card.origin==old && live.frame.origin==old,"Onaylanmadan eski kart taşındı")
        try click(panel,center)
        try check(desk.placement==nil && !panel.isVisible && presented(sentinel,at:center),
                  "Yerleşim kapanmadı")
        try check(abs(live.frame.midX-center.x)<=1 && abs(live.frame.midY-center.y)<=1 &&
                  card.origin==live.frame.origin && card.origin != old &&
                  desk.items.count==1 && desk.panels[card.id]===live && !card.locked,"Kart kimliği veya konumu hatalı")
        print("✓ Konum kilidi, kilit açıldıktan sonra ani hareket ve tek tıkla onay")
        // The click is still inside the moving panel, but one frame newer
        // than the last rendered center. Its position must win.
        desk.beginPlacement(card)
        guard let moving=desk.placement else {throw Failure("İkinci önizleme açılamadı")}
        moving.follow(center)
        let last=CGPoint(x:center.x+37,y:center.y-29)
        try click(moving,last)
        try check(desk.placement==nil && abs(live.frame.midX-last.x)<=1 && abs(live.frame.midY-last.y)<=1 &&
                  desk.items.count==1,"Önizleme merkezi güncel tıklama noktasını geçersiz kıldı")
        print("✓ Son kareden farklı tıklama noktasına yerleşim")
        let confirmed=card.origin
        desk.flush()
        guard let restored=try file.load(),let row=restored.items.first(where:{$0.id==card.id}),
              let saved=restored.board?.current.placements.first(where:{$0.id==card.id}) else {
            throw Failure("Kayıt geri okunamadı")
        }
        try check(row.origin==confirmed && saved.origin==confirmed && saved.spot != nil,"Kalıcı konum yanlış")
        desk.loadArchive(restored)
        guard let item=desk.item(card.id),let actual=desk.panels[card.id] else {throw Failure("Kayıt yüklenmedi")}
        try check(actual.frame.origin==confirmed && item.origin==confirmed,"Yeniden yüklemede eski konuma dönüldü")
        print("✓ Arşiv ve profil konumu, yeniden yüklemede kalıcı")

        let timer=Tile(PanelID.timer.record(style:.liquid,scale:1.25),preview:true)
        desk.beginPlacement(timer)
        guard let preview=desk.placement else {throw Failure("Timer önizlemesi yok")}
        settle()
        preview.follow(edge)
        try click(preview,edge)
        guard desk.placement==nil,desk.items.count==2,
              let pinned=desk.items.first(where:{$0.panel == .timer}),let countdown=desk.panels[pinned.id] else {
            throw Failure("Yeni Timer eklenemedi")
        }
        try check(abs(countdown.frame.maxX-bounds.maxX)<=1 && abs(countdown.frame.maxY-bounds.maxY)<=1,
                  "Timer görünür alanın kenarına hizalanmadı")
        print("✓ Yeni Timer, ölçek ve sağ üst köşede görünür sınır")

        var weakRefs:[Reference]=[]
        for i in 0..<10 {
            try autoreleasepool {
                var completions=0
                let session=PlacementPanel(source:item){point in
                    if point==nil {completions+=1}
                }
                weakRefs.append(Reference(session))
                session.start()
                session.displayIfNeeded()
                session.follow(center)
                if i.isMultiple(of:2) {
                    try click(session,center,.rightMouseDown)
                } else {
                    try escape(session)
                }
                try check(!session.isVisible && presented(sentinel,at:center) && completions==1,
                          "Sağ tık veya Esc önizlemeyi kapatmadı")
            }
        }
        settle(0.25)
        try check(weakRefs.allSatisfy{$0.panel==nil},"Kapanan önizlemeler serbest kalmadı")
        try check(item.origin==confirmed && desk.items.count==2,"İptal konumu veya kart sayısını değiştirdi")
        print("✓ Sağ tık ve Esc iptali, 10/10 önizleme serbest bırakıldı")
        sentinel.orderOut(nil)
        try catalog(desk,bounds,entry:.panel(.friends),group:.all,query:"çalışıyorum")
        desk.editing=nil
        desk.closeLibrary()
        settle()
        try catalog(desk,bounds,entry:.tool(.pomodoro),group:.time,query:"pomodoro")
    }

    static func catalog(_ desk:Desktop,_ bounds:CGRect,entry:CatalogEntry,group:OrbitTab,query:String) throws {
        desk.query=query
        desk.tab=group
        desk.show(activate:false)
        guard let win=desk.window as? CatalogWindow,let content=win.contentView else {
            throw Failure("Katalog açılamadı")
        }
        // Keep the generated catalog off the user's work area. NSWindow.sendEvent
        // still dispatches to the actual rendered SwiftUI/AppKit overlay.
        let left=NSScreen.screens.map{$0.frame.minX}.min() ?? 0
        win.setFrameOrigin(CGPoint(x:left-win.frame.width-4096,y:0))
        let expected="orbit.thumbnail.\(entry.dragKey)"
        func find(_ v:NSView)->NSView? {
            if v.identifier?.rawValue==expected {return v}
            for next in v.subviews {if let match=find(next) {return match}}
            return nil
        }
        for _ in 0..<24 where find(content)==nil {
            settle(0.05)
            content.layoutSubtreeIfNeeded()
            win.displayIfNeeded()
        }
        guard let handle=find(content),handle.bounds.width>4,handle.bounds.height>4 else {
            throw Failure("\(entry.name) kartındaki sürükleme yüzeyi bulunamadı")
        }
        let start=handle.convert(CGPoint(x:handle.bounds.midX,y:handle.bounds.midY),to:nil)
        let drop=CGPoint(x:bounds.midX-50,y:bounds.midY+20)
        let initial=Set(desk.items.map(\.id))
        let occupied=desk.panels.mapValues(\.frame)
        try check(occupied.values.contains{$0.contains(drop)},"Katalog hedefi dolu bir noktada olmalı")
        func event(_ type:NSEvent.EventType,_ point:CGPoint,throughApplication:Bool=false) throws {
            guard let e=NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],
                     timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,
                     eventNumber:12,clickCount:1,pressure:type == .leftMouseUp ? 0:1)
            else {throw Failure("Katalog fare olayı üretilemedi")}
            if throughApplication {NSApp.sendEvent(e)} else {win.sendEvent(e)}
        }
        // A canceled gesture must neither open the inspector nor eat the next click.
        try event(.leftMouseDown,start)
        try event(.leftMouseUp,start)
        try check(entry.matches(desk.editing) && desk.placement==nil,"Kısa katalog tıklaması ayrıntıyı açmadı")
        desk.editing=nil
        try event(.leftMouseDown,start)
        try event(.leftMouseDragged,CGPoint(x:start.x+14,y:start.y))
        try check(win.alphaValue==0 && desk.placement != nil,"Katalog sürükleme önizlemesi açılmadı")
        desk.interruptPlacement()
        try event(.leftMouseUp,start)
        try check(desk.placement==nil && win.alphaValue>0 && desk.catalogDragMonitor==nil &&
                  desk.editing==nil && desk.items.count==initial.count,"Katalog iptalinde gizli pencere veya yeni kart kaldı")
        print("✓ Katalog kısa tık, iptal, gecikmiş bırakma ve görünürlüğün geri gelmesi")
        try event(.leftMouseDown,start)
        try event(.leftMouseDragged,CGPoint(x:start.x+2,y:start.y))
        try check(desk.placement==nil,"Küçük bir tıklama titreşimi kartı sürükledi")
        try event(.leftMouseDragged,win.convertPoint(fromScreen:CGPoint(x:drop.x+70,y:drop.y-42)))
        guard let placement=desk.placement,placement.isCatalogDrag else {
            throw Failure("Katalog kartından sürükleme başlamadı")
        }
        try check(desk.items.count==initial.count,"Bırakmadan kart eklendi")
        // Route through NSApplication to exercise the local drag monitor as well.
        try event(.leftMouseDragged,win.convertPoint(fromScreen:CGPoint(x:drop.x+12,y:drop.y-9)),throughApplication:true)
        try event(.leftMouseUp,win.convertPoint(fromScreen:drop),throughApplication:true)
        settle()
        guard desk.placement==nil,!placement.isVisible,desk.items.count==initial.count+1,
              let tile=desk.items.first(where:{!initial.contains($0.id)}),entry.matches(tile),
              let panel=desk.panels[tile.id] else {throw Failure("Bırakma tam bir kart eklemedi")}
        let proposal=CGPoint(x:drop.x-panel.frame.width/2,y:drop.y-panel.frame.height/2)
        let nearest=FreePlacement(in:bounds,size:panel.frame.size,avoiding:Array(occupied.values),
                                  density:panel.screen?.backingScaleFactor ?? 1).nearest(to:proposal)
        try check(panel.frame.origin==nearest && tile.origin==panel.frame.origin &&
                  occupied.allSatisfy { id,rect in
                      desk.panels[id]?.frame==rect && !rect.insetBy(dx:-5.99,dy:-5.99).intersects(panel.frame)
                  },"Katalog bırakma konumu çakıştı veya son olaya en yakın boş konum seçilmedi")
        try check(desk.catalogDragMonitor==nil && win.alphaValue>0,
                  "Katalog sürükleme izleyicisi veya geçirgenliği sıfırlanmadı")
        print("✓ Katalog penceresi ve gerçek \(entry.name) kartında sürükle–bırak, eşik ve son noktaya en yakın boş alan")
    }
}
