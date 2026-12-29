import XCTest
@testable import Desk

final class CatalogTests:XCTestCase {
    @MainActor private func model()->Desktop {
        Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }
    @MainActor func testEveryDesignHasCategoryAndUniqueIdentity() {
        let desk=model()
        let all=desk.catalog("",group:.all)
        XCTAssertEqual(Set(OrbitTab.allTools),Set(Kind.allCases.filter(\.canFavoriteAsTool)))
        XCTAssertEqual(OrbitTab.allTools.count,73)
        XCTAssertEqual(all.count,116)
        XCTAssertEqual(Set(CollectionSection.allCases.flatMap(\.cards)),Set(InkDesign.allCases))
        XCTAssertEqual(Set(all).count,all.count)
        XCTAssertEqual(Set(all.map(\.dragKey)).count,all.count)
        var seen=Set<CatalogEntry>()
        for group in OrbitTab.allCases where ![.all,.favorites,.desktop].contains(group) {
            let list=desk.catalog("",group:group)
            XCTAssertFalse(list.isEmpty)
            XCTAssertEqual(list.count,group.catalogCount)
            XCTAssertEqual(Set(list).count,list.count)
            seen.formUnion(list)
        }
        XCTAssertEqual(seen,Set(all))
        XCTAssertEqual(all.first,.panel(.timer))
        XCTAssertTrue(desk.catalog("",group:.study).contains(.tool(.pomodoro)))
        XCTAssertTrue(desk.catalog("",group:.code).contains(.tool(.git)))
        XCTAssertTrue(desk.catalog("",group:.visuals).contains(.tool(.hourglass)))
    }
    @MainActor func testNetworkTitlesKeepPreviousSearchTermsAndIdentities() {
        let previous=OrbitLanguage.english
        defer {OrbitLanguage.english=previous}
        let desk=model()
        let cards:[CatalogEntry]=[.panel(.network),.tool(.network),.ink(.network)]
        XCTAssertEqual(cards.map(\.dragKey),["15","tool.network","ink.network"])
        for english in [false,true] {
            OrbitLanguage.english=english
            XCTAssertTrue(cards.allSatisfy{$0.name==(english ? "Network Activity":"Ağ etkinliği")})
            for query in ["Ağ","Network","Ağ etkinliği","Network Activity"] {
                XCTAssertTrue(Set(cards).isSubset(of:desk.catalog(query,group:.all)),query)
            }
            let previousMatches=desk.catalog("Ağ trafiği",group:.all)
            XCTAssertTrue(previousMatches.contains(.panel(.network)))
            XCTAssertTrue(previousMatches.contains(.tool(.network)))
        }
    }
    @MainActor func testCrossLanguageSearchAndRanking() {
        let desk=model()
        XCTAssertEqual(desk.catalog("   Pomodoro ",group:.all).first,.tool(.pomodoro))
        XCTAssertEqual(desk.catalog("Sifre olmayan 1284",group:.all),[])
        XCTAssertTrue(desk.catalog("DONUSTURUCU",group:.tools).contains(.tool(.convert)))
        XCTAssertTrue(desk.catalog("ISLEMCI",group:.system).contains(.tool(.activity)))
        XCTAssertFalse(desk.catalog("git",group:.time).contains(.tool(.git)))
        for kind in OrbitTab.allTools {
            XCTAssertTrue(desk.catalog(kind.name,group:.all).contains(.tool(kind)),kind.rawValue)
            XCTAssertTrue(desk.catalog(kind.english,group:.all).contains(.tool(kind)),kind.rawValue)
        }
    }
    @MainActor func testAllToolDraftsAreLocalUnlockedPreviewsAndSeparateFromPanels() {
        let desk=model()
        for kind in OrbitTab.allTools {
            let entry=CatalogEntry.tool(kind)
            let draft=entry.draft(in:desk)
            XCTAssertTrue(draft.isPreview && !draft.locked)
            XCTAssertTrue(entry.matches(draft))
            XCTAssertNil(draft.panel)
            XCTAssertEqual(draft.kind,kind)
            XCTAssertEqual(draft.size,entry.size)
            XCTAssertNotEqual(entry.draft(in:desk).id,draft.id)
            XCTAssertTrue(draft.catalogMatches(PanelID.normalized(kind.english)))
        }
        XCTAssertTrue(desk.items.isEmpty)
        XCTAssertNil(desk.placement)
        XCTAssertFalse(CatalogEntry.tool(.clock).matches(desk.draft(.clock)))
    }
    @MainActor func testFavoritesIncludeBothDesignsEvenForSameKind() {
        let desk=model()
        desk.board.favorites=[.music]
        desk.board.toolFavorites=[.music,.pomodoro]
        XCTAssertEqual(Set(desk.catalog("",group:.favorites)),[.panel(.music),.tool(.music),.tool(.pomodoro)])
        XCTAssertEqual(desk.catalog("pomodoro",group:.favorites),[.tool(.pomodoro)])
        XCTAssertTrue(desk.catalog("pollen",group:.favorites).isEmpty)
    }
    @MainActor func testPanelTitlesAndSearchInBothLanguages() {
        let expected:[PanelID:(String,String)]=[
            .air:("Hava kalitesi","Air Quality"),.countdown:("Geri sayım","Countdown"),
            .clock:("Saat","Clock"),.files:("Dosya alanı","Files"),.timer:("Sayaç","Timer"),
            .day:("Günün akışı","Day Progress"),.system:("Sistem","System"),
            .currency:("Döviz","Currency"),.cpu:("CPU geçmişi","CPU History"),
            .audio:("Ses çıkışı","Audio Device"),.stock:("Borsa","Stock"),
            .music:("Şimdi çalıyor","Now Playing"),.weather:("Hava durumu","Weather"),
            .batteries:("Piller","Batteries"),.network:("Ağ etkinliği","Network Activity"),.desk:("Çalışma masası","Desk"),
            .radar:("Yağış radarı","Rain Radar"),.storage:("Depolama","Storage"),
            .activity:("CPU ve bellek","CPU & Memory"),.calendar:("Takvim","Calendar"),
            .clipboard:("Pano","Clipboard"),.devices:("Bağlı aygıtlar","Devices"),.caffeine:("Uyanık tut","Caffeine"),
            .three:("Bugünün Üçü","Today's Three"),.shuttle:("Kampüsten Çıkış","Campus Shuttle"),
            .friends:("Çalışıyorum","Studying"),.limits:("AI Limitleri","AI Limits")
        ]
        let saved=OrbitLanguage.english,desk=model()
        defer {OrbitLanguage.english=saved}
        XCTAssertEqual(Set(expected.keys),Set(PanelID.allCases))
        for english in [false,true] {
            OrbitLanguage.english=english
            for (panel,names) in expected {
                XCTAssertEqual(panel.name,english ? names.1:names.0,panel.rawValue.description)
                for title in [names.0,names.1] {
                    XCTAssertTrue(desk.catalog(title,group:.all).contains(.panel(panel)),title)
                }
            }
        }
    }
}
