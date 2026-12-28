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
}

struct StudyBoard: Codable, Equatable {
    var rows: [StudyAction] = []
    func today(_ now:Date, calendar:Calendar = .autoupdatingCurrent) -> [StudyAction] {
        let day = calendar.startOfDay(for:now)
        return Array(rows.filter { row in
            row.listed && row.start <= now && (row.finished.map { $0 >= day && calendar.isDate($0,inSameDayAs:now) } ?? true)
        }.prefix(3))
    }
    mutating func add(_ title:String,course:String,now:Date,remoteID:String? = nil) {
        let clean = String(title.trimmingCharacters(in:.whitespacesAndNewlines).prefix(200))
        if let remoteID {
            guard !remoteID.isEmpty, !rows.contains(where:{ $0.remoteID == remoteID }) else { return }
        } else if clean.isEmpty { return }
        // External names never enter the archive or search index.
        rows.append(StudyAction(title:remoteID == nil ? clean : "",course:String(course.prefix(40)),
                                listed:today(now).count < 3, remoteID:remoteID))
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
        rows[index].finished = done ? now : nil
    }
    static let example = StudyBoard(rows:[
        StudyAction(title:orbitText("İndeks sorularını çöz", "Solve the index exercises"),course:"CS306",finished:.now),
        StudyAction(title:orbitText("CC & TM notlarını bitir", "Finish the CC & TM notes"),course:"CS306"),
        StudyAction(title:orbitText("Proje özetini hazırla", "Draft the project summary"),course:"CS310")
    ])
}

extension Tile {
    var studyBoard: StudyBoard {
        get { personalData(StudyBoard.self,"studyTasks") ?? StudyBoard() }
        set { savePersonalData(newValue,"studyTasks") }
    }
    var courseSearchTerms:String {
        studyBoard.rows.lazy.filter { $0.remoteID == nil }.map(\.course).joined(separator:" ")
    }
}
