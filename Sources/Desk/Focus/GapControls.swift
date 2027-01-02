import Foundation

struct GapEndRequest:Equatable {
    let token=UUID()
    let id:UUID
    let wasRunning:Bool
    let elapsed:TimeInterval
    let remaining:TimeInterval
    let plan:GapPlan
}

/// All mutations go through the existing FocusStore. This type owns no clock,
/// alarm, layout file or RunLoop source of its own.
@MainActor extension Desktop {
    private func ownsGap(_ tile:Tile) -> Bool {
        !quitting && writable && !isDesktopIdle && !tile.isPreview && tile.inkDesign == .gap &&
        tile.desktop === self && item(tile.id) === tile && current.contains(tile.id)
    }

    private func publishGap() {
        // An unattached Desktop model has no display link or background services.
        if hasStarted {tick();save()}
    }

    func gapBlocker(_ tile:Tile,at now:Date?=nil) -> GapConflict? {
        guard !tile.isPreview else {return nil}
        return runningCounter(excluding:tile.id,at:now)
    }

    func gapConflict(_ tile:Tile) -> Bool {gapBlocker(tile) != nil}

    func gapDestination(from tile:Tile,matching blocker:GapConflict) -> Tile? {
        guard ownsGap(tile),tile.timer.phase == .ready || tile.timer.paused,
              focus.gapDecisions[tile.id]==nil,gapBlocker(tile)?.matches(blocker)==true,
              let target=item(blocker.card),target.desktop === self else {return nil}
        return target
    }

    @discardableResult func pauseFromGap(_ tile:Tile, matching blocker:GapConflict) -> Bool {
        guard let target=gapDestination(from:tile,matching:blocker) else {return false}
        return suspend(target)
    }

    /// Any card can stop the running counter. A tap that arrives after the
    /// counter changed does nothing.
    @discardableResult func pauseCounter(matching active:GapConflict)->Bool {
        guard writable,!quitting,!isDesktopIdle,runningCounter()?.matches(active)==true,
              let target=item(active.card),!target.isPreview else {return false}
        return suspend(target)
    }

    private func suspend(_ target:Tile)->Bool {
        if target.inkDesign == .gap, current.contains(target.id) {return pauseGap(target)}
        if target.kind.isTimer {
            guard focus.pauseCounter(target) else {return false}
            if var run=target.gapRun {
                run.pausedAt=focus.now()
                target.gapRun=run
            }
        } else {
            guard ClockRun(target.options).running,target.toggleClockRun() else {return false}
        }
        publishGap()
        return true
    }

    @discardableResult func startGap(_ tile:Tile,minutes:Int,at now:Date = .now,expected:GapPlan?=nil) -> Bool {
        guard ownsGap(tile),saveIssue==nil,!retryingSave,tile.timer.phase == .ready,
              !gapConflict(tile) else {return false}
        let plan=gapPlan(for:tile,at:now)
        guard plan.canStart(minutes) else {return false}
        if let expected {
            guard expected.canStart(minutes),expected.sourceIDs==plan.sourceIDs,
                  expected.selection==plan.selection,expected.source==plan.source,
                  expected.limits.end==plan.limits.end else {return false}
        }
        guard tile.gapDeparture==plan.selection else {return false}
        let topic=tile.gapTopic(at:now)
        tile.rememberGapTopic(topic,at:now)
        // A topic that was forgotten leaves no trace. A name that says nothing
        // about the work, like the old name of this card, stays as it was.
        let quiet=tile.label.isEmpty || StudyTopic.named(tile.label) != nil ? InkDesign.gap.name:tile.label
        focus.start(tile:tile,label:topic ?? quiet,minutes:minutes)
        guard tile.timer.running,let id=tile.timer.runID else {return false}
        tile.gapRun=GapRun(widget:tile.id,id:id,started:focus.gapEntry(tile)?.started ?? now,
                           target:Double(minutes*60),originalLeave:plan.selection?.leave,
                           departure:plan.selection,safeEnd:plan.limits.end)
        publishGap()
        return true
    }

