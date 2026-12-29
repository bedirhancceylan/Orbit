import SwiftUI

/// Available only via an explicit QA launch, never set as the user's wallpaper.
struct TimerWaves: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x:size.width/524, y:size.height/422)
            c.fill(Path(CGRect(x:0,y:0,width:524,height:422)),with:.linearGradient(Gradient(colors:[.rgb(0x13193b),.rgb(0x31245c)]),startPoint:.zero,endPoint:CGPoint(x:525,y:0)))
            func wave(_ color: Int, _ y: Double, _ points: [[Double]]) {
                var path = Path()
                path.move(to:.init(x:0,y:y))
                for a in points {
                    path.addCurve(to:.init(x:a[4],y:a[5]),control1:.init(x:a[0],y:a[1]),control2:.init(x:a[2],y:a[3]))
                }
                path.addLine(to:.init(x:524,y:425)); path.addLine(to:.init(x:0,y:425)); path.closeSubpath()
                c.fill(path,with:.linearGradient(Gradient(colors:[.rgb(color), Color.rgb(color).mix(with:.white,by:0.045)]),startPoint:.zero,endPoint:CGPoint(x:524,y:0)))
                c.stroke(path,with:.color(.white.opacity(0.16)),lineWidth:0.9)
            }
            wave(0x271e6e,113,[[87,79,184,82,270,51],[319,33,362,8,389,-10],[434,-15,500,-18,524,-30]])
            wave(0x402c9d,156,[[104,142,150,137,254,83],[350,34,401,17,524,74]])
            wave(0x6240c9,212,[[98,181,170,119,245,117],[352,112,443,210,524,218]])
            wave(0x8558f1,245,[[106,184,169,209,263,254],[337,292,410,326,524,299]])
            wave(0x5966ef,283,[[80,274,166,383,293,394],[382,401,451,372,524,364]])
        }
    }
}

struct DialComparison: View {
    var pair = false
    var body: some View {
        ZStack {
            TimerWaves()
            if pair {
                HStack(spacing:32) {
                    example(96)
                    example(204)
                }
            } else { example(296).offset(x:0,y:-0.5) }
        }
        .frame(width:524,height:pair ? 188 : 422)
        .clipShape(RoundedRectangle(cornerRadius: 30,style:.continuous))
        .background(Color.rgb(0x1b1e41))
    }
    private func example(_ width: CGFloat) -> some View {
        var r = PanelID.timer.record()
        r.compact = width == 96
        let t = Tile(r,preview:true)
        return WidgetSurface(size:t.size,style:.liquid) { Dial(tile:t) }
            .scaleEffect(width / t.size.width)
            .frame(width:width,height:width == 296 ? 139 : 96)
    }
}

struct PanoramaWaves: View {
    var body: some View {
        Canvas { c,s in
            c.scaleBy(x:s.width/2048,y:s.height/824)
            c.fill(Path(CGRect(x:0,y:0,width:2048,height:824)), with:.linearGradient(Gradient(colors:[.rgb(0x2b245c),.rgb(0x915eb2),.rgb(0x463f96)]),startPoint:.zero,endPoint:CGPoint(x:0,y:825)))
            func layer(_ colors: [Int], _ start: CGFloat,_ end: CGFloat,_ points:[[CGFloat]]) {
                var path = Path()
                path.move(to:CGPoint(x:0,y:start))
                for q in points { path.addCurve(to:CGPoint(x:q[4],y:q[5]),control1:CGPoint(x:q[0],y:q[1]),control2:CGPoint(x:q[2],y:q[3])) }
                path.addLine(to:CGPoint(x:2048,y:830));path.addLine(to:CGPoint(x:0,y:830));path.closeSubpath()
                c.fill(path, with:.linearGradient(Gradient(colors:colors.map(Color.rgb)),startPoint:CGPoint(x:0,y:start),endPoint:CGPoint(x:2048,y:end)))
            }
            layer([0x9a559d,0x935cb4,0x7d67cb,0x4946b7],302,120,[[460,326,862,384,1250,65],[1560,-174,1740,305,2048,92]])
            layer([0xbe50b7,0x8a4ca6,0x6850bb,0x5046b6],113,560,[[255,135,368,380,677,244],[995,106,1173,70,1437,322],[1645,514,1893,153,2048,255]])
            layer([0xc052d4,0x8d4aa2,0x5844aa,0x4038a0],336,565,[[428,556,485,233,899,433],[1217,586,1257,247,1654,368],[1895,477,1964,299,2048,278]])
            layer([0x7351a7,0x675db7,0x6356b4,0x6f50b4],684,644,[[281,591,407,344,797,415],[1105,471,1263,555,1477,557],[1747,550,1898,339,2048,360]])
            layer([0x8055bb,0x8551c8,0x4337a6,0x6759c7],703,745,[[426,551,654,601,906,724],[1312,926,1639,497,2048,460]])
            layer([0x472964,0x291d51,0x181c37,0x2a2452],811,795,[[307,808,484,581,733,768],[1073,1009,1417,677,1670,739],[1920,808,1967,729,2048,756]])
            c.fill(Path(CGRect(origin:.zero,size:.init(width:2048,height:824))),with:.linearGradient(Gradient(stops:[.init(color:.clear,location:0.82),.init(color:Color.rgb(0x11162e).opacity(0.84),location:1)]),startPoint:.zero,endPoint:CGPoint(x:0,y:824)))
        }
    }
}

