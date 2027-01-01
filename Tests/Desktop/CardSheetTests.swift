import XCTest
import SwiftUI
import AppKit
import SceneKit
@testable import Desk

/// Every catalogue illustration next to the card that lands on the desktop.
/// Set ORBIT_CARD_SHEETS to a folder to export them. Uses isolated previews,
/// never a placed card, a live session, a permission or a user profile.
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

    private struct Difference {
        var mean=0.0,changed=0.0,painted=0.0
        init(_ a:NSBitmapImageRep,_ b:NSBitmapImageRep) throws {
            XCTAssertEqual(a.pixelsWide,b.pixelsWide)
            XCTAssertEqual(a.pixelsHigh,b.pixelsHigh)
            let first=try XCTUnwrap(a.bitmapData),second=try XCTUnwrap(b.bitmapData)
            let wide=a.pixelsWide,high=a.pixelsHigh
            var sum=0,moved=0,ink=0
            for y in 0..<high {
                for x in 0..<wide {
                    let i=y*a.bytesPerRow+x*4,j=y*b.bytesPerRow+x*4
                    var top=0
                    for k in 0..<4 {top=max(top,abs(Int(first[i+k])-Int(second[j+k])))}
                    sum+=top
                    if top>24 {moved+=1}
                    if max(first[i],first[i+1],first[i+2])>48 {ink+=1}
                }
            }
            let count=Double(max(1,wide*high))
            mean=Double(sum)/count/255
            changed=Double(moved)/count
            painted=Double(ink)/count
        }
    }

    /// The catalog image and the card for the desktop come from two separate
    /// tiles at the same size. A second drawing in the catalog fails here.
    /// The card workflow compares every card in both languages. The release
    /// runs on a slower Mac without a GPU and takes one card of each renderer.
    @MainActor func testCatalogMatchesTheDesktopCardInBothLanguages() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let moment=Date(timeIntervalSince1970:1_798_609_140)
        let complete=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] != nil
        let brief:Set<CatalogEntry>=[.ink(.tasks),.panel(.stock),.panel(.weather),.tool(.photos),.tool(.note),
                                     .tool(.trash),.tool(.water),.tool(.servers),.tool(.pulls),.tool(.revenue)]
        // Written at once. A pipe loses its last lines when a card stalls.
        func note(_ line:String) {
            guard let folder=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else{return}
            let url=URL(fileURLWithPath:folder).appendingPathComponent("cards.log")
            let data=Data((line+"\n").utf8)
            if let file=try? FileHandle(forWritingTo:url) {
                defer {try? file.close()}
                _=try? file.seekToEnd()
                try? file.write(contentsOf:data)
            } else {try? data.write(to:url)}
        }
        // Lets a workflow draw the 3D cards apart from the rest.
        let part=ProcessInfo.processInfo.environment["ORBIT_CARD_PART"]
        let scenes:Set<CatalogEntry>=[.tool(.hourglass),.tool(.landscape),.tool(.mac),.tool(.concert)]
        if let part {
            let device=MTLCreateSystemDefaultDevice().map{"\($0.name), low power \($0.isLowPower)"} ?? "none"
            note("PART \(part), Metal \(device)")
        }
        for english in complete ? [false,true]:[false] {
            OrbitLanguage.english=english
            var seen=[Data:String]()
            for entry in desk.catalog("",group:.all) where part.map{scenes.contains(entry)==($0=="scenes")} ?? (complete || brief.contains(entry)) {
                try autoreleasepool {
                    // The last name in the log identifies a card that never returns.
                    let name=(english ? "en ":"tr ")+entry.dragKey,start=Date.now
                    note("CARD \(name)")
                    defer {
                        let spent=Date.now.timeIntervalSince(start)
                        if spent>3 {note(String(format:"SLOW %@ %.1f s",name,spent))}
                    }
                    let draft=entry.draft(in:desk)
                    let size=CatalogArtwork.footprint(draft.size)
                    draft.scale=Double(CatalogArtwork.scale(draft.size))
                    @MainActor func pair(_ settle:TimeInterval) throws->(NSBitmapImageRep,NSBitmapImageRep,Difference) {
                        let art=try Self.image(CatalogArtwork(tile:entry.draft(in:desk)).environment(\.catalogSampleTime,moment),
                                               size,settle:settle)
                        let card=try Self.image(ScaledFace(tile:draft,shadow:false).environment(\.catalogSampleTime,moment)
                            .foregroundStyle(.white),size,settle:settle)
                        return (art,card,try Difference(art,card))
                    }
                    var (art,card,difference)=try pair(0.05)
                    // An entrance fade can still be running. Compare the
                    // resting card before calling it a different design.
                    if difference.changed>=0.01 || difference.mean>=0.006 {(art,card,difference)=try pair(0.8)}
                    if difference.changed>=0.01 || difference.mean>=0.006,
                       let path=ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] {
                        // Leave both images behind for review.
                        for (kind,bitmap) in [("catalog",art),("desktop",card)] {
                            try bitmap.representation(using:.png,properties:[:])?.write(
                                to:URL(fileURLWithPath:path).appendingPathComponent("differs-\(name)-\(kind).png"))
                        }
                    }
                    // The log shows how far below the limits each card stays and that a scene has colour.
                    note(String(format:"DRAWN %@ changed %.5f mean %.5f painted %.3f",name,difference.changed,difference.mean,difference.painted))
                    XCTAssertLessThan(difference.changed,0.01,name)
                    XCTAssertLessThan(difference.mean,0.006,name)
                    XCTAssertGreaterThan(difference.painted,0.004,name+" is blank")
                    let png=try XCTUnwrap(art.representation(using:.png,properties:[:]))
                    if let other=seen.updateValue(entry.dragKey,forKey:png) {XCTFail(name+" shows the design of "+other)}
                }
            }
        }
        XCTAssertTrue(desk.items.isEmpty)
    }

    /// These examples name a day or a time. Drawn for another month they must
    /// name another one, whatever the clock of this Mac says.
    @MainActor func testDatedExamplesFollowTheMomentOfTheCatalog() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let moment=Date(timeIntervalSince1970:1_798_542_320)
        for kind in [Kind.speedTest,.timeMachine,.news,.reminders] {
            let entry=CatalogEntry.tool(kind)
            @MainActor func picture(_ date:Date) throws->NSBitmapImageRep {
                try Self.image(CatalogArtwork(tile:entry.draft(in:desk)).environment(\.catalogSampleTime,date),CatalogArtwork.footprint(entry.size),settle:0.3)
            }
            let first=try picture(moment),again=try picture(moment),later=try picture(moment+40*86_400)
            XCTAssertEqual(try Difference(first,again).changed,0,accuracy:0.0005,entry.dragKey)
            XCTAssertGreaterThan(try Difference(first,later).changed,0.0005,entry.dragKey)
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
        let edge:CGFloat=352,row:CGFloat=388,perPage=8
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
                        let art=try Self.image(CatalogArtwork(tile:entry.draft(in:desk)),footprint)
                        let card=try Self.image(Card(tile:tile,shadow:false),tile.size)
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
