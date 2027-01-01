import SwiftUI
import EventKit

struct GapLimits:Equatable {
    enum Reason { case departure, calendar, selected, previous }
    var calendar:Date?
    var departure:Date?
    var selected:Date?
    var previous:Date?
    var end:Date? { [calendar,departure,selected,previous].compactMap{$0}.min() }
    var reasons:[Reason] {
        guard let end else {return []}
        var values=[Reason]()
        if departure==end {values.append(.departure)}
        if calendar==end {values.append(.calendar)}
        if selected==end {values.append(.selected)}
        if values.isEmpty && previous==end {values.append(.previous)}
        return values
    }
}

/// Start and end are absolute instants, never screen positions or clock labels.
struct GapPlan: Equatable {
    /// How far Nova looks ahead. The band, its hours and every share of it follow from this one number.
    static let horizon:TimeInterval=4*3600
    /// From one hour under the band to the next. Five of them stand there.
    static let mark=horizon/4
    static let lead:TimeInterval=120
    static let shortest=5
    static let longest=150
    enum Source {case free,agenda,loading,unavailable}
    let now:Date
    let origin:Date
    let source:Source
    let busy:[DateInterval]
    let slot:DateInterval?
    let limits:GapLimits
    let sourceIDs:[UUID]
    let selection:GapDeparture?
    let blocked:Bool
    let signature:[DateInterval]

    init(at now:Date,events:[CampusEvent],source:Source = .agenda,departure:Date?=nil,
         explicitEnd:Date?=nil,previous:Date?=nil,origin:Date?=nil,
         sourceIDs:[UUID]=[],selection:GapDeparture?=nil) {
        self.now=now
        self.source=source
        self.sourceIDs=sourceIDs
        self.selection=selection
        self.origin=origin ?? now
        let until=now+Self.horizon
        var boundaries=GapLimits(departure:departure,selected:explicitEnd,previous:previous)
        guard source == .agenda || source == .free else {
            busy=[];slot=nil;limits=boundaries;blocked=true;signature=[]
            return
        }
        let rows=events.compactMap { event -> DateInterval? in
            guard event.blocksFocus,
                  event.start.timeIntervalSinceReferenceDate.isFinite,
                  event.end.timeIntervalSinceReferenceDate.isFinite else {return nil}
            let end=event.end>event.start ? event.end:event.start+60
            guard end>(origin ?? now),event.start<until+Self.lead else {return nil}
            return .init(start:event.start,end:end)
        }.sorted{$0.start==$1.start ? $0.end<$1.end : $0.start<$1.start}
        signature=rows
        var merged=[DateInterval]()
        for row in rows {
            let clipped=DateInterval(start:max(row.start,origin ?? now),end:min(row.end,until+Self.lead))
            if let last=merged.last,clipped.start<=last.end {
                merged[merged.count-1]=DateInterval(start:last.start,end:max(last.end,clipped.end))
            } else { merged.append(clipped) }
        }
        busy=merged
        let current=merged.first{$0.end>now}
        blocked=current.map{$0.start<=now} ?? false
        let external=min(until,boundaries.end ?? until)
        boundaries.calendar=current.map{$0.start-Self.lead}
        limits=boundaries
        var cursor=now,first:DateInterval?
        for range in merged where range.end>now {
            let end=min(external,range.start-Self.lead)
            if end.timeIntervalSince(cursor)>=Double(Self.shortest*60) {
                first=DateInterval(start:cursor,end:end)
                break
            }
            cursor=max(cursor,range.end)
        }
        if first==nil && external.timeIntervalSince(cursor)>=Double(Self.shortest*60) {
            first=DateInterval(start:cursor,end:external)
        }
        slot=first
    }

