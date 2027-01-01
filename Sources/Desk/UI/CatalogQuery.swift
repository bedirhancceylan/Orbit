import Foundation

/// Catalog search is bilingual even when the display language changes.
/// The index contains only public, static titles and vocabulary.
struct CatalogQuery {
    let normalized:String
    private let text:String
    private let tokens:[String]
    private static let units:Set<String>=["bit","bits","bit/s","bayt","bayt/s","bytes","mb/s","mbps"]

    init(_ input:String, placed:Bool=false) {
        normalized=PanelID.normalized(input)
        // Placed cards historically search the normalized key. Combining marks
        // can change a dotless i on the second fold, but not the custom title.
        text=placed ? Self.fold(normalized) : Self.foldNormalized(normalized)
        tokens=text.split(separator:" ").map(String.init)
    }
    var isEmpty:Bool {text.isEmpty}

    private static func fold(_ value:String)->String {
        foldNormalized(PanelID.normalized(value))
    }

    private static func foldNormalized(_ value:String)->String {
        let raw=value
            .replacingOccurrences(of:"’",with:"")
            .replacingOccurrences(of:"'",with:"")
        return raw.split { !$0.isLetter && !$0.isNumber && $0 != "/" }.joined(separator:" ")
    }

    /// A unit is a whole word. In particular, "bit" cannot match "Orbit".
    private struct Words {
        let titles:Set<String>
        let previous:Set<String>
        let terms:String
        let units:Set<String>
        init(_ item:CatalogEntry) {
            let names:(String,String)
            let aliases:String
            switch item {
            case .panel(let p): names=p.names;aliases=p.searchKey
            case .ink(let i): names=i.names;aliases=i.searchKey
            case .tool(let k): names=(k.name,k.english);aliases=k.toolSearchKey
            }
            titles=[fold(names.0),fold(names.1)]
            previous=Set(item.sharedSearchNames.map(fold))
            terms=fold([names.0,names.1,aliases,item.distinguishingTerms].joined(separator:" ")+" "+item.sharedSearchNames.joined(separator:" "))
            units=CatalogQuery.units.intersection(terms.split(separator:" ").map(String.init))
        }
    }
    private static let index:[CatalogEntry:Words]={
        let items=PanelID.allCases.map(CatalogEntry.panel) + InkDesign.allCases.map(CatalogEntry.ink) + Kind.allCases.map(CatalogEntry.tool)
        return Dictionary(uniqueKeysWithValues:items.map{($0,Words($0))})
    }()

    func matches(_ item:CatalogEntry)->Bool {
        guard !isEmpty else{return true}
        guard let words=Self.index[item] else{return false}
        return tokens.allSatisfy { token in
            Self.units.contains(token) ? words.units.contains(token):words.terms.contains(token)
        }
    }

    /// Stable buckets retain the gallery's order for ties. A name that begins with the text
    /// or has a word that does comes before a card that is only related to it.
    func ranked(_ items:[CatalogEntry])->[CatalogEntry] {
        var exact=[CatalogEntry](),family=[CatalogEntry](),opening=[CatalogEntry](),inside=[CatalogEntry](),other=[CatalogEntry]()
        for item in items {
            let words=Self.index[item]
            if words?.titles.contains(text)==true {exact.append(item)}
            else if words?.previous.contains(text)==true {family.append(item)}
            else if words?.titles.contains(where:{$0.hasPrefix(text)})==true {opening.append(item)}
            else if words?.titles.contains(where:{$0.contains(" "+text)})==true {inside.append(item)}
            else {other.append(item)}
        }
        return exact+family+opening+inside+other
    }
}

private extension CatalogEntry {
    var sharedSearchNames:[String] {
        switch self {
        case .ink(.gap):return ["Boşluğum","Focus Window"]
        case .panel(.timer),.ink(.timer):return ["Sayaç","Timer","Zamanlayıcı"]
        case .panel(.network),.tool(.network),.ink(.network):return ["Ağ etkinliği","Network Activity"]
        case .panel(.three),.ink(.tasks):return ["Bugünün Üçü","Today’s Three"]
        case .panel(.limits),.ink(.limits):return ["AI kullanım sınırları","AI Usage Limits","AI sınırları","AI Limits","AI Limitleri"]
        case .panel(.system),.tool(.system):return ["Sistem özeti","System Summary","System Overview"]
        case .panel(.day),.tool(.day):return ["Day Progress","Günün akışı","Gün ilerlemesi"]
        case .panel(.activity),.ink(.cpu):return ["CPU & Memory","CPU ve bellek","İşlemci ve bellek"]
        default:return []
        }
    }
    var distinguishingTerms:String {
        switch self {
        case .panel(.timer):return "hızlı dakika ön ayarlı preset quick"
        case .ink(.timer):return "kadran kadranlı ibre dial"
        case .panel(.network):return "bayt bayt/s MB/s bytes"
        case .tool(.network):return "ortalama IP average address"
        case .ink(.network):return "bit bit/s Mbps bits"
        case .panel(.three):return "liste onay checklist"
        case .ink(.tasks):return "kitap kitaplı ders book subject"
        case .panel(.limits):return "çubuk çubuklu şerit bars"
        case .ink(.limits):return "halka halkalı daire ring"
        case .panel(.system):return "işlemci halkası CPU ring"
        case .tool(.system):return "son dakika last minute"
        case .panel(.day):return "manzara güneş landscape"
        case .tool(.day):return "yay gösterge gauge"
        case .panel(.activity):return "süreç uygulama processes"
        case .ink(.cpu):return "çekirdek çekirdekler cores"
        default:return ""
        }
    }
}
