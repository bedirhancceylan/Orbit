import SwiftUI
import AppKit

@main @MainActor enum InkQA {
    static let output=URL(fileURLWithPath:CommandLine.arguments.dropFirst().first ?? ".build/Review",isDirectory:true)
    static func snapshot<V:View>(_ content:V,_ name:String,_ size:CGSize,density:Int=1) throws {
        let view=NSHostingView(rootView:content)
        view.frame=CGRect(origin:.zero,size:size)
        let win=NSWindow(contentRect:view.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        win.appearance=NSAppearance(named:.aqua)
        win.isReleasedWhenClosed=false
        win.contentView=view
        // Render only this offscreen test window, without capturing the desktop.
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until:.now+0.26)
        view.layoutSubtreeIfNeeded()
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width)*density,pixelsHigh:Int(size.height)*density,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        rep.size=size
        view.cacheDisplay(in:view.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name+".png"))
        win.contentView=nil
        win.close()
        print("✓",name)
    }
    static func grid(_ states:[InkState],_ name:String) throws {
        let rows=(states.count+1)/2
        let content=Grid(horizontalSpacing:16,verticalSpacing:16){
            ForEach(0..<rows,id:\.self){row in
                GridRow {
                    ForEach(0..<2,id:\.self){col in
                        let index=row*2+col
                        if index<states.count {InkSurface(state:states[index])}
                    }
                }
            }
        }.padding(16).background(Color(white:0.94))
        try snapshot(content,name,CGSize(width:688,height:184*rows+16))
    }
    static func main() throws {
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],env["TMPDIR"]==root,env["CFFIXED_USER_HOME"]==env["HOME"] else{exit(2)}
        _=NSApplication.shared
        OrbitLanguage.english=false
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("Ink.json")))
        try snapshot(FirstLogin(desk:desk,social:desk.social,stored:nil,welcome:true),"Ink-Welcome",CGSize(width:908,height:616))
        desk.restore()
        try grid(InkDesign.allCases.map(\.sample),"Ink-Family")
        try grid([.shuttle("Kadıköy","10 Mar 14:55",0,scheduled:true),.shuttle("Kadıköy","1 dk",1,scheduled:true),
            InkDesign.study.sample,.timer(left:900,total:1500,running:false,caption:"Duraklatıldı",study:true,rest:false,canSet:false),
            .timer(left:900,total:1500,running:true,caption:"Fizik",study:true,rest:false,canSet:false),
            .timer(left:0,total:1500,running:false,caption:"Tamamlandı",study:true,rest:false,canSet:false),
            .tasks([]),.today(.init(at:.now,calendar:.current,study:[],all:[])),
            .tasks([.init(title:"Raporu yaz",course:"Fizik")]),.shuttle("Kampüs","30 dk",0.45,scheduled:true),
            CampusAgenda().ink(at:.now,live:[],permitted:false,index:0),
            CampusAgenda(calendarID:"test").ink(at:.now,live:[],permitted:false,index:0)],"Ink-Bounds")
        try snapshot(Library(desk:desk),"Ink-Catalog",CGSize(width:952,height:696))
        try snapshot(Library(desk:desk,section:.discover),"Ink-New",CGSize(width:952,height:696))
        try snapshot(Library(desk:desk,section:.system),"Ink-System",CGSize(width:952,height:696))
        try snapshot(Library(desk:desk,section:.system),"Ink-System-2x",CGSize(width:952,height:696),density:2)
        OrbitLanguage.english=true
        try snapshot(Library(desk:desk,section:.discover),"Ink-New-EN",CGSize(width:952,height:696))
        OrbitLanguage.english=false
        try snapshot(Library(desk:desk,section:.daily).environment(\.colorScheme,.dark),"Ink-Dark",CGSize(width:952,height:696))
        try snapshot(Library(desk:desk),"Ink-Narrow",CGSize(width:540,height:600))
        desk.inkCollection=false
        try snapshot(Library(desk:desk),"Ink-Directory",CGSize(width:952,height:696))
        desk.tab = .time
        try snapshot(Library(desk:desk),"Ink-Time",CGSize(width:952,height:696))
        desk.tab = .all
        desk.inkCollection=true
        desk.board.inkFavorites=[InkDesign.timer.rawValue,InkDesign.cpu.rawValue]
        desk.board.toolFavorites=[.pomodoro]
        desk.tab = .favorites
        try snapshot(Library(desk:desk),"Ink-Favorites",CGSize(width:952,height:696))
        desk.board.inkFavorites=nil
        desk.board.toolFavorites=nil
        desk.tab = .all
        desk.query="Ders Odak"
        try snapshot(Library(desk:desk),"Ink-Search",CGSize(width:1150,height:690))
        desk.query=""
        desk.editing=InkDesign.study.draft(desk)
        try snapshot(Library(desk:desk),"Ink-Inspector",CGSize(width:1190,height:760))
        precondition(desk.items.isEmpty && desk.current.placements.isEmpty && desk.activeTimers.isEmpty)
        desk.editing=nil
        try snapshot(Inspector(desk:desk,tile:Tile(InkDesign.study.draft(desk).record),local:true),"Card-Focus",CGSize(width:396,height:594))
        try snapshot(Inspector(desk:desk,tile:Tile(InkDesign.timer.draft(desk).record),local:true),"Card-Timer",CGSize(width:396,height:594))
        try snapshot(Inspector(desk:desk,tile:Tile(InkDesign.rain.draft(desk).record),local:true),"Card-Location",CGSize(width:396,height:480))
        try snapshot(CommunitySheet(desk:desk,model:desk.social),"Card-Friends",CGSize(width:374,height:385))
        desk.writable=false
        CatalogEntry.ink(.study).toggleFavorite(in:desk)
        precondition(desk.board.inkFavorites==nil)
        desk.writable=true
        let area=CGRect(x:0,y:0,width:1120,height:720)
        let cards=desk.planInkWork(in:area,avoiding:[])!
        for card in cards {desk.track(card,restoring:false);desk.board.current.put(OrbitLocation(card.record))}
        try snapshot(OrbitHub(desk:desk),"Ink-Hub",CGSize(width:692,height:582))
        let group=Grid(horizontalSpacing:16,verticalSpacing:16) {
            GridRow {Card(tile:cards[0]);Card(tile:cards[1])}
            GridRow {Card(tile:cards[2]);Card(tile:cards[3])}
        }.padding(16).background(Color(white:0.94))
        try snapshot(group,"Ink-Desktop",CGSize(width:688,height:384))
        precondition(desk.activeTimers.isEmpty && desk.planInkWork(in:area,avoiding:[])?.isEmpty == true)
        desk.flush()
        precondition(desk.failure == nil)
        print("✓ Read-only favorite, desktop, duplicate selection, save")
        // Exercise the same NSPanel installation path as the confirmed button.
        let location=URL(fileURLWithPath:root).appendingPathComponent("placed.json")
        let live=Desktop(file:LayoutFile(url:location))
        live.restore()
        defer {live.panels.values.forEach{$0.dispose()}}
        live.addInkWork()
        let ids=live.current.exposed
        precondition(ids.count==4 && live.panels.count==4 && live.activeTimers.isEmpty)
        precondition(Set(live.visibleItems.compactMap(\.inkDesign))==Set(InkDesign.work))
        precondition(live.panels.values.allSatisfy{$0.canFit})
        live.addInkWork()
        precondition(live.current.exposed==ids && live.items.count==4)
        let timer=live.visibleItems.first{$0.inkDesign == .study}!
        timer.locked=true
        let origin=timer.origin
        live.editing=InkDesign.timer.draft(live)
        live.pin(live.editing!)
        precondition(live.editing==nil && live.items.count==5 && timer.origin==origin)
        live.panels[timer.id]!.edit()
        precondition(live.cardPanel?.cardID==timer.id && live.window==nil && live.editing==nil)
        live.show(timer)
        precondition(live.cardPanel?.isVisible==true && live.window==nil)
        timer.setStudyMode(false)
        precondition(timer.inkDesign == .timer && timer.locked)
        timer.setStudyMode(true)
        precondition(timer.inkDesign == .study && timer.origin==origin)
        live.showPeersPanel()
        precondition(live.cardPanel?.isVisible==true && live.cardPanel?.cardID==nil && live.window==nil)
        live.cardPanel?.cancelOperation(nil)
        RunLoop.main.run(until:.now+0.08)
        precondition(live.cardPanel==nil && live.window==nil)
        print("✓ Locked card, normal ↔ study, standalone peers and Escape without creating a catalog")
        live.flush()
        let saved=try LayoutFile(url:location).load()
        precondition(saved?.items.count==5 && saved?.items.first(where:{$0.id==timer.id})?.locked==true)
        print("✓ Confirmed layout installs four native panels once, quick add closes Inspector and preserves locked origin")
        let fresh=URL(fileURLWithPath:root).appendingPathComponent("NewProfile")
        let login=Desktop(file:LayoutFile(url:fresh.appendingPathComponent("layout.json")))
        precondition(OrbitAdmission.inspect(login.file) == .fresh)
        login.admissionWindow=NSWindow()
        try FileManager.default.createDirectory(at:fresh,withIntermediateDirectories:false)
        try Data([1]).write(to:login.file.backup)
        precondition(!login.beginLocalWorkspace() && !login.hasStarted)
        login.admissionWindow=nil
        print("✓ A backup arriving after welcome blocks local entry")
    }
}
