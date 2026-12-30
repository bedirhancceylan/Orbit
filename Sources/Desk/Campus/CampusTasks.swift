import SwiftUI

extension CampusEvent {
    func deadlineStamp(at now:Date) -> String {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=zone
        let today=cal.isDate(start,inSameDayAs:now)
        let day=today ? orbitText("Bugün","Today"):CampusClock.format(start,"d MMM yyyy",zone:zone)
        return day+" · "+timeLabel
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
}
