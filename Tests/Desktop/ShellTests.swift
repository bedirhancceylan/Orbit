import SwiftUI
import XCTest
@testable import Desk

final class ShellTests:XCTestCase {
    @MainActor private func model() -> Desktop {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return Desktop(file:LayoutFile(url:url))
    }

    @MainActor func testEveryCatalogDraftAndBothLanguageIndexes() {
        let desk=model()
        let entries=desk.catalog("",group:.all)
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        XCTAssertEqual(entries.count,116)
        var labels=[CatalogEntry:[String]]()
        for english in [false,true] {
            OrbitLanguage.english=english
            for entry in entries {
                let tile=entry.draft(in:desk)
                XCTAssertEqual(tile.modeTitle,entry.name,entry.dragKey)
                XCTAssertFalse(entry.name.isEmpty,entry.dragKey)
                XCTAssertTrue(entry.matches(tile),entry.dragKey)
                XCTAssertNil(tile.desktop)
                XCTAssertTrue(tile.isPreview)
                XCTAssertEqual(tile.size,entry.size,entry.dragKey)
                XCTAssertFalse(tile.timer.running || tile.timer.ringing)
                labels[entry,default:[]].append(entry.name)
            }
        }
        for english in [false,true] {
            OrbitLanguage.english=english
            for entry in entries {
                for name in labels[entry] ?? [] {
                    let list=desk.catalog("  "+name+"  ",group:.all).galleryOrder
                    XCTAssertTrue(list.contains(entry),"\(entry.dragKey) · \(name)")
                    XCTAssertEqual(Set(list).count,list.count)
                }
            }
        }
        XCTAssertTrue(desk.items.isEmpty && desk.panels.isEmpty && desk.current.placements.isEmpty)
    }

    /// The words of the windows on each of their surfaces, in both appearances.
    @MainActor func testTheWordsOfAWindowAreReadable() throws {
        func light(_ color:Color) throws->Double {
            let c=try XCTUnwrap(NSColor(color).usingColorSpace(.sRGB))
            func linear(_ part:CGFloat)->Double {
                let value=Double(part)
                return value<=0.04045 ? value/12.92:pow((value+0.055)/1.055,2.4)
            }
            let red=linear(c.redComponent)*0.2126,green=linear(c.greenComponent)*0.7152,blue=linear(c.blueComponent)*0.0722
            return red+green+blue
        }
        func contrast(_ a:Color,_ b:Color) throws->Double {
            let first=try light(a)+0.05,second=try light(b)+0.05
            return max(first,second)/min(first,second)
        }
        for scheme in [ColorScheme.dark,ColorScheme.light] {
            let style=ShellStyle(scheme)
            for ground in [style.window,style.sidebar,style.panel,style.control] {
                for ink in [style.text,style.muted,style.accent,style.warning,style.danger] {
                    let value=try contrast(ink,ground)
                    XCTAssertGreaterThan(value,4.5)
                }
            }
            let button=try contrast(style.onAccent,style.accent)
            XCTAssertGreaterThan(button,4.5)
            let plate=try contrast(style.plate,style.sidebar)
            XCTAssertGreaterThan(plate,1.15,"The open page has to stand out in the side list")
        }
    }

    /// All eight scales stand side by side in the narrowest place, the group in the settings of a card.
    @MainActor func testEveryScaleFitsTheSettingsOfACard() {
        _ = NSApplication.shared
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        for english in [false,true] {
            OrbitLanguage.english=english
            let segments=CardSegments(options:Metrics.scales,selection:1,title:{OrbitFormat.current.number($0*100)}) {_ in}
            let width=NSHostingController(rootView:segments).sizeThatFits(in:CGSize(width:1000,height:100)).width
            XCTAssertLessThanOrEqual(width,396-2*InspectorFit.insetX-2*16)
        }
    }

    /// The settings once showed the Turkish names of the record to everybody.
    @MainActor func testEveryAccentHasANameInBothLanguages() {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        OrbitLanguage.english=false
        XCTAssertEqual(Accent.allCases.map(\.title),Accent.allCases.map(\.rawValue))
        OrbitLanguage.english=true
        XCTAssertTrue(Set(Accent.allCases.map(\.title)).isDisjoint(with:Accent.allCases.map(\.rawValue)))
    }

    /// The order of the side list: the collection, favorites, the desktop, all categories and then each of them.
    func testAPageComesFromTheSideOfItsButton() {
        let list=[CatalogPage.place(.all,collection:true)]+[.favorites,.desktop,.all,.study,.campus,.visuals].map {CatalogPage.place($0,collection:false)}
        XCTAssertEqual(list,list.sorted())
        XCTAssertEqual(Set(list).count,list.count)
        XCTAssertGreaterThan(CatalogPage.side(from:0,to:2,opens:false).height,0,"A button below brings its page from below")
        XCTAssertLessThan(CatalogPage.side(from:2,to:0,opens:false).height,0)
        XCTAssertEqual(CatalogPage.side(from:3,to:9,opens:true),CGSize(width:PagePassage.room,height:0),"A category opens like its arrow points")
        XCTAssertEqual(CatalogPage.row(from:2,to:1).width,-CatalogPage.row(from:1,to:2).width)
    }