    private func runForGap(_ tile:Tile) -> GapRun? {
        guard let id=tile.timer.runID else {return nil}
        if let run=tile.gapRun {return run}
        // Legacy rows may have no trustworthy start. Do not manufacture it
        // by subtracting the nominal duration from a wall-clock deadline.
        let entry=focus.gapEntry(tile)
        let known=entry?.spans.first?.start
        return GapRun(widget:tile.id,id:id,started:known,target:Double(tile.timer.activeDuration),
                      originalLeave:nil,departure:nil,unknownGoal:true)
    }

    @discardableResult func pauseGap(_ tile:Tile) -> Bool {
        guard ownsGap(tile),focus.pauseGapTimer(tile),var run=runForGap(tile) else {return false}
        run.pausedAt=focus.now()
        let end=gapPlan(for:tile,at:focus.now()).limits.end
        run.safeEnd=end
        tile.gapRun=run
        publishGap()
        return true
    }

    /// Refresh a selected occurrence without falling forward to the next bus.
    /// A lost link never shortens, moves, completes or relabels a live run.
    @discardableResult func refreshGapDeparture(_ tile:Tile,at now:Date) -> Bool {
        guard ownsGap(tile),tile.timer.running || tile.timer.paused,
              var run=tile.gapRun,let choice=run.departure else {return false}
        let source=gapShuttles().first{$0.id==choice.card}
        let latest=source.flatMap{choice.checked(in:$0.campusPlan,at:now)}
        guard latest != choice else {return false}
        run.departure=latest
        if latest==nil {
            run.departureLost=true
            run.needsReview=true
            tile.gapDeparture=nil
            tile.options["gapDepartureOnly"]=nil
        }
        if let source,source.campusPlan.alarm==choice.leave {
            source.campus.cancelAlert(source)
            source.campusPlan.alarm=nil
        }
        tile.gapRun=run
        return true
    }

    func needsGapReview(_ tile:Tile,at now:Date) -> Bool {
        guard let run=tile.gapRun else {return tile.options["interrupted"]=="1"}
        if run.needsReview || tile.options["interrupted"]=="1" {return true}
        if let end=run.safeEnd,end<=now {return true}
        // This is about how long somebody was away and not about how far the band reaches. After the same time the
        // topic is forgotten too.
        return run.pausedAt.map{now.timeIntervalSince($0)>=Tile.gapTopicRest} ?? false
    }

    /// The explicit check does not start work. A second user decision is required.
    @discardableResult func reassessGap(_ tile:Tile,at now:Date = .now) -> Bool {
        guard ownsGap(tile),tile.timer.paused,focus.gapDecisions[tile.id]==nil else {return false}
        refreshGapDeparture(tile,at:now)
        guard var run=runForGap(tile) else {return false}
        let plan=gapPlan(for:tile,at:now,usePrevious:false)
        guard plan.source != .loading && plan.source != .unavailable else {return false}
        run.safeEnd=plan.limits.end
        run.needsReview=false
        run.pausedAt=now
        tile.options["interrupted"]=nil
        tile.gapRun=run
        return true
    }

    @discardableResult func resumeGap(_ tile:Tile,acceptingMinutes:Int?=nil,at now:Date = .now) -> Bool {
        guard ownsGap(tile),saveIssue==nil,!retryingSave,!gapConflict(tile),tile.timer.paused,
              focus.gapDecisions[tile.id]==nil,!needsGapReview(tile,at:now) else {return false}
        if refreshGapDeparture(tile,at:now) {return false}
        let plan=gapPlan(for:tile,at:now)
        let remaining=tile.timer.remaining(at:now)
        switch plan.resume(remaining) {
        case .all:
            guard acceptingMinutes==nil else {return false}
            return continueGap(tile,seconds:remaining,limit:plan.limits.end)
        case .shorter(let minutes):
            guard acceptingMinutes==minutes else {return false}
            return continueGap(tile,seconds:Double(minutes*60),limit:plan.limits.end)
        case .unavailable:return false
        }
    }

    @discardableResult func resumeGapWithoutPlan(_ tile:Tile) -> Bool {
        guard ownsGap(tile),saveIssue==nil,!retryingSave,!gapConflict(tile),tile.timer.paused,
              focus.gapDecisions[tile.id]==nil else {return false}
        return continueGap(tile,seconds:tile.timer.remaining(at:focus.now()),limit:nil,withoutPlan:true)
    }

