import Foundation

enum StudyIssue: Error, LocalizedError {
    case denied, changed, failed
    var errorDescription: String? {
        switch self {
        case .denied: return orbitText("Anımsatıcılara erişim yok.", "Reminders access is unavailable.")
        case .changed: return orbitText("Görev değişti. Yenileyip tekrar dene.", "The task changed. Refresh and try again.")
        case .failed: return orbitText("Değişiklik kaydedilemedi.", "Could not save the change.")
        }
    }
}

struct StudyAction: Identifiable, Equatable, Codable {
    var id = UUID()
    var title: String
    var course = ""
    var listed = true
    var start: Date = .distantPast
    var finished: Date?
    var remoteID: String?
    var assignmentKey:String?
    /// Written by the person. Without it the key is missing from the file, and
    /// an older Orbit that meets the key passes over it.
    var minutes:Int?

    static let estimates=5...1440
    /// A linked reminder belongs to another app and gets no estimate here.
    var estimate:Int? {
        guard remoteID==nil,let minutes,Self.estimates.contains(minutes) else {return nil}
        return minutes
    }
    /// The lengths of the menu. One that is already written stays in it.
    static func lengths(with own:Int?)->[Int] {
        Set([5,10,15,20,25,30,40,45,50,60,75,90,120,150,180,240]+(own.map{[$0]} ?? [])).sorted()
    }
}

struct StudyBoard: Codable, Equatable {
    var rows: [StudyAction] = []
    func today(_ now:Date, calendar:Calendar = .autoupdatingCurrent) -> [StudyAction] {
        let day = calendar.startOfDay(for:now)
        return Array(rows.filter { row in
            row.listed && row.start <= now && (row.finished.map { $0 >= day && calendar.isDate($0,inSameDayAs:now) } ?? true)
        }.prefix(3))
    }
    mutating func add(_ title:String,course:String,now:Date,remoteID:String? = nil,minutes:Int? = nil) {
        let clean = String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(200))
        if let remoteID {
            guard !remoteID.isEmpty, !rows.contains(where:{ $0.remoteID == remoteID }) else { return }
        } else if clean.isEmpty { return }
        // External names never enter the archive or search index.
        rows.append(StudyAction(title:remoteID == nil ? clean : "",course:String(course.prefix(40)),
                                listed:today(now).count < 3, remoteID:remoteID))
        setEstimate(rows[rows.count-1].id,minutes)
    }
    /// Nothing means that the person has no estimate. No other value replaces it.
    mutating func setEstimate(_ id:UUID,_ minutes:Int?) {
        guard minutes.map(StudyAction.estimates.contains) ?? true,
              let index=rows.firstIndex(where:{$0.id==id && $0.remoteID==nil && $0.finished==nil}) else {return}
        rows[index].minutes=minutes
    }
    @discardableResult mutating func select(_ id:UUID, now:Date) -> Bool {
        guard let index = rows.firstIndex(where:{$0.id==id}) else { return false }
        if today(now).contains(where:{$0.id == id}) {
            rows[index].listed = false
        } else {
            guard today(now).count < 3 else { return false }
            rows[index].start = .distantPast
            rows[index].listed = true
            let item = rows.remove(at:index)
            rows.insert(item,at:0)
        }
        return true
    }
    struct Replacement:Identifiable,Equatable {
        let candidate:StudyAction
        let current:[StudyAction]
        let day:Date
        var id:UUID {candidate.id}
    }

    func replacement(for id:UUID,now:Date,calendar:Calendar = .autoupdatingCurrent) -> Replacement? {
        let current=today(now,calendar:calendar)
        guard current.count==3,Set(current.map(\.id)).count==3,
              !current.contains(where:{$0.id==id}),let candidate=rows.first(where:{$0.id==id}),
              candidate.finished==nil else {return nil}
        // Reject damaged or reused identifiers rather than guessing by title.
        let keys=Set(current.map(\.id)+[id])
        guard rows.filter({keys.contains($0.id)}).count==4 else {return nil}
        return Replacement(candidate:candidate,current:current,day:calendar.startOfDay(for:now))
    }

    @discardableResult mutating func replace(_ old:UUID,with choice:Replacement,now:Date,
                                             calendar:Calendar = .autoupdatingCurrent) -> Bool {
        guard replacement(for:choice.id,now:now,calendar:calendar)==choice,
              choice.current.contains(where:{$0.id==old}),
              let from=rows.firstIndex(where:{$0.id==choice.id}),
              let to=rows.firstIndex(where:{$0.id==old}) else {return false}
        rows[to].listed=false
        rows[from].start = .distantPast
        rows[from].listed=true
        rows.swapAt(from,to)
        return true
    }


    mutating func move(_ id:UUID, by delta:Int, now:Date) {
        let active = today(now)
        guard delta == 1 || delta == -1, let position = active.firstIndex(where:{$0.id == id}),
              active.indices.contains(position+delta), let source = rows.firstIndex(where:{$0.id==id}),
              let target = rows.firstIndex(where:{$0.id == active[position+delta].id}) else { return }
        rows.swapAt(source,target)
    }
    mutating func snooze(_ id:UUID, now:Date, calendar:Calendar = .autoupdatingCurrent) {
        guard let index = rows.firstIndex(where:{$0.id==id && $0.finished == nil}),
              let end = calendar.dateInterval(of:.day,for:now)?.end else { return }
        rows[index].start = end
        rows[index].listed = true
    }
    /// Only commit local state when a linked reminder accepted the versioned change.
    mutating func setDone(_ id:UUID, done:Bool, now:Date, submit:(String,Bool) throws -> Void) throws {
        guard let index = rows.firstIndex(where:{$0.id==id}), (rows[index].finished != nil) != done else { return }
        if let key = rows[index].remoteID { try submit(key,done) }
        if done { rows[index].finished = now } else { reopen(index, now:now) }
    }
    /// An older task comes back to the other tasks while three are chosen for today.
    /// It must not push one of them off the card.
    mutating func reopen(_ index:Int, now:Date) {
        let active = today(now)
        if active.count == 3 && !active.contains(where:{$0.id == rows[index].id}) { rows[index].listed = false }
        rows[index].finished = nil
    }
    // Sample identities stay stable across redraws and language switches.
    private static let samples = [
        (StudyAction(title:"",course:"CS306",finished:.now), "İndeks sorularını çöz", "Solve the index exercises"),
        (StudyAction(title:"",course:"CS306"), "CC & TM notlarını bitir", "Finish the CC & TM notes"),
        (StudyAction(title:"",course:"CS310"), "Proje özetini hazırla", "Draft the project summary")
    ]
    static var example:Self {
        StudyBoard(rows:samples.map { sample,tr,en in
            var row=sample
            row.title=orbitText(tr,en)
            return row
        })
    }
}

extension Tile {
    // A missing list is editable. A list that failed to decode must survive intact.
    var readableStudyBoard: StudyBoard? {
        guard options["studyTasks"] != nil else { return StudyBoard() }
        return personalData(StudyBoard.self,"studyTasks")
    }
    var studyBoard: StudyBoard {
        get { readableStudyBoard ?? StudyBoard() }
        set { savePersonalData(newValue,"studyTasks") }
    }
    var courseSearchTerms:String {
        studyBoard.rows.lazy.filter { $0.remoteID == nil }.map(\.course).joined(separator:" ")
    }
}