    @MainActor func testMixedResultsKeepStableOrderInsideVisibleGroups() {
        let desk=model()
        let list:[CatalogEntry]=[.panel(.timer),.ink(.timer),.tool(.word),.ink(.study),.panel(.three)]
        XCTAssertEqual(list.galleryOrder,[.ink(.timer),.ink(.study),.panel(.timer),.tool(.word),.panel(.three)])
        for term in ["CPU","Timer","saat","ai","müzik",""] {
            let matches=desk.catalog(term,group:.all)
            let displayed=matches.galleryOrder
            XCTAssertEqual(displayed,displayed.galleryOrder)
            XCTAssertEqual(displayed.count,matches.count)
            XCTAssertEqual(Set(displayed),Set(matches))
        }
        let a=Tile(PanelID.day.record()),b=Tile(PanelID.clock.record()),c=Tile(PanelID.timer.record())
        var profile=OrbitProfile(type:.study)
        profile.put(OrbitLocation(b.record))
        XCTAssertEqual([a,b,c].inProfileOrder(profile).map(\.id),[b.id,a.id,c.id])
    }

    @MainActor func testAllPreviewFramesFitWithoutMutatingDesktopScale() {
        let desk=model()
        let entries=desk.catalog("",group:.all)
        for viewport in [CGSize(width:526,height:255),CGSize(width:422,height:255),CGSize(width:422,height:567),
                         CGSize(width:358,height:238),CGSize(width:540,height:600)] {
            for entry in entries {
                let tile=entry.draft(in:desk)
                tile.scale=1.5
                let original=tile.record
                let fit=InspectorFit(size:tile.size,viewport:viewport)
                XCTAssertGreaterThan(fit.scale,0)
                XCTAssertLessThanOrEqual(fit.scale,1)
                XCTAssertLessThanOrEqual(fit.size.width+2*InspectorFit.insetX,viewport.width+0.001)
                XCTAssertLessThanOrEqual(fit.size.height+2*InspectorFit.insetY,viewport.height+0.001)
                XCTAssertEqual(fit.size.width/fit.size.height,tile.size.width/tile.size.height,accuracy:0.0001)
                XCTAssertEqual(tile.record,original)
            }
        }
    }

    @MainActor func testSearchVocabularyAndDesignIdentity() {
        let desk=model()
        let terms:[String:CatalogEntry]=[
            "OCR":.ink(.lens),"iki şehir":.ink(.overlap),"dosya bırak":.ink(.shelf),"ara":.ink(.gap),
            "Caffeine":.panel(.caffeine),"Keep Awake":.panel(.caffeine),
            "Araç kutusu":.tool(.toolbox),"Toolbox":.tool(.toolbox),"Sleep Controls":.tool(.toolbox)
        ]
        for (text,entry) in terms {
            let list=desk.catalog(text,group:.all)
            XCTAssertTrue(list.contains(entry),text)
            XCTAssertTrue(entry.draft(in:desk).catalogMatches(CatalogQuery(text,placed:true)),text)
        }
        for group in OrbitTab.allCases where ![.desktop,.all,.favorites].contains(group) {
            let all=desk.catalog("",group:group)
            let visible=all.categoryOrder
            XCTAssertTrue(visible.starts(with:all.recommended))
            XCTAssertEqual(Set(visible),Set(all))
            XCTAssertEqual(visible.count,all.count)
        }
        XCTAssertEqual(desk.catalog("Dosya",group:.all).galleryOrder.first,.ink(.shelf))
    }

    @MainActor func testMotionPauseDoesNotChangeTimerOrPersistentSettings() throws {
        for kind in [Kind.hourglass,.landscape,.mac,.concert,.stars,.photos] {
            let tile=Tile(Record(kind:kind))
            tile.timer.start(minutes:10,at:.now)
            let before=tile.record
            if kind == .photos {
                XCTAssertFalse(tile.canPauseMotion)
                tile.motionAvailable=true
            }
            XCTAssertTrue(tile.canPauseMotion)
            tile.motionPaused=true
            XCTAssertTrue(tile.timer.running)
            XCTAssertEqual(tile.timer.runID,before.timer.runID)
            XCTAssertEqual(tile.options,before.options)
            XCTAssertFalse(Tile(tile.record).motionPaused)
            XCTAssertFalse(Tile(tile.record,preview:true).canPauseMotion)
        }
    }

    @MainActor func testR14AllCategoryMatchesAppearWithoutRevealingSecondaryRows() {
        let desk=model()
        let groups=OrbitTab.allCases.filter{![.all,.favorites,.desktop].contains($0)}
        let entries=groups.flatMap {desk.displayedCatalog("",group:$0)}
        XCTAssertEqual(groups.count,12)
        XCTAssertEqual(entries.count,171)
        XCTAssertEqual(Set(entries).count,116)
        for group in groups {
            let all=desk.catalog("",group:group)
            let first=desk.displayedCatalog("",group:group)
            XCTAssertEqual(first.count,Set(first).count)
            XCTAssertEqual(Set(first),Set(all))
        }
        let campus=desk.displayedCatalog("",group:.campus)
        XCTAssertEqual(campus.count,13)
        XCTAssertEqual(Array(campus.prefix(8)),[.ink(.upcoming),.ink(.rain),.ink(.shuttle),.panel(.shuttle),
                                               .panel(.radar),.panel(.air),.tool(.reminders),.tool(.map)])
    }
}