struct Panorama: View {
    static let positions: [(Int,Int)] = [
        (25,21),(426,21),(559,155),(25,289),(292,289),(559,289),
        (25,422),(292,422),(25,556),(292,556),(559,556),(25,689),
        (827,314),(1328,155),(1328,289),(1328,422),(1595,21),(1595,289),
        (1595,422),(1862,21),(1862,289),(1862,422),(1862,689)
    ]
    let style: Finish
    var extended = false
    var body: some View {
        ZStack(alignment:.topLeading) {
            PanoramaWaves().frame(width: extended ? 2136 : 2048,height:824)
            ForEach(PanelID.allCases.prefix(23)) { id in
                let pt = Self.positions[id.rawValue-1]
                let item = Tile(id.record(style:style),preview:true)
                Card(tile:item).offset(x:CGFloat(pt.0),y:CGFloat(pt.1))
            }
        }.frame(width:extended ? 2136 : 2048,height:824,alignment:.topLeading).clipped().allowsHitTesting(false)
    }
}

/// No personal windows or wallpaper are captured. Only the running app's own
/// content view is drawn. Each capture is rasterized at one pixel per design unit.
@MainActor enum VisualCheck {
    static let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".build/Review")
    static func run() throws {
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        try capture(OrbitLaunchFrame(elapsed:0.50),width:940,height:640,name:"Launch")
        try capture(DialComparison(), width:524,height:422,name:"Timer-A")
        try capture(DialComparison(pair:true),width:524,height:188,name:"Timer-Pair")
        for (style,name) in [(Finish.clear,"Clear"),(.liquid,"Liquid"),(.dusk,"Dark")] {
            try capture(Panorama(style:style),width:2048,height:824,name:"B-"+name)
        }
        try capture(Panorama(style:.dusk,extended:true),width:2136,height:824,name:"B-Complete")
        try composite()
        let library = Desktop(file:.init(url:root.appendingPathComponent("unused.json")))
        desktopWindow(library)
        try capture(Library(desk:library).environment(\.colorScheme,.dark),width:1160,height:794,name:"Gallery")
        for group in [OrbitTab.time,.tools,.code,.wellbeing,.visuals,.workspace,.system,.finance,.leisure,.everyday,.study,.campus] {
            library.tab=group
            try capture(Library(desk:library).environment(\.colorScheme,.dark),width:1160,height:794,name:"Category-"+group.rawValue)
        }
        library.tab = .all
        let sources=Desktop(file:.init(url:root.appendingPathComponent("unusedSources.json")))
        let demo:[PanelID]=[.weather,.air,.radar,.stock,.currency,.devices,.music,.audio]
        for key in demo {sources.track(Tile(key.record()),restoring:true)}
        sources.board=OrbitBoard(sources.items.map(\.record))
        try capture(ConnectionCenter(desk:sources).environment(\.colorScheme,.dark),width:530,height:696,name:"Connections")
        let room=Desktop(file:.init(url:root.appendingPathComponent("unusedCommunity.json")))
        let personal=Tile(PanelID.friends.record())
        personal.desktop=room
        let offline=Community(focus:room.focus,defaults:UserDefaults(suiteName:UUID().uuidString)!,serviceURL:nil)
        room.social=offline
        try capture(FirstLogin(desk:room,social:offline,stored:nil).environment(\.colorScheme,.dark),width:510,height:616,name:"FirstLogin")
        let limitTile=Tile(PanelID.limits.record(style:.dusk),preview:true)
        try capture(Card(tile:limitTile,shadow:false),width:386,height:252,name:"Limits")
        let signIn=Community(focus:room.focus,serviceURL:"https://orbit.example.invalid",fetchOptions:{_ in CommunityResponse(version:1,emailEnabled:true,googleEnabled:true)})
        try capture(CommunitySheet(desk:room,model:offline).environment(\.colorScheme,.dark),width:510,height:588,name:"Community")
        try capture(CommunitySheet(desk:room,model:signIn).environment(\.colorScheme,.light),width:510,height:588,name:"Login")
        try capture(PlaceBrowser(current:nil,shortcuts:PlaceMatch.shortcuts,needsZone:false,choose:{_ in},close:{}).environment(\.colorScheme,.dark),width:345,height:452,name:"Cities")
        let focusDesk=ZStack{OrbitBackdrop(mode:0);HStack(spacing:16){Card(tile:personal);Card(tile:Tile(PanelID.desk.record()))}}
        try capture(focusDesk,width:714,height:312,name:"Company")
        let signup=[PanelID.radar,.stock,.currency,.files,.clipboard,.music].map{Tile($0.record())}
        let join=ZStack{
            OrbitBackdrop()
            HStack(spacing:16) {
                Card(tile:signup[0])
                VStack(spacing:16){Card(tile:signup[1]);Card(tile:signup[2])}
                VStack(spacing:16){Card(tile:signup[3]);Card(tile:signup[4])}
            }
        }
        try capture(join.environment(\.colorScheme,.dark),width:846,height:310,name:"Join")
        library.firstRun=true
        try capture(Library(desk:library).environment(\.colorScheme,.light),width:940,height:716,name:"Welcome")
        library.firstRun=false
        let t = Tile(PanelID.timer.record(),preview:true)
        t.timer.configure(minutes:90)
        library.editing = t
        try capture(Library(desk:library).environment(\.colorScheme,.dark),width:1160,height:794,name:"Details")
        try capture(Inspector(desk:library,tile:t),width:384,height:766,name:"Timer-90")
        library.editing=nil
        let study=ProfileType.study.starters.map { pair -> Tile in
            let tile=library.draft(pair.0,in:.study)
            if tile.panel == .timer {tile.label="CS306"}
            return tile
        }
        let campus=[library.draft(.shuttle),library.draft(.calendar,in:.campus),library.draft(.weather)]
        for t in study {library.track(t,restoring:false)}
        var board=OrbitBoard(study.map(\.record))
        board.current.type = .study
        board.favorites=[.timer,.friends,.three,.calendar,.shuttle]
        library.board=board
        try capture(OrbitHub(desk:library).environment(\.colorScheme,.dark),width:692,height:582,name:"Hub")
        try capture(OrbitMenuMarkScene(),width:300,height:74,name:"Menu")
        try capture(OrbitProfileScene(tiles:study,study:true),width:980,height:576,name:"Study")
        try capture(OrbitProfileScene(tiles:campus,study:false),width:842,height:462,name:"Campus")
        for (style,name) in [(Finish.clear,"Clear"),(.liquid,"Liquid"),(.dusk,"Dark")] {
            for tile in study+campus {tile.finish=style}
            try capture(OrbitProfileScene(tiles:study+[campus[0]],study:true),width:980,height:576,name:"New-"+name)
        }
        OrbitLanguage.english=true
        library.tab = .study
        try capture(Library(desk:library).environment(\.colorScheme,.light),width:560,height:520,name:"Small-EN")
        OrbitLanguage.english=false
        try capture(Library(desk:library).environment(\.colorScheme,.dark),width:560,height:520,name:"Small-TR")
        let pomodoro = TimeSettingsPanel { PhaseEditor(tile:Tile(Record(kind:.pomodoro),preview:true)) }
        try capture(pomodoro,width:384,height:ceil(NSHostingView(rootView:pomodoro).fittingSize.height / 2) * 2,name:"Pomodoro")
        let timerEditor = TimeSettingsPanel { TimerEditor(tile:Tile(PanelID.timer.record(),preview:true)) }
        try capture(timerEditor,width:384,height:ceil(NSHostingView(rootView:timerEditor).fittingSize.height / 2) * 2,name:"TimerEditor")
    }
    private static func capture<V:View>(_ view:V,width:CGFloat,height:CGFloat,name:String) throws {
        let frame = CGRect(x:0,y:0,width:width,height:height)
        let host = NSHostingView(rootView:view.frame(width:width,height:height).background(Color(nsColor:.windowBackgroundColor)))
        host.sizingOptions = []
        let win = NSWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
        win.hasShadow = false
        win.isReleasedWhenClosed = false
        win.contentView = host; win.center()
        win.backgroundColor = .windowBackgroundColor
        win.orderFrontRegardless()
        win.displayIfNeeded()
        RunLoop.main.run(until:.now+0.35)
        host.layoutSubtreeIfNeeded()
        guard let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(width),pixelsHigh:Int(height),
              bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in:frame,to:rep)
        guard let data = rep.representation(using:.png,properties:[:]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to:root.appendingPathComponent(name+".png"),options:.atomic)
        print("✓",name,rep.pixelsWide,rep.pixelsHigh)
        if ["FirstLogin","Limits","Login","Community","Company","Cities","Connections","Join","Launch","Timer-A","Timer-Pair","Gallery","Timer-90","TimerEditor","Pomodoro","Hub","Details","Welcome","Menu","Study","Campus"].contains(name) {
            ownWindow(win,"Window-"+name)
        }
        win.contentView = nil; win.close()
    }

    private static func composite() throws {
        let frames = try ["Clear","Liquid","Dark"].map { name -> NSBitmapImageRep in
            let data = try Data(contentsOf:root.appendingPathComponent("B-"+name+".png"))
            guard let b = NSBitmapImageRep(data:data),b.pixelsWide == 2048,b.pixelsHigh == 824,b.bitsPerPixel == 32 else { throw CocoaError(.fileReadCorruptFile) }
            return b
        }
        let out = frames[0]
        for row in 0..<824 {
            let shift = Int((0.243 * (Double(row)-77)).rounded())
            let l = 639 + shift, r = 1371 + shift
            let dest = out.bitmapData!.advanced(by:row*out.bytesPerRow)
            for (index,x,w) in [(1,l,r-l),(2,r,2048-r)] {
                let start = frames[index].bitmapData!.advanced(by:row*frames[index].bytesPerRow+4*x)
                dest.advanced(by:4*x).update(from:start,count:w*4)
            }
        }
        try out.representation(using:.png,properties:[:])!.write(to: root.appendingPathComponent("B-Mixed.png"),options:.atomic)
    }
}

