import Foundation
import Engine

/// What a damaged or newer layout can lose without closing the whole desk.
/// The file itself is copied before the first save, so the parts stay there.
enum LayoutPart:Int,CaseIterable {
    case favorite, profile, place, style, study, goal, setting
    var name:String {
        switch self {
        case .favorite:return orbitText("favori","favorite")
        case .profile:return orbitText("profil türü","profile type")
        case .place:return orbitText("kart konumu","card position")
        case .style:return orbitText("kart görünümü","card style")
        case .study:return orbitText("çalışma aralığı","study interval")
        case .goal:return orbitText("günlük hedef","daily goal")
        case .setting:return orbitText("genel ayar","general setting")
        }
    }
    static func list(_ parts:Set<Self>)->String {
        allCases.filter(parts.contains).map(\.name).joined(separator:", ")
    }
}

/// One element of a list. A value that this version cannot read costs itself,
/// not the elements around it.
struct Kept<Value:Decodable>:Decodable {
    let value:Value?
    init(from decoder:Decoder) throws { value = try? Value(from:decoder) }
}

/// JSONEncoder writes a dictionary with identifiers or dates as keys as a flat
/// list of keys and values. Dates are read from the original bytes.
private struct KeptPairs<Key:Decodable&Hashable,Value:Decodable>:Decodable {
    var values=[Key:Value]()
    var complete=true
    init(from decoder:Decoder) throws {
        var list=try decoder.unkeyedContainer()
        while !list.isAtEnd {
            let key=try list.decode(Kept<Key>.self).value
            let value=list.isAtEnd ? nil:try list.decode(Kept<Value>.self).value
            if let key,let value,values[key]==nil {values[key]=value} else {complete=false}
        }
    }
}

/// The study history when it cannot be decoded as a whole.
struct KeptFocus:Decodable {
    let archive:FocusArchive
    let complete:Bool
    private enum Field:String,CodingKey {case sessions, pots, timeZone, ledger, goal}
    private struct Entry:Decodable {
        let entry:FocusEntry
        let complete:Bool
        private enum Field:String,CodingKey {case id, widget, label, started, spans, completed, spanTopics}
        init(from decoder:Decoder) throws {
            let fields=try decoder.container(keyedBy:Field.self)
            let raw=try fields.decode([Kept<StudySpan>].self,forKey:.spans)
            let topics=try fields.decodeIfPresent([Int:String].self,forKey:.spanTopics)
            var row=FocusEntry(id:try fields.decode(UUID.self,forKey:.id),widget:try fields.decode(UUID.self,forKey:.widget),
                               label:try fields.decode(String.self,forKey:.label),started:try fields.decode(Date.self,forKey:.started),
                               completed:try fields.decode(Bool.self,forKey:.completed),spanTopics:topics)
            // An empty interval marks the place, so the topics keep their index.
            row.spans=raw.map {$0.value ?? StudySpan(start:row.started,end:row.started)}
            entry=row
            complete=raw.allSatisfy {$0.value != nil}
        }
    }
    private struct Ledger:Decodable {
        let since:Date
        let other:KeptPairs<Date,[Kept<StudySpan>]>
        let cutoffs:KeptPairs<Date,[Kept<Date>]>
    }
    init(from decoder:Decoder) throws {
        if let whole=try? FocusArchive(from:decoder) {archive=whole;complete=true;return}
        let fields=try decoder.container(keyedBy:Field.self)
        let sessions=try fields.decode(KeptPairs<UUID,Entry>.self,forKey:.sessions)
        var focus=FocusArchive(timeZone:try fields.decode(String.self,forKey:.timeZone))
        focus.sessions=sessions.values.mapValues(\.entry)
        focus.pots=(try? fields.decode([Int].self,forKey:.pots)) ?? []
        focus.goal=(try? fields.decodeIfPresent(Int.self,forKey:.goal)) ?? nil
        if let ledger=(try? fields.decodeIfPresent(Ledger.self,forKey:.ledger)) ?? nil {
            focus.ledger=StudyLedger(since:ledger.since,other:ledger.other.values.mapValues {$0.compactMap(\.value)},
                                     cutoffs:ledger.cutoffs.values.mapValues {$0.compactMap(\.value)})
        }
        archive=focus
        complete=false
    }
}

extension FocusArchive {
    /// Leaves out only what breaks the rules of the stored history.
    mutating func repair()->Set<LayoutPart> {
        guard !validForStorage else {return []}
        var parts=Set<LayoutPart>()
        if let minutes=goal,!Self.goals.contains(minutes) {goal=nil;parts.insert(.goal)}
        let before=self
        for (id,row) in sessions {sessions[id]=id==row.id ? row.repaired:nil}
        let most=completedCount
        pots=pots.filter {(0...most).contains($0)}
        let days=calendar
        ledger?.repair(in:days)
        if self != before {parts.insert(.study)}
        return parts
    }
}

private extension FocusEntry {
    /// The topics move together with the intervals that stay.
    var repaired:Self? {
        var row=self,topics=[Int:String](),total=0.0
        row.spans=[]
        for (index,span) in spans.enumerated() where span.valid && total+span.seconds<=Double(DurationText.limit) {
            if let topic=spanTopics?[index] {topics[row.spans.count]=topic}
            row.spans.append(span)
            total+=span.seconds
        }
        row.spanTopics=topics.isEmpty ? nil:topics
        return row.completed && row.spans.isEmpty ? nil:row
    }
}