    /// The chosen shuttle has not left yet, but it can no longer be reached.
    var missed:Date? {source == .unavailable && limits.departure==nil ? selection?.departure:nil}
    var fullMinutes:Int {max(0,Int((slot?.duration ?? 0)/60))}
    var capacity:Int {min(Self.longest,fullMinutes)}
    var needsNowLabel:Bool {
        guard let slot else {return false}
        let a=floor(slot.start.timeIntervalSinceReferenceDate/60)
        let b=floor(slot.end.timeIntervalSinceReferenceDate/60)
        return Int(b-a) != fullMinutes
    }
    func minutes(_ preferred:Int)->Int {min(capacity,max(Self.shortest,preferred))}
    func canStart(_ duration:Int)->Bool {
        slot?.start==now && (Self.shortest...Self.longest).contains(duration) && duration<=capacity
    }
    var availableSeconds:TimeInterval {
        guard !blocked else {return 0}
        return max(0,min(Double(Self.longest*60),limits.end?.timeIntervalSince(now) ?? Self.horizon))
    }
    enum Resume:Equatable {case all, shorter(Int), unavailable}
    func resume(_ seconds:TimeInterval)->Resume {
        guard seconds.isFinite,seconds>0 else {return .unavailable}
        if seconds<=availableSeconds {return .all}
        let minutes=Int(availableSeconds/60)
        return minutes>=Self.shortest ? .shorter(minutes):.unavailable
    }
    func fraction(_ date:Date)->Double {min(1,max(0,date.timeIntervalSince(origin)/Self.horizon))}
}

extension Desktop {
    func gapSources(for card:Tile)->[Tile] {
        guard card.options["gapLocalOnly"] != "1",card.options["gapManualOnly"] != "1",
              card.options["gapDepartureOnly"] != "1" else {return [card]}
        return [card]+current.placements.compactMap { row in
            guard let source=item(row.id),source.panel == .calendar,source.mode=="upcoming",
                  !source.isPreview else {return nil}
            return source
        }
    }

    func gapShuttles() -> [Tile] {
        current.placements.compactMap { row in
            guard let source=item(row.id),source.panel == .shuttle,!source.isPreview else {return nil}
            return source
        }
    }

    /// The oldest calendar copy that the free time of this card relies on.
    @MainActor func gapCopy(for card:Tile,at now:Date) -> (card:Tile,copy:CampusCopy)? {
        let picked=card.gapRun == nil ? card.gapDeparture:card.gapRun?.departure
        guard card.options["gapManualOnly"] != "1",card.options["gapDepartureOnly"] != "1" || picked == nil,
              card.gapRun?.withoutPlan != true else {return nil}
        return gapSources(for:card).compactMap { source -> (card:Tile,copy:CampusCopy)? in
            guard let copy=source.campusAgenda.doubtful([],at:now,failed:source.campus.failedCopy) else {return nil}
            return (source,copy)
        }.min{$0.copy.read<$1.copy.read}
    }

    @MainActor func gapPlan(for card:Tile,at now:Date,origin:Date?=nil,usePrevious:Bool=true) -> GapPlan {
        let run=card.gapRun
        if run?.withoutPlan==true {return GapPlan(at:now,events:[],source:.free,origin:origin)}
        let picked=run == nil ? card.gapDeparture:run?.departure
        let source=picked.flatMap { choice in gapShuttles().first{$0.id==choice.card} }
        let verified=source.flatMap { picked?.checked(in:$0.campusPlan,at:now) }
        let previous=usePrevious ? run?.safeEnd:nil
        let manual=card.options["gapManualOnly"]=="1"
        let departureOnly=card.options["gapDepartureOnly"]=="1" && picked != nil
        let sources=gapSources(for:card)
        var events=[CampusEvent](),linked=false
        func make(_ type:GapPlan.Source) -> GapPlan {
            GapPlan(at:now,events:events,source:type,departure:verified?.leave,
                    previous:previous,origin:origin,sourceIDs:sources.map(\.id),selection:verified)
        }
        if picked != nil && verified==nil && run==nil {return make(.unavailable)}
        // A choice that has slipped away is named, but its leave time no longer counts.
        // A session that runs already keeps its plan.
        if run==nil,let verified,source?.campusPlan.reaches(verified.departure,at:now)==false {
            return GapPlan(at:now,events:[],source:.unavailable,origin:origin,
                           sourceIDs:sources.map(\.id),selection:verified)
        }
        if departureOnly {return make(verified==nil ? .unavailable:.free)}
        for tile in sources {
            let agenda=tile.campusAgenda,session=tile.campus
            if session.badAgenda {return make(.unavailable)}
            if manual {
                events+=agenda.localBusyTimes
                continue
            }
            if session.importBusy {return make(.loading)}
            if session.accessError != nil || session.importFailed {return make(.unavailable)}
            var live=[CampusEvent]()
            if let key=agenda.calendarID {
                guard CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)),
                      !session.partialCalendar,!CampusSession.isPartial(count:session.live.count) else {return make(.unavailable)}
                guard session.hasGapReading(key,at:now) else {return make(.loading)}
                linked=true
                live=session.live
            }
            events+=agenda.events(live:live).filter {agenda.enabled.contains($0.kind) && max($0.end,$0.start+60)>(origin ?? now)}
        }
        return make(linked || !events.isEmpty ? .agenda:.free)
    }
}


