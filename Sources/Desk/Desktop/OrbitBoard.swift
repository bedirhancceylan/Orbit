import AppKit
import SwiftUI

enum ProfileType:String, Codable, CaseIterable {
    case personal, study, code, campus, evening
    var title:String {
        switch self {
        case .personal:return orbitText("Masaüstüm","Desktop")
        case .study:return orbitText("Ders","Study")
        case .code:return orbitText("Kod","Code")
        case .campus:return orbitText("Kampüs","Campus")
        case .evening:return orbitText("Akşam","Evening")
        }
    }
    var icon:String {
        switch self {
        case .personal:return "rectangle.grid.2x2"
        case .study:return "graduationcap"
        case .code:return "chevron.left.forwardslash.chevron.right"
        case .campus:return "bus"
        case .evening:return "moon.stars"
        }
    }
    var starters:[(PanelID,String)] {
        switch self {
        case .personal:return [(.weather,""),(.timer,""),(.clock,""),(.batteries,""),(.system,"")]
        case .study:return [(.friends,""),(.timer,"focus"),(.three,""),(.calendar,"upcoming"),(.files,"")]
        case .code:return [(.files,""),(.cpu,""),(.network,""),(.timer,"")]
        case .campus:return [(.shuttle,""),(.calendar,""),(.weather,"")]
        case .evening:return [(.desk,""),(.music,""),(.weather,""),(.clock,"")]
        }
    }
}

struct OrbitLocation:Codable,Equatable,Identifiable {
    var id:UUID
    var origin:CGPoint
    var spot:ScreenSpot?
    var finish:Finish
    var scale:Double
    var locked:Bool
    var compact:Bool
    var followsStyle:Bool
    var followsScale:Bool
    init(_ r:Record) {
        id=r.id; origin=r.origin; spot=r.spot; finish=r.finish; scale=r.scale
        locked=r.locked; compact=r.compact; followsStyle=r.followsStyle ?? (r.panel != nil)
        followsScale=r.followsScale ?? (r.panel != nil)
    }
    func apply(_ t:Tile) {
        if t.origin != origin {t.origin=origin}
        if t.spot != spot {t.spot=spot}
        if t.finish != finish {t.finish=finish}
        if t.scale != scale {t.scale=scale}
        if t.locked != locked {t.locked=locked}
        let small=compact && t.panel == .timer && !t.isStudyMode
        if t.compact != small {t.compact=small}
        if t.followsStyle != followsStyle {t.followsStyle=followsStyle}
        if t.followsScale != followsScale {t.followsScale=followsScale}
    }
    var valid:Bool { origin.x.isFinite && origin.y.isFinite && scale.isFinite && (0.65...2).contains(scale) &&
        (spot.map { (0...1).contains($0.x) && (0...1).contains($0.y) } ?? true) }
}

struct OrbitStack:Codable,Equatable,Identifiable {
    var id=UUID()
    var members:[UUID]
    var selected:UUID
    mutating func advance(by n:Int) {
        guard let i=members.firstIndex(of:selected),members.count>1 else {return}
        selected=members[(i+n%members.count+members.count)%members.count]
    }
}

struct OrbitProfile:Codable,Equatable,Identifiable {
    var id=UUID()
    var type:ProfileType
    var name=""
    var title:String { name.isEmpty ? type.title : name }
    var initialized=false
    var forecastDefault: String?
    var forecastName: String?
    var placements=[OrbitLocation]()
    var stacks=[OrbitStack]()
    var display:UInt32?
    var style:Finish?
    var scale:Double?
    var exposed:Set<UUID> {
        let hidden=Set(stacks.flatMap { group in group.members.filter { $0 != group.selected } })
        return Set(placements.map(\.id)).subtracting(hidden)
    }
    func contains(_ id:UUID)->Bool { placements.contains { $0.id==id } }
    mutating func put(_ row:OrbitLocation) {
        if let i=placements.firstIndex(where:{$0.id==row.id}) {placements[i]=row} else {placements.append(row)}
    }
    mutating func remove(_ id:UUID) {
        placements.removeAll{$0.id==id}
        unstack(id)
    }
    mutating func unstack(_ id:UUID) {
        guard let i=stacks.firstIndex(where:{$0.members.contains(id)}) else{return}
        stacks[i].members.removeAll{$0==id}
        if stacks[i].members.count<2 {stacks.remove(at:i)}
        else if stacks[i].selected==id,let first=stacks[i].members.first {stacks[i].selected=first}
    }
    mutating func merge(_ a:UUID,into b:UUID,sizes:[UUID:CGSize])->Bool {
        guard a != b,contains(a),contains(b),let size=sizes[a],size==sizes[b],
              !stacks.contains(where:{$0.members.contains(a)}) else{return false}
        if let i=stacks.firstIndex(where:{$0.members.contains(b)}) {
            stacks[i].members.append(a); stacks[i].selected=a
        } else {stacks.append(.init(members:[b,a],selected:a))}
        if let target=placements.first(where:{$0.id==b}) { moveGroup(a,origin:target.origin,spot:target.spot) }
        return true
    }
    mutating func moveGroup(_ id:UUID,origin:CGPoint,spot:ScreenSpot?) {
        let ids=Set(stacks.first{$0.members.contains(id)}?.members ?? [id])
        for i in placements.indices where ids.contains(placements[i].id) {
            placements[i].origin=origin; placements[i].spot=spot
        }
    }
    mutating func normalize(_ rows:[UUID:Record]) -> Int {
        let old=placements.count
        var seen=Set<UUID>()
        placements=placements.filter { rows[$0.id] != nil && $0.valid && seen.insert($0.id).inserted }
        if let value=scale, !(0.65...2).contains(value) {scale=nil}
        guard !stacks.isEmpty else{return old-placements.count}
        let sizes=Dictionary(uniqueKeysWithValues:placements.compactMap { loc -> (UUID,CGSize)? in
            guard let row=rows[loc.id] else {return nil}
            let size:CGSize
            if InkDesign.resolve(row.panel,row.options) != nil {size=InkDesign.size}
            else if row.kind == .timer && loc.compact && row.options["orbitMode"] != "focus" {size=Metrics.grid(1,1)}
            else {size=row.panel?.size ?? row.kind.toolSize}
            return (loc.id,CGSize(width:size.width*loc.scale,height:size.height*loc.scale))
        })
        var consumed=Set<UUID>(), groups=Set<UUID>()
        stacks=stacks.compactMap { raw in
            var g=raw
            guard groups.insert(g.id).inserted else{return nil}
            var unique=Set<UUID>()
            g.members=g.members.filter { seen.contains($0) && !consumed.contains($0) && unique.insert($0).inserted }
            guard let first=g.members.first, let size=sizes[first] else{return nil}
            g.members=g.members.filter { sizes[$0]==size }
            guard g.members.count>1 else{return nil}
            if !g.members.contains(g.selected){g.selected=first}
            consumed.formUnion(g.members)
            return g
        }
        return old-placements.count
    }
}
extension Kind {
    // These two are offered only as full panels. Other tools may share a
    // Kind with a panel while still having a distinct view in the catalog.
    var canFavoriteAsTool:Bool { self != .timer && self != .aiLimits }
}