private extension StudyLedger {
    /// The day is only the drawer. An interval in the wrong one is put where
    /// its own time belongs, for example after new time zone rules.
    mutating func repair(in calendar:Calendar) {
        guard !valid(in:calendar) else {return}
        var moved=[StudySpan]()
        for (day,spans) in other where !Self(since:since,other:[day:spans]).valid(in:calendar) {
            other[day]=nil
            moved+=spans.filter {$0.start<$0.end && $0.seconds<=25*60*60}
        }
        if !moved.isEmpty {close(moved,before:.distantFuture,calendar:calendar)}
        for (day,times) in cutoffs {
            let kept=times.filter {Self(since:since,cutoffs:[day:[$0]]).valid(in:calendar)}
            cutoffs[day]=kept.isEmpty ? nil:kept
        }
    }
}

extension PresenceDay {
    static func repaired(_ spans:[StudySpan],calendar:Calendar)->[StudySpan] {
        var kept=[StudySpan]()
        for span in spans where valid(kept+[span],calendar:calendar) {kept.append(span)}
        return kept
    }
}

/// Settings and places are small numbers and names. They can pass through a
/// plain JSON tree. Timers and history never do.
enum LayoutTree {
    private static let style=Finish.liquid.rawValue
    static func decode<T:Decodable>(_ type:T.Type,_ tree:Any)->T? {
        guard JSONSerialization.isValidJSONObject(tree),let bytes=try? JSONSerialization.data(withJSONObject:tree) else {return nil}
        return try? JSONDecoder().decode(type,from:bytes)
    }
    private static func known(_ value:Any?)->Bool {(value as? String).flatMap(Finish.init(rawValue:)) != nil}

    /// A card whose only unreadable part is how it looks.
    static func row(_ raw:Any)->Record? {
        guard var fields=raw as? [String:Any] else {return nil}
        if !known(fields["finish"]) {fields["finish"]=style}
        if (fields["accent"] as? String).flatMap(Accent.init(rawValue:))==nil {fields["accent"]=Accent.blue.rawValue}
        return decode(Record.self,fields)
    }

    static func preferences(_ raw:Any?)->Preferences? {
        guard var fields=raw as? [String:Any] else {return nil}
        if !known(fields["style"]) {fields["style"]=style}
        return decode(Preferences.self,fields)
    }

    static func board(_ raw:Any?,rows:[UUID:Record],_ parts:inout Set<LayoutPart>)->OrbitBoard? {
        guard var fields=raw as? [String:Any] else {return nil}
        if let ids=fields["favorites"] as? [Any] {
            fields["favorites"]=ids.filter {($0 as? Int).flatMap(PanelID.init(rawValue:)) != nil}
            if (fields["favorites"] as? [Any])?.count != ids.count {parts.insert(.favorite)}
        }
        if let names=fields["toolFavorites"] as? [Any] {
            fields["toolFavorites"]=names.filter {($0 as? String).flatMap(Kind.init(rawValue:)) != nil}
            if (fields["toolFavorites"] as? [Any])?.count != names.count {parts.insert(.favorite)}
        }
        if let list=fields["profiles"] as? [Any] {fields["profiles"]=list.compactMap {profile($0,rows,&parts)}}
        if let undo=fields["undo"] {fields["undo"]=profile(undo,rows,&parts)}
        if let list=fields["orphans"] as? [Any] {fields["orphans"]=places(list,rows,&parts)}
        return decode(OrbitBoard.self,fields)
    }

    private static func profile(_ raw:Any,_ rows:[UUID:Record],_ parts:inout Set<LayoutPart>)->Any? {
        guard decode(OrbitProfile.self,raw)==nil else {return raw}
        guard var fields=raw as? [String:Any] else {parts.insert(.profile);return nil}
        if let type=fields["type"] as? String,ProfileType(rawValue:type)==nil {
            parts.insert(.profile)
            fields["type"]=ProfileType.personal.rawValue
            // Its cards stay together under a name that tells it apart.
            if (fields["name"] as? String)?.isEmpty != false {fields["name"]=String(type.prefix(24))}
        }
        if let finish=fields["style"],!(finish is NSNull),!known(finish) {fields["style"]=nil;parts.insert(.style)}
        if let list=fields["placements"] as? [Any] {fields["placements"]=places(list,rows,&parts)}
        if let list=fields["stacks"] as? [Any] {
            fields["stacks"]=list.filter {decode(OrbitStack.self,$0) != nil}
            if (fields["stacks"] as? [Any])?.count != list.count {parts.insert(.place)}
        }
        if decode(OrbitProfile.self,fields)==nil {parts.insert(.profile);return nil}
        return fields
    }

    private static func places(_ list:[Any],_ rows:[UUID:Record],_ parts:inout Set<LayoutPart>)->[Any] {
        list.compactMap { raw in
            guard decode(OrbitLocation.self,raw)==nil else {return raw}
            guard var fields=raw as? [String:Any] else {parts.insert(.place);return nil}
            if !known(fields["finish"]) {fields["finish"]=style;parts.insert(.style)}
            if decode(OrbitLocation.self,fields) != nil {return fields}
            parts.insert(.place)
            // The card itself remembers where it was last.
            guard let id=(fields["id"] as? String).flatMap(UUID.init(uuidString:)),let row=rows[id],
                  let bytes=try? JSONEncoder().encode(OrbitLocation(row)) else {return nil}
            return try? JSONSerialization.jsonObject(with:bytes)
        }
    }
}
