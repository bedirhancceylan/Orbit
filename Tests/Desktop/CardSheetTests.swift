import XCTest
import SwiftUI
import AppKit
import SceneKit
@testable import Desk

/// Every catalogue illustration next to the card that lands on the desktop.
/// Set ORBIT_CARD_SHEETS to a folder to export them. Uses isolated previews,
/// never a placed card, a live session, a permission or a user profile. Only
/// the fields are also read from two tools that need neither data nor access.
final class CardSheetTests:XCTestCase {
    /// Icon requests that a picture has already waited for in vain.
    @MainActor private static var deadIcons=Set<Int>()
    @MainActor static func image<V:View>(_ view:V,_ size:CGSize,scale:CGFloat=1,settle:TimeInterval=0.05) throws->NSBitmapImageRep {
        _=NSApplication.shared
        let host=NSHostingView(rootView:view.frame(width:size.width,height:size.height)
            .environment(\.displayScale,scale).environment(\.colorScheme,.dark)
            // The window stays off screen, where an entrance fade can stop halfway.
            .transaction {$0.disablesAnimations=true})
        host.sizingOptions=[]
        host.frame=CGRect(origin:.zero,size:size)
        let window=NSWindow(contentRect:host.frame,styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.appearance=NSAppearance(named:.darkAqua)
        window.backgroundColor = .clear
        window.isOpaque=false
        window.contentView=host
        defer {window.contentView=nil;window.close()}
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until:.now+settle)
        // Icons come from a service of the Mac. A slow one gets time, a dead one five seconds.
        // It gets them once. Otherwise one dead request would hold up every later picture.
        let icons=FileIcons.line
        func due()->Bool {icons.moving || !icons.overdue.isSubset(of:deadIcons)}
        if due() {
            let limit=Date.now+5
            while due(),Date.now<limit {RunLoop.main.run(until:.now+0.02)}
            deadIcons.formUnion(icons.overdue)
            // The last one still fades in.
            RunLoop.main.run(until:.now+0.3)
        }
        host.layoutSubtreeIfNeeded()
        let bitmap=try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*scale),pixelsHigh:Int(size.height*scale),
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0))
        bitmap.size=size
        host.cacheDisplay(in:host.bounds,to:bitmap)
        // Metal content is not part of a cached display. Add each 3D scene.
        for scene in scenes(host) {
            let rect=scene.convert(scene.bounds,to:host)
            guard rect.width>1,rect.height>1,let context=NSGraphicsContext(bitmapImageRep:bitmap) else{continue}
            let picture=scene.snapshot()
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current=context
            let y=host.isFlipped ? size.height-rect.maxY:rect.minY
            picture.draw(in:CGRect(x:rect.minX,y:y,width:rect.width,height:rect.height))
            NSGraphicsContext.restoreGraphicsState()
        }
        return bitmap
    }

    @MainActor private static func scenes(_ view:NSView)->[SCNView] {
        (view as? SCNView).map{[$0]} ?? view.subviews.flatMap(scenes)
    }

    private static func compare(_ a:NSBitmapImageRep,_ b:NSBitmapImageRep) throws->PictureDifference {
        XCTAssertEqual(a.pixelsWide,b.pixelsWide)
        XCTAssertEqual(a.pixelsHigh,b.pixelsHigh)
        return PictureDifference(try XCTUnwrap(a.bitmapData),try XCTUnwrap(b.bitmapData),wide:min(a.pixelsWide,b.pixelsWide),
                                 high:min(a.pixelsHigh,b.pixelsHigh),firstRow:a.bytesPerRow,secondRow:b.bytesPerRow)
    }

    /// The bytes that are seen. What fills up a row in memory means nothing.
    private static func pixels(_ picture:NSBitmapImageRep) throws->Data {
        let data=try XCTUnwrap(picture.bitmapData),row=picture.pixelsWide*4
        var result=Data(capacity:row*picture.pixelsHigh)
        for y in 0..<picture.pixelsHigh {result.append(data+y*picture.bytesPerRow,count:row)}
        return result
    }

    /// One instant on every clock a card takes. Both pictures of a pair hold it, so a slow Mac draws the same twice.
    private struct Instant {
        var name="",sample=Date(timeIntervalSince1970:1_798_609_140)
        var pulse:CGFloat=0,turn=0.0,round=EndlessMotion.Moment(media:1_000,date:0)
    }
    /// The start, the middle and the rest after the end of a tour, the way the catalog plays it. Meanwhile
    /// the clock of the examples passes half a minute and then a whole one, and endless motion one round.
    private static var instants:[Instant] {
        var tour=CatalogTour(),list=[Instant]()
        let light=CatalogLight(),start=Instant()
        tour.show("card",true)
        tour.allow(true,at:0)
        _=tour.advance(at:0)
        for step in 0...60 {
            let share=Double(step)/60
            light.advance(to:tour.pulse("card",at:share*CatalogTour.duration))
            guard step%30==0 else{continue}
            list.append(.init(name:["start","middle","rest"][step/30],sample:start.sample+share*61,pulse:light.pulse,turn:light.turn,
                              round:.init(media:1_000+share*QuotaWave.loop,date:share*QuotaWave.loop)))
        }
        return list
    }

    // Written at once. A pipe loses its last lines when a card stalls.
    private static func note(_ line:String) {
        guard let folder=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else{return}
        let url=URL(fileURLWithPath:folder).appendingPathComponent("cards.log")
        let data=Data((line+"\n").utf8)
        if let file=try? FileHandle(forWritingTo:url) {
            defer {try? file.close()}
            _=try? file.seekToEnd()
            try? file.write(contentsOf:data)
        } else {try? data.write(to:url)}
    }

    /// The largest differences so far. Every run prints them, also one that keeps no pictures.
    @MainActor private static var kept=(pairs:0,region:0,changed:0.0,mean:0.0,faint:0.0)
    @MainActor private static func report() {
        print(String(format:"CARDS %d pairs, at most region %d changed %.5f mean %.5f faint %.2f",kept.pairs,kept.region,kept.changed,kept.mean,kept.faint))
    }

    /// The image of the catalog and the view that the window on the desktop hosts, from two separate
    /// tiles at the same size. Nothing is added to the card, or the comparison would hide what it lacks.
    @MainActor private static func match(_ entry:CatalogEntry,in desk:Desktop,_ name:String,at instant:Instant=Instant()) throws->NSBitmapImageRep {
        let start=Date.now
        // The last name in the log identifies a card that never returns.
        note("CARD \(name)")
        defer {
            let spent=Date.now.timeIntervalSince(start)
            if spent>3 {note(String(format:"SLOW %@ %.1f s",name,spent))}
        }
        EndlessMotion.held=instant.round
        defer {EndlessMotion.held=nil}
        let draft=entry.draft(in:desk)
        let size=CatalogArtwork.footprint(draft.size)
        draft.scale=Double(CatalogArtwork.scale(draft.size))
        @MainActor func picture<V:View>(_ view:V,_ settle:TimeInterval) throws->NSBitmapImageRep {
            try image(view.environment(\.catalogSampleTime,instant.sample).environment(\.catalogPulse,instant.pulse)
                .environment(\.catalogTurn,instant.turn),size,settle:settle)
        }
        @MainActor func pair(_ settle:TimeInterval) throws->(NSBitmapImageRep,NSBitmapImageRep,PictureDifference) {
            let art=try picture(CatalogArtwork(tile:entry.draft(in:desk)),settle)
            let card=try picture(DesktopFace(tile:draft,desk:desk,chrome:PanelChrome()),settle)
            return (art,card,try compare(art,card))
        }
        var (art,card,difference)=try pair(0.05)
        // An entrance fade can still be running. Compare the
        // resting card before calling it a different design.
        if !difference.same {(art,card,difference)=try pair(0.8)}
        if !difference.same,let path=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] {
            // Leave both images behind for review.
            for (kind,bitmap) in [("catalog",art),("desktop",card)] {
                try bitmap.representation(using:.png,properties:[:])?.write(
                    to:URL(fileURLWithPath:path).appendingPathComponent("differs-\(name)-\(kind).png"))
            }
        }
        // The log shows how far below the limits each card stays and that a scene has colour.
        note("DRAWN \(name) \(difference.words)")
        kept.pairs+=1
        kept.region=max(kept.region,difference.region)
        kept.changed=max(kept.changed,difference.changed)
        kept.mean=max(kept.mean,difference.mean)
        kept.faint=max(kept.faint,difference.faint)
        XCTAssertTrue(difference.same,"\(name) \(difference.words)")
        XCTAssertGreaterThan(difference.painted,0.004,name+" is blank")
        return art
    }

    /// A second drawing in the catalog fails here.
    /// The card workflow compares every card in both languages. The release
    /// runs on a slower Mac without a GPU and takes one card of each renderer.
    @MainActor func testCatalogMatchesTheDesktopCardInBothLanguages() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let complete=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] != nil
        let brief:Set<CatalogEntry>=[.ink(.tasks),.panel(.stock),.panel(.weather),.tool(.photos),.tool(.note),.tool(.password),
                                     .tool(.trash),.tool(.water),.tool(.servers),.tool(.pulls),.tool(.revenue)]
        // Lets a workflow draw the 3D cards apart from the rest.
        let part=ProcessInfo.processInfo.environment["ORBIT_CARD_PART"]
        let scenes:Set<CatalogEntry>=[.tool(.hourglass),.tool(.landscape),.tool(.mac),.tool(.concert)]
        if let part {
            let device=MTLCreateSystemDefaultDevice().map{"\($0.name), low power \($0.isLowPower)"} ?? "none"
            Self.note("PART \(part), Metal \(device)")
        }
        for english in complete ? [false,true]:[false] {
            OrbitLanguage.english=english
            var seen=[Data:String]()
            for entry in desk.catalog("",group:.all) where part.map{scenes.contains(entry)==($0=="scenes")} ?? (complete || brief.contains(entry)) {
                try autoreleasepool {
                    let name=(english ? "en ":"tr ")+entry.dragKey
                    let art=try Self.match(entry,in:desk,name)
                    if let other=seen.updateValue(entry.dragKey,forKey:try Self.pixels(art)) {XCTFail(name+" shows the design of "+other)}
                }
            }
        }
        Self.report()
        XCTAssertTrue(desk.items.isEmpty)
    }

    /// Every card whose example moves, with the tour of the catalog or with its clock, at the start, in
    /// the middle and at rest. Language and motion do not touch each other, so one language is enough.
    @MainActor func testMovingCardsMatchAtTheStartInTheMiddleAndAtRest() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        OrbitLanguage.english=false
        let complete=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] != nil
        var cards:[CatalogEntry]=[.ink(.gap),.tool(.clock)]
        if complete {cards += [.tool(.music),.ink(.overlap),.tool(.flip),.tool(.countdown),.tool(.simpleClock),.tool(.word),.tool(.world),.tool(.day),.tool(.map)]}
        let instants=Self.instants
        XCTAssertEqual(instants.map {$0.pulse},[0,1,0])
        for entry in cards {
            try autoreleasepool {
                // The complete run has drawn the start of every card already.
                let pictures=try instants.dropFirst(complete ? 1:0).map {try Self.match(entry,in:desk,"\(entry.dragKey) \($0.name)",at:$0)}
                // The reels of the example stand still with Reduce Motion, which the hosted Macs have on.
                if entry == .tool(.music),NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {return}
                let moved=try pictures.dropFirst().map {try Self.compare(pictures[0],$0).changed}
                XCTAssertGreaterThan(moved.max() ?? 0,0,"\(entry.dragKey) never moved, so the instants did not reach it")
            }
        }
        Self.report()
        XCTAssertTrue(desk.items.isEmpty)
    }

    /// The words in a field of an example against the field of the card for the desktop. A prompt of the system
    /// is brighter in a picture drawn beside the screen than in a window, so CardRulerTests compares
    /// that one in real windows and this test holds the example to the brightness found there.
    @MainActor func testFieldsOfAnExampleAreAsBrightAsOnTheDesktop() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        @MainActor func brightest<V:View>(_ view:V,_ area:CGRect) throws->Int {
            let picture=try Self.image(view,WidgetSize.square.size),data=try XCTUnwrap(picture.bitmapData)
            var top=0
            for y in Int(area.minY)..<Int(area.maxY) {
                for x in Int(area.minX)..<Int(area.maxX) {
                    for k in 0..<3 {top=max(top,Int(data[y*picture.bytesPerRow+x*4+k]))}
                }
            }
            return top
        }
        let number=CGRect(x:28,y:88,width:18,height:30)
        let example=try brightest(CatalogArtwork(tile:CatalogEntry.tool(.convert).draft(in:desk)),number)
        let real=try brightest(DesktopFace(tile:Tile(Record(kind:.convert)),desk:desk,chrome:PanelChrome()),number)
        XCTAssertEqual(Double(example),Double(real),accuracy:12,"convert")
        let prompt=try brightest(CatalogArtwork(tile:CatalogEntry.tool(.calendar).draft(in:desk)),CGRect(x:70,y:270,width:60,height:24))
        XCTAssertEqual(Double(prompt),159,accuracy:12,"calendar")
        let typed=try brightest(CatalogArtwork(tile:CatalogEntry.tool(.calculator).draft(in:desk)),CGRect(x:185,y:56,width:83,height:20))
        // The colour of the dark card. This process itself follows the appearance of the Mac.
        var gray:NSColor?
        NSAppearance(named:.darkAqua)?.performAsCurrentDrawingAppearance {gray=NSColor(WorkInk.gray).usingColorSpace(.deviceRGB)}
        let ink=try XCTUnwrap(gray)
        XCTAssertEqual(Double(typed),Double(max(ink.redComponent,ink.greenComponent,ink.blueComponent))*255,accuracy:16,"calculator")
    }

    /// These examples name a day or a time. Drawn for another month they must
    /// name another one, whatever the clock of this Mac says.
    @MainActor func testDatedExamplesFollowTheMomentOfTheCatalog() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let moment=Date(timeIntervalSince1970:1_798_542_320)
        for kind in [Kind.speedTest,.timeMachine,.news,.reminders] {
            let entry=CatalogEntry.tool(kind)
            @MainActor func picture(_ date:Date,_ settle:TimeInterval) throws->NSBitmapImageRep {
                try Self.image(CatalogArtwork(tile:entry.draft(in:desk)).environment(\.catalogSampleTime,date),CatalogArtwork.footprint(entry.size),settle:settle)
            }
            // Only a card that is still fading in needs the longer time.
            var settle=0.05,first=try picture(moment,settle)
            let twice=try Self.compare(first,picture(moment,settle))
            if !twice.same {
                settle=0.3
                first=try picture(moment,settle)
                let again=try Self.compare(first,picture(moment,settle))
                XCTAssertTrue(again.same,"\(entry.dragKey) \(again.words)")
            }
            let later=try Self.compare(first,picture(moment+40*86_400,settle))
            XCTAssertGreaterThan(later.changed,0.0005,entry.dragKey)
        }
    }

    @MainActor func testExportCatalogueAndDesktopPairs() throws {
        guard let path=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else {
            throw XCTSkip("Set ORBIT_CARD_SHEETS to export every catalogue and desktop pair.")
        }
        let folder=URL(fileURLWithPath:path,isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        // One moment for both pictures, or a second would pass between them.
        let edge:CGFloat=352,row:CGFloat=388,perPage=8,moment=Date.now
        var index=["page\tslot\tkey\tname\twidth\theight"]
        for english in [false,true] {
            OrbitLanguage.english=english
            let entries=desk.catalog("",group:.all).sorted{$0.dragKey<$1.dragKey}
            for start in stride(from:0,to:entries.count,by:perPage) {
                let page=Array(entries[start..<min(start+perPage,entries.count)])
                let name=String(format:"%@-%02d",english ? "en":"tr",start/perPage+1)
                let size=CGSize(width:edge*4+60,height:row*CGFloat((page.count+1)/2))
                let sheet=NSImage(size:size)
                sheet.lockFocus()
                NSColor(white:0.32,alpha:1).setFill()
                CGRect(origin:.zero,size:size).fill()
                for (slot,entry) in page.enumerated() {
                    try autoreleasepool {
                        let tile=entry.draft(in:desk)
                        XCTAssertTrue(tile.isPreview)
                        XCTAssertNil(tile.desktop)
                        let footprint=CatalogArtwork.footprint(tile.size)
                        let art=try Self.image(CatalogArtwork(tile:entry.draft(in:desk)).environment(\.catalogSampleTime,moment),footprint)
                        let card=try Self.image(Card(tile:tile,shadow:false).environment(\.catalogSampleTime,moment),tile.size)
                        let x=12+CGFloat(slot%2)*(edge*2+24),y=size.height-row*CGFloat(slot/2+1)
                        let fit=min(1,edge/tile.size.width,edge/tile.size.height)
                        art.draw(in:CGRect(x:x+16,y:y+row-28-footprint.height,width:footprint.width,height:footprint.height))
                        card.draw(in:CGRect(x:x+edge+8,y:y+row-28-tile.size.height*fit,width:tile.size.width*fit,height:tile.size.height*fit))
                        ("\(entry.dragKey) · \(entry.name) · \(Int(tile.size.width))×\(Int(tile.size.height))" as NSString)
                            .draw(at:CGPoint(x:x+16,y:y+row-22),withAttributes:[.font:NSFont.systemFont(ofSize:13,weight:.semibold),.foregroundColor:NSColor.white])
                        index.append([name,String(slot+1),entry.dragKey,entry.name,String(Int(tile.size.width)),String(Int(tile.size.height))].joined(separator:"\t"))
                    }
                }
                sheet.unlockFocus()
                let data=try XCTUnwrap(sheet.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
                try XCTUnwrap(data.representation(using:.jpeg,properties:[.compressionFactor:0.86]))
                    .write(to:folder.appendingPathComponent(name+".jpg"))
            }
        }
        try index.joined(separator:"\n").write(to:folder.appendingPathComponent("index.tsv"),atomically:true,encoding:.utf8)
        XCTAssertTrue(desk.items.isEmpty)
    }
}
