import Foundation

/// A task whose length the person wrote, beside the free time of Nova. The
/// written length is an estimate and never a record of work.
struct GapTask:Identifiable,Equatable {
    static let limit=12
    let id:UUID
    let title:String
    /// What the record will say, the same name that Today’s Three gives.
    let topic:String
    let estimate:Int
    /// The whole task, or the first part that fits.
    let minutes:Int
    var whole:Bool {minutes==estimate}

    var time:String {
        whole ? OrbitFormat.current.minutes(estimate):orbitText("\(minutes) / \(estimate) dk","\(minutes) / \(estimate) min")
    }
    var spoken:String {
        let size=whole ? orbitText("\(estimate) dakika, tamamı sığıyor","\(estimate) minutes, all of it fits"):
            orbitText("\(estimate) dakikanın \(minutes) dakikası sığıyor","\(minutes) of \(estimate) minutes fit")
        return title+", "+size+(topic==title ? "":", "+orbitText("Konu: ","Topic: ")+topic)
    }

    /// Today’s tasks come first, then the others that are not put off. In each
    /// group the ones that can be finished lead, in the order of the person.
    static func offers(_ boards:[StudyBoard],capacity:Int,at now:Date,calendar:Calendar = .autoupdatingCurrent)->[GapTask] {
        guard capacity>=GapPlan.shortest else {return []}
        let room=min(capacity,GapPlan.longest)
        var seen=Set<UUID>(),today=[GapTask](),others=[GapTask]()
        for board in boards {
            let count=Dictionary(board.rows.map{($0.id,1)},uniquingKeysWith:+)
            let chosen=Set(board.today(now,calendar:calendar).map(\.id))
            for row in board.rows where row.finished==nil && row.start<=now && count[row.id]==1 {
                let title=StudyTopic.clean(row.title)
                guard let estimate=row.estimate,!title.isEmpty,seen.insert(row.id).inserted else {continue}
                let task=GapTask(id:row.id,title:title,topic:StudyTopic.clean(row.focusLabel),
                                 estimate:estimate,minutes:min(estimate,room))
                if chosen.contains(row.id) {today.append(task)} else {others.append(task)}
            }
        }
        let ordered=[today,others].flatMap { rows in rows.filter(\.whole)+rows.filter{!$0.whole} }
        return Array(ordered.prefix(limit))
    }
}

@MainActor extension Desktop {
    /// Only for a start that is possible now. An unread calendar offers nothing.
    func gapTasks(for card:Tile,plan:GapPlan)->[GapTask] {
        guard !card.isPreview,!isDesktopIdle,card.timer.phase == .ready,plan.canStart(GapPlan.shortest) else {return []}
        return GapTask.offers(taskCards.filter{!$0.covered}.compactMap(\.indexedStudyBoard),capacity:plan.capacity,at:plan.now)
    }

    /// Sets the topic and the time together and starts nothing. The list and the
    /// free time are read again, both may have changed since the names appeared.
    @discardableResult func chooseGapTask(_ card:Tile,_ id:UUID,at now:Date)->Bool {
        guard gapBlocker(card,at:now)==nil,
              let task=gapTasks(for:card,plan:gapPlan(for:card,at:now)).first(where:{$0.id==id}) else {return false}
        let before=card.options["gapMinutes"]
        card.options["gapMinutes"]=String(task.minutes)
        guard setGapTopic(card,task.topic) else {
            card.options["gapMinutes"]=before
            return false
        }
        return true
    }
}
