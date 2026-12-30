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
            XCTAssertTrue(draft.catalogMatches(CatalogQuery(kind.english,placed:true)))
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
            .air:("Hava kalitesi","Air Quality"),.countdown:("Hedefe kalan süre","Date Countdown"),
            .clock:("Analog ve dijital saat","Dual Clock"),.files:("Dosya alanı","File Tray"),.timer:("Hazır süreli sayaç","Preset Timer"),
            .day:("Günün akışı","Day Progress · Landscape"),.system:("Sistem özeti","System Summary"),
            .currency:("Çapraz kurlar","Exchange Rates"),.cpu:("İşlemci geçmişi","CPU History"),
            .audio:("Ses çıkışı","Audio Output"),.stock:("Hisse fiyatı","Stock Price"),
            .music:("Şimdi çalıyor","Now Playing"),.weather:("Saatlik hava","Hourly Weather"),
            .batteries:("Piller","Batteries"),.network:("Ağ trafiği · bayt","Network Traffic · Bytes"),.desk:("Çalışma masası","Desk"),
            .radar:("Yağış radarı","Rain Radar"),.storage:("Depolama","Storage"),
            .activity:("İşlemci ve bellek","CPU & Memory · Apps"),.calendar:("Aylık takvim","Monthly Calendar"),
            .clipboard:("Son iki kopya","Recent Clipboard"),.devices:("Bağlı aygıtlar","Connected Devices"),.caffeine:("Uyanık tut","Keep Awake"),
            .three:("Bugünün Üçü · liste","Today’s Three · List"),.shuttle:("Kampüsten çıkış","Leave for Campus Shuttle"),
            .friends:("Çalışıyorum","Study Status"),.limits:("AI sınırları · çubuklar","AI Limits · Bars")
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
