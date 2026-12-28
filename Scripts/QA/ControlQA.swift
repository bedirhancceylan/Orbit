import AppKit
import SceneKit
import SwiftUI

@main @MainActor
enum ControlQA {
    struct Failure:Error,CustomStringConvertible {
        let description:String
        init(_ value:String){description=value}
    }
    static func check(_ value:Bool,_ message:String)throws {
        if !value {throw Failure(message)}
    }
    static func settle(_ seconds:Double=0.08) {
        RunLoop.main.run(until:Date().addingTimeInterval(seconds))
    }
    static func children(_ view:NSView)->[NSView] {
        [view]+view.subviews.flatMap{children($0)}
    }
    static func send(_ panel:DeskPanel,_ kind:NSEvent.EventType,_ p:CGPoint,_ flags:NSEvent.ModifierFlags=[])throws {
        guard let event=NSEvent.mouseEvent(with:kind,location:p,modifierFlags:flags,timestamp:ProcessInfo.processInfo.systemUptime,
            windowNumber:panel.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:kind == .leftMouseUp ? 0:1)
        else{throw Failure("Olay üretilemedi")}
        panel.sendEvent(event)
    }
    static func tryCard(_ kind:Kind,scale:Double,root:URL)throws {
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent(UUID().uuidString)))
        desk.restore()
        defer {desk.panels.values.forEach{$0.dispose()};desk.flush()}
        let tile=Tile(Desk.Record(kind:kind,locked:false,finish:.dusk,scale:scale),preview:false)
        guard let area=NSScreen.main?.visibleFrame else{throw Failure("Etkin ekran gerekli")}
        tile.origin=CGPoint(x:area.midX-tile.scaled.width/2,y:area.midY-tile.scaled.height/2)
        let panel=desk.install(tile)
        panel.level = .popUpMenu
        panel.orderFrontRegardless()
        panel.contentView?.layoutSubtreeIfNeeded()
        settle(0.26)
        let views=children(panel.contentView!)
        let knobs=views.compactMap{$0 as? WidgetKnob}
        let label="\(kind) · \(scale)"
        let old=panel.frame
        if kind == .note {
            guard let marker=panel.inputAreas.allObjects.first(where:{!$0.scrollOnly && !$0.visibleRect.isEmpty}) else{throw Failure("Not alanı kaydolmadı")}
            let p=marker.convert(CGPoint(x:marker.bounds.midX,y:marker.bounds.midY),to:nil)
            try check(marker.contains(p,scroll:false),"Not bölgesi metin alanıyla uyuşmuyor")
            print("✓ Not editörü · canlı metin bölgesi")
            return
        }
        try check(knobs.count==(kind == .mac ? 2:1),"\(label) · sürgüler bulunamadı")
        let scene=views.compactMap{$0 as? SCNView}.first
        for knob in knobs {
            for state in 0...2 {
                tile.locked=state==2
                desk.selectWidgets(state==1 ? [tile.id]:[])
                settle(0.025)
                let before=scene?.scene?.rootNode.childNodes.first?.eulerAngles.y
                let start=knob.convert(CGPoint(x:knob.bounds.width*0.3,y:knob.bounds.midY),to:nil)
                let end=knob.convert(CGPoint(x:knob.bounds.width*0.84,y:knob.bounds.midY),to:nil)
                let left=knob.convert(CGPoint(x:knob.bounds.width*0.08,y:knob.bounds.midY),to:nil)
                try send(panel,.leftMouseDown,start)
                try check(!panel.hasDrag && knob.isSliding,"\(label) · mouseDown sürgüye ulaşmadı · \(state) · \(start) · \(String(describing:panel.contentView?.hitTest(start)))")
                try send(panel,.leftMouseDragged,left)
                let value=knob.doubleValue
                try send(panel,.leftMouseDragged,end)
                try send(panel,.leftMouseUp,end)
                settle(0.045)
                try check(!knob.isSliding && knob.doubleValue>value+0.6*(knob.maxValue-knob.minValue) && knob.binding?.wrappedValue==knob.doubleValue,"\(label) · değer değişmedi")
                try check(panel.frame==old && tile.origin==old.origin && !panel.hasDrag,"\(label) · kart kaydı")
                if state==0 && knob.maxValue>3 {
                    let after=scene?.scene?.rootNode.childNodes.first?.eulerAngles.y
                    try check(before != nil && before != after,"\(label) · model açısı değişmedi")
                }
            }
            tile.locked=false
            let pos=knob.convert(CGPoint(x:knob.bounds.midX,y:knob.bounds.midY),to:nil)
            try send(panel,.leftMouseDown,pos,.option)
            try check(panel.hasDrag && !knob.isSliding,"\(label) · ⌥ ile kart taşıma")
            try send(panel,.leftMouseUp,pos,.option)
        }
        print("✓ \(label) · \(knobs.count) sürgü · tek, seçili, kilitli ve ⌥ · kart sabit")
    }
    static func movedFolder(root:URL)throws {
        guard let area=NSScreen.main?.visibleFrame,area.width>=1024,area.height>=700 else{return}
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent("moving-folder.json")))
        desk.restore()
        desk.iconProtection.start(desk)
        defer {desk.iconProtection.stop();desk.panels.values.forEach{$0.dispose()};desk.flush()}
        let original=CGPoint(x:area.minX+142,y:area.maxY-482)
        let side=CGRect(x:area.minX-6,y:area.maxY-148,width:132,height:106)
        let moved=side.offsetBy(dx:435,dy:-94)
        func folder(_ cell:CGRect){
            desk.iconProtection.accept(.init(boxes:[cell],incomplete:false))
        }
        folder(side)
        let tile=Tile(Desk.Record(kind:.mac,origin:original,locked:false,finish:.dusk),preview:true)
        let panel=desk.install(tile)
        panel.level = .popUpMenu
        panel.orderFrontRegardless()
        try check(panel.frame.origin==original,"İlk konum değişti")
        let before=panel.frame
        folder(moved)
        let protected=moved.insetBy(dx:-16,dy:-16)
        try check(before.intersects(moved) && !panel.frame.intersects(protected) && panel.frame.maxX==protected.minX,"Klasör ortaya taşınınca kart kaymadı")
        let grab=CGPoint(x:panel.frame.midX,y:panel.frame.midY)
        let target=CGPoint(x:before.midX,y:before.midY)
        try send(panel,.leftMouseDown,panel.convertPoint(fromScreen:grab))
        try send(panel,.leftMouseDragged,panel.convertPoint(fromScreen:target))
        try check(!panel.frame.intersects(protected),"Kaydırılan kart yeni klasörü örttü")
        try send(panel,.leftMouseUp,panel.convertPoint(fromScreen:target))
        try check(!panel.frame.intersects(protected) && panel.frame.origin==tile.origin,"Kayıt simgeyi örttü")
        let middle=CGRect(x:area.midX-66,y:area.midY-53,width:132,height:106)
        folder(middle)
        panel.manualMove(CGPoint(x:area.minX,y:area.minY))
        try check(panel.frame.minX==area.minX,"Finder konum vermesine rağmen boş kenar kapalı")
        panel.manualMove(CGPoint(x:area.midX-176,y:area.midY-176))
        try check(!panel.frame.intersects(middle.insetBy(dx:-16,dy:-16)),"Merkezdeki klasör kapandı")
        print("✓ Bilgisayarım · klasör kenardan ortaya · otomatik kayma, yeniden sürükleme, periferide serbest alan ve 16 pt")
    }
    static func main(){
        do {
            _=NSApplication.shared
            NSApp.setActivationPolicy(.accessory)
            NSApp.finishLaunching()
            guard let root=ProcessInfo.processInfo.environment["ORBIT_TEST_ROOT"],root.hasPrefix(FileManager.default.currentDirectoryPath+"/.build/QA/run.") else{throw Failure("Test ortamı gerekli")}
            try movedFolder(root:URL(fileURLWithPath:root))
            for kind:Kind in [.concert,.mac,.landscape,.hourglass,.note] {
                for scale in [1.0,0.75,1.25] {try tryCard(kind,scale:scale,root:URL(fileURLWithPath:root))}
            }
        }catch {print("Kontrol hatası · \(error)");exit(1)}
    }
}