import ScreenCaptureKit

extension VisualCheck {
    /// Only request a window we created in this process. Never request a display
    /// or any other application's windows, even when screen recording is available.
    static func ownWindow(_ window: NSWindow, _ name: String) {
        let id = CGWindowID(window.windowNumber)
        var finished = false
        let job = Task { @MainActor in
            defer { finished = true }
            do {
                let content = try await SCShareableContent.currentProcess
                guard let item = content.windows.first(where: { $0.windowID == id }),
                      window.isVisible, window.windowNumber == Int(id) else {
                    print("WindowServer: test penceresi listede yok", name)
                    return
                }
                let filter = SCContentFilter(desktopIndependentWindow:item)
                let config = SCStreamConfiguration()
                config.width = Int(window.frame.width.rounded())
                config.height = Int(window.frame.height.rounded())
                config.showsCursor = false
                config.includeChildWindows = name == "Desktop-Scene"
                config.ignoreShadowsSingleWindow = true
                let image = try await SCScreenshotManager.captureImage(contentFilter:filter, configuration:config)
                try Task.checkCancellation()
                let bytes = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])
                try bytes?.write(to: root.appendingPathComponent(name+".png"), options:.atomic)
                print("✓ WindowServer", name, image.width, image.height)
            } catch { print("WindowServer:",error.localizedDescription) }
        }
        let stop = Date.now.addingTimeInterval(4)
        while !finished && Date.now < stop { RunLoop.main.run(until:.now+0.03) }
        if !finished { job.cancel(); print("WindowServer: zaman aşımı",name) }
    }

    static func desktopWindow(_ desktop:Desktop) {
        guard let area = NSScreen.main?.visibleFrame else { return }
        var row = PanelID.timer.record(scale:1.175)
        let bounds = CGRect(x:area.midX.rounded()-262,y:area.midY.rounded()-211,width:524,height:422)
        row.origin = CGPoint(x:bounds.minX+114,y:bounds.maxY-141-139)
        let waves = NSWindow(contentRect:bounds,styleMask:.borderless,backing:.buffered,defer:false)
        waves.hasShadow = false
        waves.ignoresMouseEvents = true
        waves.isReleasedWhenClosed = false
        waves.level = DeskPanel.desktopLevel
        let backdrop = NSHostingView(rootView:TimerWaves().frame(width:524,height:422))
        backdrop.sizingOptions = []
        waves.contentView = backdrop
        waves.orderFrontRegardless()
        let panel = DeskPanel(Tile(row,preview:true),desk:desktop)
        defer { waves.removeChildWindow(panel); panel.dispose(); waves.close() }
        RunLoop.main.run(until:.now+0.3)
        print("DeskPanel",panel.frame,"level",panel.level.rawValue,"visible",panel.isVisible,
              "shadow",panel.childWindows?.first?.isVisible == true,"click-through",panel.childWindows?.first?.ignoresMouseEvents == true)
        ownWindow(panel,"Desktop-Timer")
        // ScreenCaptureKit includes only direct children in single-window mode.
        // Temporarily group both independent WindowServer layers over the test backdrop.
        let shade = panel.childWindows?.first
        if let shade {
            panel.removeChildWindow(shade)
            waves.addChildWindow(shade,ordered:.above)
        }
        defer {
            if let shade {
                waves.removeChildWindow(shade)
                panel.addChildWindow(shade,ordered:.below)
            }
        }
        waves.addChildWindow(panel,ordered:.above)
        RunLoop.main.run(until:.now+0.2)
        ownWindow(waves,"Desktop-Scene")
    }
}