private struct GapSourceObserver:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:CampusSession
    let visible:Bool
    let changed:()->Void
    var body:some View {
        let key = visible ? tile.campusAgenda.calendarID:nil
        Color.clear.frame(width:0,height:0)
            .onReceive(tile.$options.map{$0["campusAgenda"]}.removeDuplicates().dropFirst()) {_ in if visible {changed()}}
            .onReceive(session.objectWillChange) {_ in if visible {changed()}}
            .task(id:key) {
                guard key != nil else{return}
                while !Task.isCancelled {
                    session.refresh(tile,force:true)
                    do {try await Task.sleep(for:.seconds(120))} catch{return}
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)){_ in
                if key != nil {session.refresh(tile,force:true)}
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in
                if key != nil {session.refresh(tile,force:true)}
                if visible {changed()}
            }
            .onReceive(NotificationCenter.default.orbitVisits){_ in
                if key != nil {session.refresh(tile)}
                if visible {changed()}
            }
    }
}

struct InkGap:View {
    @ObservedObject var tile:Tile
    @ObservedObject var desk:Desktop
    let visible:Bool
    @State private var now:Date
    @State private var reference:Date

    init(tile:Tile,desk:Desktop,visible:Bool) {
        self.tile=tile
        self.desk=desk
        self.visible=visible
        let date=desk.focus.now()
        _now=State(initialValue:date)
        _reference=State(initialValue:date)
    }

    private var live:Bool {visible && !desk.isDesktopIdle && !desk.preferences.hidden}
    private func refresh() {
        let date=desk.focus.now()
        now=date
        if tile.timer.phase == .ready {reference=date}
        if live {desk.refreshGapDeparture(tile,at:date)}
    }
    private func deferRefresh() {
        DispatchQueue.main.async {if live {refresh()}}
    }
    private var origin:Date {
        if tile.timer.phase == .ready {return now}
        let finished=tile.timer.phase == .finished || tile.timer.ringing
        let anchor=finished ? desk.focus.gapEntry(tile)?.spans.last?.end ?? now:now
        if let run=tile.gapRun {return run.origin(at:anchor,fallback:reference)}
        let start=min(anchor,desk.focus.gapEntry(tile)?.spans.first?.start ?? reference)
        return start+floor(anchor.timeIntervalSince(start)/GapPlan.horizon)*GapPlan.horizon
    }

    var body:some View {
        let sources=desk.gapSources(for:tile)
        let shuttles=desk.gapShuttles()
        let calendarActive=live && tile.options["gapManualOnly"] != "1" &&
            tile.options["gapDepartureOnly"] != "1" && tile.gapRun?.withoutPlan != true
        let plan=desk.gapPlan(for:tile,at:now,origin:origin)
        let minutes=plan.minutes(Int(tile.options["gapMinutes"] ?? "") ?? 25)
        InkGapFace(tile:tile,desk:desk,plan:plan,now:now,minutes:minutes,reference:reference,
                   visible:live,refresh:refresh)
            .background {
                // Clock options and a plain countdown need not publish a focus
                // entry. React to starts, pauses, resets and skips immediately.
                if live {
                    ForEach(desk.items.filter { $0.id != tile.id && !$0.isPreview && $0.kind.isSessionCounter }) { source in
                        Color.clear.frame(width:0,height:0)
                            .onReceive(source.objectWillChange) { _ in deferRefresh() }
                    }
                }
                ForEach(sources) {source in
                    GapSourceObserver(tile:source,session:source.campus,visible:calendarActive,changed:deferRefresh)
                }
                ForEach(shuttles) {source in
                    Color.clear.frame(width:0,height:0)
                        .onReceive(source.$options.map{$0["campusPlan"]}.removeDuplicates().dropFirst()) {_ in
                            if live {deferRefresh()}
                        }
                }
            }
            .onChange(of:shuttles.map(\.id)) {_,_ in if live {refresh()}}
            .onChange(of:tile.timer.phase) {_,_ in refresh()}
            .onReceive(desk.focus.objectWillChange) {_ in if live {deferRefresh()}}
            .task(id:live) {
                guard live else {return}
                while !Task.isCancelled {
                    refresh()
                    do {try await Task.sleep(for:.seconds(1))} catch {return}
                }
            }
    }
}