    private func continueGap(_ tile:Tile,seconds:TimeInterval,limit:Date?,withoutPlan:Bool=false) -> Bool {
        guard var run=runForGap(tile) else {return false}
        let old=tile.timer.remaining(at:focus.now())
        guard focus.resumeGapTimer(tile,remaining:seconds) else {return false}
        run.target=max(0.001,run.target-(old-seconds))
        run.pausedAt=nil
        run.needsReview=false
        run.safeEnd=limit
        if withoutPlan {
            run.departure=nil
            run.withoutPlan=true
            tile.gapDeparture=nil
            tile.options["gapDepartureOnly"]=nil
        }
        tile.gapRun=run
        publishGap()
        return true
    }

    func beginEndingGap(_ tile:Tile) -> GapEndRequest? {
        guard ownsGap(tile),let id=tile.timer.runID,tile.timer.running || tile.timer.paused else {return nil}
        let asked=focus.gapDecisions[tile.id].flatMap {$0.id==id ? $0:nil}
        // A correction in the history changes what the open question would save. Then it is asked again.
        if let asked,asked.elapsed==(focus.gapEntry(tile)?.seconds ?? 0) {return asked}
        let running=tile.timer.running
        // Reconcile the deadline before pausing. Natural completion wins a tie.
        if running && !pauseGap(tile) {return nil}
        let date=focus.now()
        let request=GapEndRequest(id:id,wasRunning:running || asked?.wasRunning==true,elapsed:focus.gapEntry(tile)?.seconds ?? 0,
                                  remaining:tile.timer.remaining(at:date),plan:gapPlan(for:tile,at:date))
        focus.gapDecisions[tile.id]=request
        return request
    }

    private func takeDecision(_ tile:Tile,_ request:GapEndRequest) -> Bool {
        guard ownsGap(tile),tile.timer.paused,tile.timer.runID==request.id,
              focus.gapDecisions[tile.id]?.token==request.token else {return false}
        focus.gapDecisions[tile.id]=nil
        return true
    }

    @discardableResult func cancelEndGap(_ tile:Tile,request:GapEndRequest) -> Bool {
        guard takeDecision(tile,request) else {return false}
        guard request.wasRunning else {return true}
        let now=focus.now()
        refreshGapDeparture(tile,at:now)
        let plan=gapPlan(for:tile,at:now)
        let same=plan.sourceIDs==request.plan.sourceIDs && plan.source==request.plan.source &&
            plan.signature==request.plan.signature && plan.selection==request.plan.selection &&
            plan.limits.end==request.plan.limits.end && tile.timer.remaining(at:now)==request.remaining
        if same && plan.resume(request.remaining) == .all && resumeGap(tile,at:now) {return true}
        if var run=runForGap(tile) {run.needsReview=true;tile.gapRun=run}
        return false
    }

    @discardableResult func confirmEndGap(_ tile:Tile,request:GapEndRequest) -> Bool {
        guard request.elapsed.isFinite,request.elapsed>=0,
              (focus.gapEntry(tile)?.seconds ?? 0)==request.elapsed,
              takeDecision(tile,request) else {return false}
        if request.elapsed==0 {
            // Reset also drops the unfinished, empty archive row.
            tile.reset()
            tile.gapRun=nil
        } else {
            var run=runForGap(tile)
            run?.stoppedEarly=true
            tile.gapRun=run
            focus.finishInk(tile)
        }
        publishGap()
        return true
    }

    @discardableResult func resetGap(_ tile:Tile) -> Bool {
        guard ownsGap(tile),saveIssue==nil,!retryingSave,tile.timer.phase == .finished else {return false}
        // The next session often continues the same subject. The label itself is
        // emptied, an older Orbit would give it to every later session.
        tile.keepGapTopic(of:focus.gapEntry(tile),at:focus.now())
        if StudyTopic.named(tile.label) != nil {tile.label=""}
        tile.reset()
        tile.gapRun=nil
        tile.gapDeparture=nil
        tile.options["gapDepartureOnly"]=nil
        publishGap()
        return true
    }
}