private struct OrbitMenuMarkScene:View {
    var body:some View {
        HStack(spacing:18){
            Image(nsImage:OrbitMark.icon).resizable().frame(width:50,height:50)
            Text("Orbit").font(.system(size:21,weight:.bold,design:.rounded))
            Divider().frame(height:28)
            Image(nsImage:OrbitMark.template)
            Image(nsImage:OrbitMark.template).environment(\.colorScheme,.dark).padding(6).background(Color.black,in:RoundedRectangle(cornerRadius:7))
        }
    }
}

private struct OrbitProfileScene:View {
    let tiles:[Tile]
    let study:Bool
    var body:some View {
        ZStack{
            Tide(palette:study ? 0:1)
            if study {
                HStack(alignment:.top,spacing:16){
                    VStack(spacing:16){
                        Card(tile:tiles[0])
                        Card(tile:tiles[1])
                        if tiles.count>5 {Card(tile:tiles[5])}
                    }
                    VStack(spacing:16){
                        Card(tile:tiles[2])
                        Card(tile:tiles[3])
                    }
                    Card(tile:tiles[4])
                }
            } else {
                HStack(spacing:16){
                    VStack(spacing:16){Card(tile:tiles[0]);Card(tile:tiles[1])}
                    Card(tile:tiles[2])
                }
            }
        }.allowsHitTesting(false)
    }
}
