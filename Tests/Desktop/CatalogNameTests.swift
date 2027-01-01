import XCTest
@testable import Desk

final class CatalogNameTests:XCTestCase {
    @MainActor private func model()->Desktop {
        Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }
    @MainActor func testEveryVisibleTitleFindsExactlyItsOwnDesignFirst() throws {
        let desk=model(),saved=OrbitLanguage.english
        defer { OrbitLanguage.english=saved }
        var identities=Set<String>()
        for english in [false,true] {
            OrbitLanguage.english=english
            let all=desk.displayedCatalog("",group:.all)
            XCTAssertEqual(all.count,116)
            XCTAssertEqual(Set(all.map(\.name)).count,116)
            for action in ["önizleme","Favorilere ekle","Favorilerden çıkar","Masaüstüne ekle","preview","Add to favorites","Remove from favorites","Add to desktop"] {
                XCTAssertEqual(Set(all.map{$0.actionLabel(action)}).count,116)
            }
            let keys=Set(all.map(\.dragKey))
            if !identities.isEmpty {XCTAssertEqual(keys,identities)}
            identities=keys
            for item in all {
                XCTAssertEqual(desk.displayedCatalog(item.name,group:.all).first,item,item.name)
            }
        }
    }

    @MainActor func testPlacedSearchPreservesCombiningMarksAndCustomTitleMatching() {
        let desk=model()
        let tiles=desk.catalog("",group:.all).map{$0.draft(in:desk)}
        for term in ["yağı\u{0307}ş"," I  \u{0307}","İSTANBUL","ağ","MB/s","’","","ODAK"] {
            let key=PanelID.normalized(term)
            let prepared=CatalogQuery(term,placed:true)
            let previous=tiles.filter { tile in
                key.isEmpty || CatalogQuery(key).matches(CatalogEntry(tile)) ||
                    PanelID.normalized(tile.modeTitle).contains(key)
            }
            XCTAssertEqual(tiles.filter{$0.catalogMatches(prepared)}.map(\.id),previous.map(\.id),term)
        }
    }

    @MainActor func testNamesThatFitComeBeforeRelatedCards() {
        let desk=model(),saved=OrbitLanguage.english
        defer { OrbitLanguage.english=saved }
        for (english,queries) in [(false,["saat","mola","ağ","MUZIK","gunun","işlemci"]),(true,["clock","calendar","music"])] {
            OrbitLanguage.english=english
            for query in queries {
                let names=desk.catalog(query,group:.all).map {" "+PanelID.normalized($0.name)}
                let fits=names.map {$0.contains(" "+PanelID.normalized(query))}
                XCTAssertTrue(fits.contains(true) && fits.contains(false),query)
                XCTAssertEqual(fits,fits.filter {$0}+fits.filter {!$0},query)
            }
        }
    }

    @MainActor func testSharedNamesStayTogetherAndUnitsAreWords() {
        let desk=model(),saved=OrbitLanguage.english
        defer { OrbitLanguage.english=saved }
        let families:[([String],Set<CatalogEntry>)]=[
            (["Sayaç","Timer"],[.panel(.timer),.ink(.timer)]),
            (["Ağ etkinliği","Network Activity"],[.panel(.network),.tool(.network),.ink(.network)]),
            (["AI sınırları","AI Limits","AI Usage Limits","AI kullanım sınırları"],[.panel(.limits),.ink(.limits)]),
            (["Bugünün Üçü","Today’s Three","Today's Three"],[.panel(.three),.ink(.tasks)]),
            (["Sistem özeti"],[.panel(.system),.tool(.system)]),
            (["Day Progress"],[.panel(.day),.tool(.day)]),
            (["CPU & Memory"],[.panel(.activity),.ink(.cpu)])]
        let examples:[String:CatalogEntry]=[
            "Ağ etkinliği bit":.ink(.network),"AG ETKINLIGI BAYT":.panel(.network),"Network Activity average":.tool(.network),
            "halkalı AI sınırları":.ink(.limits),"cubuklu ai sinirlari":.panel(.limits),
            "Bugünün Üçü kitaplı":.ink(.tasks),"list Today’s Three":.panel(.three),
            "sayaç kadran":.ink(.timer),"timer dial":.ink(.timer),"ön ayarlı sayaç":.panel(.timer),
            "son dakika sistem özeti":.tool(.system),"CPU ring sistem":.panel(.system),
            "day progress gauge":.tool(.day),"Day Progress · Landscape":.panel(.day),
            "CPU & Memory — Apps":.panel(.activity),"CPU çekirdekler":.ink(.cpu)]
        for english in [false,true] {
            OrbitLanguage.english=english
            for (old,family) in families {
                for name in old {
                    XCTAssertEqual(Set(desk.catalog(name,group:.all).prefix(family.count)),family,name)
                }
            }
            for (query,entry) in examples {
                XCTAssertEqual(desk.catalog(query,group:.all).first,entry,query)
                XCTAssertTrue(entry.draft(in:desk).catalogMatches(CatalogQuery(query,placed:true)),query)
            }
            for unit in ["bit","bit/s","Mbps"] {
                XCTAssertEqual(desk.catalog(unit,group:.all),[.ink(.network)],unit)
            }
            for unit in ["bayt","bayt/s","MB/s"] {
                XCTAssertEqual(desk.catalog(unit,group:.all),[.panel(.network)],unit)
            }
        }
    }

    @MainActor func testFamilySearchKeepsFavoritesAndPersonalLabelsSeparate() {
        let desk=model(),saved=OrbitLanguage.english
        defer { OrbitLanguage.english=saved }
        desk.board.favorites=[.network]
        desk.board.inkFavorites=[InkDesign.network.rawValue]
        let tile=CatalogEntry.ink(.network).draft(in:desk)
        tile.label="Lab WiFi"
        let options=tile.options
        for english in [true,false] {
            OrbitLanguage.english=english
            XCTAssertEqual(Set(desk.catalog("Network Activity",group:.favorites)),[.panel(.network),.ink(.network)])
            XCTAssertEqual(desk.catalog("bit",group:.favorites),[.ink(.network)])
            XCTAssertEqual(tile.label,"Lab WiFi")
            XCTAssertEqual(tile.options,options)
        }
        desk.board.favorites=[]
        XCTAssertEqual(desk.catalog("Ağ etkinliği",group:.favorites),[.ink(.network)])
        XCTAssertTrue(desk.catalog("bit",group:.time).isEmpty)
    }
}
