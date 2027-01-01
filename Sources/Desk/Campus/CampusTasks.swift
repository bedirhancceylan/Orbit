import SwiftUI
import EventKit

extension CampusEvent {
    // ICS identifiers already include the source and original recurrence.
    // Store an opaque reference only, never a file path or external account.
    var assignmentKey:String? {
        guard kind == .homework,!source.isEmpty,!id.isEmpty else {return nil}
        return Self.digest(source+"|"+id)
    }

    func deadlineStamp(at now:Date) -> String {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=zone
        let today=cal.isDate(start,inSameDayAs:now)
        let day=today ? orbitText("Bugün","Today"):CampusClock.format(start,"d MMM yyyy",zone:zone)
        return day+" · "+timeLabel
    }
    /// What a card can count down. A day away nobody counts minutes, and what has begun has none left.
    func minutesLeft(at now:Date) -> Int? {
        let delta=start.timeIntervalSince(now)
        return allDay || delta<=0 || delta>=86400 ? nil:Int(ceil(delta/60))
    }
}

extension CampusAgenda {
    func visibleEvents(at now:Date,live:[CampusEvent]=[]) -> [CampusEvent] {
        var events=next(at:now,live:live)
        guard enabled.contains(.homework) else {return events}
        var seen=Set(events.map(\.id))
        let past=self.events(live:live).filter {
            $0.kind == .homework && !$0.active(at:now) && seen.insert($0.id).inserted
        }.sorted { $0.start==$1.start ? $0.id<$1.id : $0.start>$1.start }
        events.append(contentsOf:past)
        return events
    }
    /// Where an entry comes from. The name of the calendar is only known while it can be read.
    func origin(of event:CampusEvent,calendar:String?=nil) -> String {
        let words:[String?]
        switch event.source {
        case "manual":words=[orbitText("Elle eklendi","Added by hand")]
        case "ek":words=[orbitText("Takvim","Calendar"),calendar]
        default:
            words=[orbitText("Takvim dosyası","Calendar file"),
                   imported[event.source].map{orbitText("Son okuma ","Last read ")+CampusClock.format($0,"d MMM",zone:.current)}]
        }
        return orbitText("Kaynak: ","Source: ")+words.compactMap(\.self).joined(separator:" · ")
    }
}

/// The entry that somebody has turned the card to. It stays in sight while the ones before it end.
struct CampusPage:Equatable {
    /// How long a deadline that has passed stays in sight, so nobody overlooks it.
    static let grace:TimeInterval=15*60
    let id:String
    let start:Date
    let turned:Date
    init(_ event:CampusEvent,at now:Date) {
        id=event.id
        start=event.start
        turned=now
    }
    /// Its place among the entries of now. When it is over or gone, the next one in time stands there. Nothing is
    /// forgotten meanwhile, so an entry whose calendar could not be read for a moment comes back to its page.
    func index(in items:[CampusEvent],at now:Date) -> Int {
        guard let place=items.firstIndex(where:{$0.id==id}) else {
            return items.firstIndex{$0.start>=start && $0.active(at:now)} ?? 0
        }
        // Homework never leaves the list. Somebody can turn to an old deadline too, and it stays as long.
        let item=items[place],deadline=item.allDay ? item.end:item.start
        return item.kind == .homework && now>=max(deadline,turned)+Self.grace ? 0:place
    }
}

extension StudyBoard {
    func task(for event:CampusEvent) -> StudyAction? {
        guard let key=event.assignmentKey else {return nil}
        return rows.first { $0.remoteID==nil && $0.assignmentKey==key }
    }

    @discardableResult mutating func addTask(from event:CampusEvent,at now:Date) -> UUID? {
        guard let key=event.assignmentKey else {return nil}
        if let existing=task(for:event) {return existing.id}
        let title=CampusEvent.safeText(event.title)
        guard !title.isEmpty else {return nil}
        let task=StudyAction(title:title,listed:today(now).count<3,assignmentKey:key)
        rows.append(task)
        return task.id
    }
}

