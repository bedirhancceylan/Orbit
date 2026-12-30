import AppKit
import ServiceManagement
import SwiftUI
@testable import Desk

/// All fixtures are made from new records in a fresh profile. Never sample
/// the desktop, saved widgets, Finder, the pasteboard, or a logged-in account.
@main @MainActor enum ShellReview {
    static let args = Array(CommandLine.arguments.dropFirst())
    static let output = URL(fileURLWithPath:args.first ?? ".build/Review/Shell", isDirectory:true)
    static let density = args.contains("--retina") ? 2 : 1
    static var scheme:ColorScheme {args.contains("--light") ? .light:.dark}
    static var log = ["key\tname\twidth\theight\tscale\tpage\tposition"]

    static func render<V:View>(_ view:V, size:CGSize, delay:TimeInterval = 0.12) -> NSBitmapImageRep {
        let host = NSHostingView(rootView:view.environment(\.displayScale,CGFloat(density)).environment(\.colorScheme,scheme))
        host.sizingOptions=[]
        let rect = CGRect(origin:.zero,size:size)
        let window=NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.appearance=NSAppearance(named:scheme == .dark ? .darkAqua:.aqua)
        window.isOpaque=false
        window.backgroundColor = .clear
        host.frame=rect
        window.contentView=host
        defer {window.contentView=nil; window.close()}
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until:.now+delay)
        host.layoutSubtreeIfNeeded()
        precondition(abs(host.frame.width-size.width)<1 && abs(host.frame.height-size.height)<1)
        let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width)*density,pixelsHigh:Int(size.height)*density,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        image.size=size
        host.cacheDisplay(in:rect,to:image)
        return image
    }

    static func save<V:View>(_ view:V, _ name:String, _ width:CGFloat, _ height:CGFloat, delay:TimeInterval=0.14) throws {
        try autoreleasepool {
            let data=render(view,size:CGSize(width:width,height:height),delay:delay)
            let png=try encodePNG(data)
            try png.write(to:output.appendingPathComponent(name+".png"),options:.atomic)
            print("✓",name,width,height)
        }
    }
    static func encodePNG(_ bitmap:NSBitmapImageRep) throws -> Data {
        guard let png=bitmap.representation(using:.png,properties:[:]) else {throw CocoaError(.fileWriteUnknown)}
        return png
    }

    static func main() throws {
        setbuf(stdout,nil)
        let env=ProcessInfo.processInfo.environment
        guard let temp=env["ORBIT_TEST_ROOT"],temp==env["TMPDIR"],env["HOME"]==env["CFFIXED_USER_HOME"],
              temp.contains("/.build/ShellReview/Session.") else {throw CocoaError(.fileReadNoPermission)}
        _=NSApplication.shared
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:temp).appendingPathComponent("catalog.json")))
        desk.restore()
        OrbitLanguage.reviewingShell=true
        OrbitLanguage.english=args.contains("--english")
        desk.board.languageChoice=OrbitLanguage.english ? .english:.turkish
        if args.contains("--opaque") {desk.preferences.style = .dusk}
        if args.contains("--clear") {desk.preferences.style = .clear}
        if args.contains("--long") {
            // Stretch strings at the translation boundary, leaving dates,
            // numeric inputs, stable keys and backing records untouched.
            OrbitLanguage.reviewText={ text in
                guard text.count>1,text.contains(where:{$0.isLetter}) else{return text}
                let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:13)]
                let width=(text as NSString).size(withAttributes:attrs).width
                let unit=("n" as NSString).size(withAttributes:attrs).width
                return text+String(repeating:"n",count:Int((width/3/unit).rounded(.up)))
            }
        }
        let entries=desk.catalog("",group:.all)
        precondition(entries.count==116 && Set(entries).count==entries.count)
        if args.contains("--r17") {try examples(desk)}
        if args.contains("--art") {try art(desk,entries:entries)}
        if args.contains("--categories") {try categories(desk)}
        if args.contains("--local") {try inspectors(desk)}
        if !args.contains("--r17") && !args.contains("--shell") && !args.contains("--art") && !args.contains("--categories") && !args.contains("--local") {
            let byKind=entries.sorted { a,b in
                if a.size.height != b.size.height {return a.size.height<b.size.height}
                if a.size.width != b.size.width {return a.size.width<b.size.width}
                return a.dragKey<b.dragKey
            }
            for start in stride(from:0,to:byKind.count,by:12) {
                let number=start/12+1
                let page=Array(byKind[start..<min(start+12,byKind.count)])
                let name=String(format:"Catalog-%02d",number)
                let rowHeight=page.map { min($0.size.height,$0.size.height*352/$0.size.width) }.max()!.rounded(.up)+48
                let height=ceil(CGFloat((page.count+3)/4)*rowHeight+36)
                let samples=page.map{$0.draft(in:desk)}
                for (i,item) in page.enumerated() {
                    let tile=samples[i]
                    precondition(tile.isPreview && tile.desktop==nil && item.matches(tile) && tile.size==item.size)
                    log.append([item.dragKey,item.name,String(Int(tile.size.width)),String(Int(tile.size.height)),
                                String(density),name,String(i+1)].joined(separator:"\t"))
                }
                let view=LazyVGrid(columns:Array(repeating:GridItem(.fixed(352),spacing:16),count:4),spacing:0) {
                    ForEach(page.indices,id:\.self){i in
                        let tile=samples[i], factor=min(1,352/tile.size.width)
                        VStack(spacing:8){
                            Card(tile:tile,shadow:false)
                                .frame(width:tile.size.width,height:tile.size.height)
                                .scaleEffect(factor)
                                .frame(width:tile.size.width*factor,height:tile.size.height*factor)
                                .allowsHitTesting(false)
                            HStack {
                                Text(tile.modeTitle).font(.system(size:14,weight:.semibold))
                                Spacer()
                                Text(page[i].dragKey).font(.system(size:11,design:.monospaced)).foregroundStyle(.secondary)
                            }.padding(.horizontal,6)
                        }.frame(width:352,height:rowHeight)
                    }
                }.frame(width:1492,height:height).background(ShellStyle(scheme).sidebar)
                try save(view,name,1492,height,delay:0.24)
            }
            try (log.joined(separator:"\n")+"\n").write(to:output.appendingPathComponent("Catalog.tsv"),atomically:true,encoding:.utf8)
        }
        if args.contains("--shell") || !args.contains(where:{["--cards","--art","--categories","--local","--r17"].contains($0)}) {try shell(desk)}
        precondition(desk.items.isEmpty && desk.current.placements.isEmpty && desk.activeTimers.isEmpty && desk.panels.isEmpty)
        print("PASS",entries.count,"entries ·",density,"× ·",OrbitLanguage.english ? "EN":"TR")
    }

    static func examples(_ desk:Desktop) throws {
        let entries:[CatalogEntry]=[.ink(.tasks),.ink(.study),.ink(.upcoming),.ink(.today),
            .ink(.timer),.ink(.rain),.ink(.music),.ink(.cpu),.ink(.shuttle),.ink(.limits),
            .ink(.overlap),.ink(.gap),.panel(.air),.panel(.weather),.panel(.radar),
            .tool(.air),.tool(.weather),.tool(.radar),.tool(.pollen)]
        let previous=desk.board
        defer {desk.editing=nil;desk.query="";desk.board=previous}
        for entry in entries {
            try autoreleasepool {
                desk.tab = .all
                desk.query=entry.name
                let matches=desk.catalog(entry.name,group:.all)
                guard matches.contains(entry) else {
                    print("Missing in search",entry.dragKey)
                    throw CocoaError(.fileReadCorruptFile)
                }
                try save(Library(desk:desk),"Find-"+entry.dragKey,888,628,delay:0.07)
                desk.query=""
                if !entry.isFavorite(desk.board) {entry.toggleFavorite(in:desk)}
                guard entry.isFavorite(desk.board) else {throw CocoaError(.fileReadCorruptFile)}
                desk.tab = .favorites
                try save(Library(desk:desk),"Star-"+entry.dragKey,888,628,delay:0.07)
                desk.editing=entry.draft(in:desk)
                try save(Library(desk:desk),"Preview-"+entry.dragKey,888,628,delay:0.09)
                desk.editing=nil
                desk.board=previous
            }
        }
        print("Inert examples",entries.count,"× search, favorite, detail")
    }
    static func art(_ desk:Desktop,entries:[CatalogEntry]) throws {
        let directory=output.appendingPathComponent("Art",isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let peak=args.contains("--peak")
        let step=peak ? CGFloat(1):0
        for entry in entries {
            try autoreleasepool {
                let image=ImageRenderer(content:CatalogArtwork(tile:entry.draft(in:desk)).environment(\.catalogPulse,step)
                    .environment(\.displayScale,CGFloat(density)))
                image.scale=CGFloat(density)
                guard let cg=image.cgImage,cg.width==Int(CatalogArtwork.footprint(entry.size).width)*density,
                      cg.height==Int(CatalogArtwork.footprint(entry.size).height)*density else {throw CocoaError(.fileWriteUnknown)}
                let png=try encodePNG(NSBitmapImageRep(cgImage:cg))
                try png.write(to:directory.appendingPathComponent(entry.dragKey+".png"))
                log.append([entry.dragKey,entry.name,String(Int(CatalogArtwork.footprint(entry.size).width)),String(Int(CatalogArtwork.footprint(entry.size).height)),String(density),peak ? "1":"0"].joined(separator:"\t"))
            }
        }
        try log.joined(separator:"\n").write(to:output.appendingPathComponent("Art.tsv"),atomically:true,encoding:.utf8)
    }

    static func children(_ view:NSView)->[NSView] {[view]+view.subviews.flatMap(children)}
    static func categories(_ desk:Desktop) throws {
        desk.inkCollection=false
        var inventory=["category\tkey\tname\twidth\theight\toffset"],keys=Set<String>()
        let narrow=args.contains("--narrow")
        let size=CGSize(width:narrow ? 540:1060,height:narrow ? 480:752)
        let bounds=CGRect(origin:.zero,size:size)
        let tabs=OrbitTab.allCases.filter{![.all,.desktop,.favorites].contains($0)}
        for tab in tabs {
            try autoreleasepool {
                desk.tab=tab
                let expected=desk.displayedCatalog("",group:tab)
                let host=NSHostingView(rootView:Library(desk:desk).environment(\.displayScale,CGFloat(density))
                    .environment(\.colorScheme,scheme))
                host.sizingOptions=[]
                host.frame=bounds
                let window=NSWindow(contentRect:bounds,styleMask:.borderless,backing:.buffered,defer:false)
                window.isReleasedWhenClosed=false
                window.appearance=NSAppearance(named:scheme == .dark ? .darkAqua:.aqua)
                window.contentView=host
                defer {window.contentView=nil;window.close()}
                @MainActor func settle(_ interval:Double) {
                    host.layoutSubtreeIfNeeded()
                    RunLoop.main.run(until:.now+interval)
                    host.layoutSubtreeIfNeeded()
                }
                settle(0.24)
                let all=children(host).compactMap{$0 as? NSScrollView}
                guard let scroll=all.max(by:{$0.frame.width<$1.frame.width}),let document=scroll.documentView else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let clip=scroll.contentView
                let maximum=max(0,document.bounds.height-clip.bounds.height)
                let pages=max(2,Int(ceil(maximum/max(1,clip.bounds.height-230))))
                var found=Set<String>()
                for index in 0...pages {
                    let fraction=CGFloat(index)/CGFloat(pages)
                    clip.scroll(to:.init(x:0,y:maximum*fraction));scroll.reflectScrolledClipView(clip)
                    settle(0.15)
                    for handle in children(host) {
                        guard let name=handle.identifier?.rawValue,name.hasPrefix("orbit.thumbnail.") else{continue}
                        let key=String(name.dropFirst("orbit.thumbnail.".count))
                        guard let entry=expected.first(where:{$0.dragKey==key}) else{preconditionFailure(name)}
                        let rect=handle.convert(handle.bounds,to:clip)
                        guard rect.intersection(clip.bounds).height>=rect.height-1,rect.width>=250,
                              abs(rect.height-rect.width*CatalogArtwork.footprint(entry.size).height/CatalogArtwork.width)<2,found.insert(key).inserted else{continue}
                        keys.insert(key)
                        inventory.append([tab.rawValue,key,entry.name,String(Int(rect.width)),String(Int(rect.height)),String(Int(clip.bounds.minY))].joined(separator:"\t"))
                    }
                    if index==0 || index==pages/2 || index==pages {
                        let position=index==0 ? "first":index==pages ? "last":"mid"
                        guard let bitmap=host.bitmapImageRepForCachingDisplay(in:bounds) else{throw CocoaError(.fileWriteUnknown)}
                        host.cacheDisplay(in:bounds,to:bitmap)
                        try encodePNG(bitmap).write(to:output.appendingPathComponent(tab.rawValue+"-"+position+".png"))
                    }
                }
                let missing=Set(expected.map(\.dragKey)).subtracting(found)
                print(tab.rawValue,found.count,expected.count,"missing",missing.sorted())
            }
        }
        try inventory.joined(separator:"\n").write(to:output.appendingPathComponent("Occurrences.tsv"),atomically:true,encoding:.utf8)
        print("Visible",keys.count,inventory.count-1)
        guard keys.count==116,inventory.count==172 else{throw CocoaError(.fileReadCorruptFile)}
    }

    static func inspectors(_ desk:Desktop) throws {
        for entry in [CatalogEntry.panel(.caffeine),.panel(.timer),.ink(.study),.ink(.gap),.ink(.overlap),
                      .ink(.lens),.panel(.limits),.panel(.day),.panel(.shuttle),.panel(.weather),.tool(.calculator)] {
            let tile=Tile(entry.draft(in:desk).record)
            let body=Inspector(desk:desk,tile:tile,local:true)
            try save(body,"Local-"+entry.dragKey,396,550)
        }
    }

    static func shell(_ desk:Desktop) throws {
        try save(Library(desk:desk),"Collection",1060,752)
        try save(Library(desk:desk,section:.discover),"New",952,696)
        try save(Library(desk:desk,section:.work),"BelowBreakpoint",805,690)
        try save(Library(desk:desk,section:.work),"AtBreakpoint",806,690)
        try save(Library(desk:desk,section:.daily),"Compact",540,480)
        try save(Library(desk:desk,section:.system),"System",1190,790)
        desk.inkCollection=false
        try save(Library(desk:desk),"Categories",1060,752)
        desk.tab = .campus
        try save(Library(desk:desk),"Campus",1060,752)
        desk.tab = .leisure
        try save(Library(desk:desk),"Leisure",1180,808)
        desk.tab = .time
        try save(Library(desk:desk),"Time",982,730)
        desk.tab = .workspace
        try save(Library(desk:desk),"Workspace",1430,940)
        desk.query="CPU"
        try save(Library(desk:desk),"Search",926,680)
        desk.query=""
        for entry in [CatalogEntry.panel(.caffeine),.panel(.day),.tool(.concert),.tool(.music),.panel(.weather),.ink(.study)] {
            desk.editing=entry.draft(in:desk)
            try save(Library(desk:desk),"Details-"+entry.dragKey,1024,718)
        }
        desk.editing=desk.draft(.weather)
        try save(Library(desk:desk),"SmallDetails",540,400)
        desk.editing=nil
        try save(OrbitHub(desk:desk),"QuickAccess",692,582)
        try save(OrbitSettings(desk:desk,login:.notRegistered),"Settings",512,622)
        try save(OrbitSettings(desk:desk,login:.requiresApproval),"SettingsPending",512,622)
        try save(ConnectionCenter(desk:desk),"Connections",512,466)
        try save(FirstLogin(desk:desk,social:desk.social,stored:nil,welcome:true),"Welcome",908,616)
    }
}