struct OrbitBoard:Codable,Equatable {
    var profiles:[OrbitProfile]
    var active:UUID
    var favorites=Set<PanelID>()
    var inkFavorites:Set<String>?
    // Missing in older archives. An empty selection keeps their JSON shape.
    var toolFavorites:Set<Kind>? {
        didSet { toolFavorites=Self.cleanedTools(toolFavorites) }
    }
    var pinned=Set<UUID>()
    // Keep the original Boolean for old archives and readers. No flag
    // means an existing explicit language, even when the value is false.
    var english=false
    var systemLanguage:Bool?
    var languageChoice:OrbitLanguageChoice {
        get {systemLanguage==true ? .system : (english ? .english:.turkish)}
        set {
            systemLanguage=newValue == .system ? true:nil
            english=OrbitFormat(choice:newValue).english
        }
    }
    var shortcut:Int?
    var undo:OrbitProfile?
    var orphans=[OrbitLocation]()
    init(_ items:[Record]=[]) {
        var first=OrbitProfile(type:.personal)
        first.initialized=true
        first.placements=items.map(OrbitLocation.init)
        active=first.id
        profiles=[first]+ProfileType.allCases.dropFirst().map {OrbitProfile(type:$0)}
    }
    var index:Int {profiles.firstIndex{$0.id==active} ?? 0}
    var current:OrbitProfile {
        get {profiles[index]}
        set {let i=index;profiles[i]=newValue}
    }
    private static func cleanedTools(_ values:Set<Kind>?) -> Set<Kind>? {
        guard let values,!values.isEmpty else{return nil}
        guard values.contains(.timer) || values.contains(.aiLimits) else{return values}
        let allowed=values.filter(\.canFavoriteAsTool)
        return allowed.isEmpty ? nil:allowed
    }
    mutating func normalize(_ items:[Record]) {
        // Synthesized Decodable initialization bypasses property observers.
        if toolFavorites != nil {toolFavorites=Self.cleanedTools(toolFavorites)}
        var seen=Set<UUID>()
        let dict=Dictionary(items.map{($0.id,$0)},uniquingKeysWith:{first,_ in first})
        profiles=profiles.filter{seen.insert($0.id).inserted}
        if profiles.isEmpty {profiles=OrbitBoard(items).profiles}
        if !profiles.contains(where:{$0.id==active}) {active=profiles[0].id}
        var lost=Set(orphans.map(\.id))
        for i in profiles.indices {
            for p in profiles[i].placements where dict[p.id]==nil && lost.insert(p.id).inserted {orphans.append(p)}
            _=profiles[i].normalize(dict)
        }
        _=undo?.normalize(dict)
        pinned=pinned.intersection(dict.keys)
    }
}
extension Tile {
    var mode:String {
        guard let value=options["orbitMode"], value==availableMode?.0 else{return ""}
        return value
    }
    var modeTitle:String {
        if let inkDesign {return inkDesign.name}
        switch (panel,mode) {
        case (.timer,"focus"):return orbitText("Ders Odak","Study Focus")
        case (.calendar,"upcoming"):return orbitText("Sıradaki","Upcoming")
        default:return title
        }
    }
    var availableMode:(String,String)? {
        switch panel {
        case .timer:return ("focus",orbitText("Ders Odak","Study Focus"))
        case .calendar:return ("upcoming",orbitText("Sıradaki ve Teslimler","Upcoming & Deadlines"))
        default:return nil
        }
    }
    func setMode(_ value:String) {
        guard let (option,_)=availableMode,value.isEmpty || option==value else{return}
        if panel == .timer {
            guard !timer.running && !timer.paused && !timer.ringing else{return}
            setStudyMode(value=="focus")
        } else {options["orbitMode"]=value}
    }
}