extension Tile {
    /// Resolve only an already selected source. Never fetch or ask for access here.
    @MainActor func currentAssignment(_ key:String) -> CampusEvent? {
        guard !isPreview,panel == .calendar,mode=="upcoming" else {return nil}
        let agenda=campusAgenda
        guard !campus.badAgenda else {return nil}
        if let event=agenda.saved.lazy.map(agenda.resolved).first(where:{$0.assignmentKey==key}) {return event}
        guard agenda.calendarID != nil,campus.accessError==nil,
              CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)) else {return nil}
        return campus.live.lazy.map(agenda.resolved).first {$0.assignmentKey==key}
    }
}

extension Desktop {
    @MainActor var taskCards:[Tile] {
        current.placements.compactMap { item($0.id) }.filter {$0.panel == .three && !$0.isPreview}
    }

    @MainActor func taskCard(for event:CampusEvent) -> Tile? {
        taskCards.first { $0.readableStudyBoard?.task(for:event) != nil }
    }

    @MainActor func assignment(for row:StudyAction) -> CampusEvent? {
        guard row.remoteID==nil,let key=row.assignmentKey,!isDesktopIdle else {return nil}
        for placement in current.placements {
            if let event=item(placement.id)?.currentAssignment(key) {return event}
        }
        return nil
    }

    /// Compare the confirmation snapshot again, including the occurrence time.
    /// A moved or revoked source cannot silently change what was approved.
    @MainActor @discardableResult func createTask(from event:CampusEvent,source:Tile) -> Tile? {
        guard writable,!quitting,!isDesktopIdle,source.desktop === self,
              item(source.id) === source,current.contains(source.id),
              let key=event.assignmentKey,source.currentAssignment(key)==event else {return nil}
        if let existing=taskCard(for:event) {show(existing);return existing}
        let destination=taskCards.first
        let tile=destination ?? Tile(PanelID.three.record(style:defaultStyle))
        guard var board=tile.readableStudyBoard,board.addTask(from:event,at:.now) != nil else {return nil}
        if destination==nil {
            guard let spot=freeSpot(tile) else {noRoom();return nil}
            tile.origin=spot
        }
        tile.studyBoard=board
        guard tile.readableStudyBoard==board else {return nil}
        if destination==nil {install(tile)}
        save()
        show(tile)
        return tile
    }
}

struct CampusTaskButton:View {
    @ObservedObject var tile:Tile
    let event:CampusEvent
    /// On a card it is the main action. In a list of settings it stays a link.
    var plate=false
    @State private var confirmed:CampusEvent?
    @State private var failure=false

    var body:some View {
        if !tile.isPreview,event.assignmentKey != nil,let desk=tile.desktop {
            let label=orbitText("Görev oluştur","Create task")
            if let card=desk.taskCard(for:event) {
                if card.readableStudyBoard?.task(for:event)?.finished != nil {
                    Text(orbitText("Orbit'te tamamlandı","Completed in Orbit")).font(.caption)
                }
                Button(orbitText("Göreve git","Go to task")) {
                    if desk.taskCard(for:event) === card {desk.show(card)}
                }.modifier(Look(plate:plate,main:false))
            } else {
                Button(label) {confirmed=event}
                    .modifier(Look(plate:plate,main:true))
                    .disabled(!desk.writable || desk.isDesktopIdle)
                    .alert(label,isPresented:Binding(get:{confirmed != nil},set:{if !$0 {confirmed=nil}}),presenting:confirmed) { item in
                        Button(label) {failure=desk.createTask(from:item,source:tile)==nil}
                        Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
                    } message:{ item in
                        Text(item.title+"\n"+item.deadlineStamp(at:.now))
                    }
                    .alert(StudyIssue.changed.localizedDescription,isPresented:$failure) {
                        Button(orbitText("Tamam","OK"),role:.cancel) {}
                    }
            }
        }
    }

    private struct Look:ViewModifier {
        let plate:Bool
        let main:Bool
        func body(content:Content) -> some View {
            if plate {content.buttonStyle(PlateButton(main:main))} else {content.buttonStyle(.link)}
        }
    }
}
