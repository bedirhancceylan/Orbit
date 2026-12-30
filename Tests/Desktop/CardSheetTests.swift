import XCTest
import SwiftUI
import AppKit
@testable import Desk

/// Every catalogue illustration next to the card that lands on the desktop.
/// Set ORBIT_CARD_SHEETS to a folder to export them. Uses isolated previews,
/// never a placed card, a live session, a permission or a user profile.
final class CardSheetTests:XCTestCase {
    @MainActor static func image<V:View>(_ view:V,_ size:CGSize,scale:CGFloat=1,settle:TimeInterval=0.05) throws->NSBitmapImageRep {
        _=NSApplication.shared
        let host=NSHostingView(rootView:view.frame(width:size.width,height:size.height)
            .environment(\.displayScale,scale).environment(\.colorScheme,.dark))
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
        host.layoutSubtreeIfNeeded()
        let bitmap=try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*scale),pixelsHigh:Int(size.height*scale),
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0))
        bitmap.size=size
        host.cacheDisplay(in:host.bounds,to:bitmap)
        return bitmap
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
                        let art=try Self.image(CatalogArtwork(entry:entry),CGSize(width:320,height:entry.exampleHeight))
                        let card=try Self.image(Card(tile:tile,shadow:false),tile.size)
                        let x=12+CGFloat(slot%2)*(edge*2+24),y=size.height-row*CGFloat(slot/2+1)
                        let fit=min(1,edge/tile.size.width,edge/tile.size.height)
                        art.draw(in:CGRect(x:x+16,y:y+row-28-entry.exampleHeight,width:320,height:entry.exampleHeight))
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
