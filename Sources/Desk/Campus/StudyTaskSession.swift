import SwiftUI
import Engine

extension Desktop {
    /// An explicitly linked timer is identified by its source card and row.
    /// A name, a copied card or an orphaned legacy link is not a match.
    func linkedStudyTimer(for tile:Tile)->Tile? {
        guard !isDesktopIdle,!tile.isPreview,tile.panel == .three,item(tile.id)===tile,
              let records=tile.readableStudyBoard?.rows else{return nil}
        return timed.values.first {timer in
            guard timer.isStudyMode,!timer.studyBreak,timer.inkDesign != .gap,!timer.isPreview,
                  timer.timer.phase != .ready,timer.timer.runID != nil,
                  timer.options["inkTaskCardID"]==tile.id.uuidString,
                  let text=timer.options["inkTaskID"],let id=UUID(uuidString:text) else{return false}
            let rows=records.filter{$0.id==id}
            return rows.count==1 && rows[0].remoteID==nil && rows[0].finished==nil
        }
    }
    func validTask(_ row:StudyAction,on source:Tile)->Bool {
        guard !isDesktopIdle,!source.isPreview,item(source.id)===source,source.panel == .three,
              current.contains(source.id),let board=source.readableStudyBoard else{return false}
        let matches=board.rows.filter{$0.id==row.id}
        return matches.count==1 && matches.first==row && row.finished==nil
    }
}

/// A task borrows the pair of durations from the focus card. The selectable
/// rows come from the saved pair, never from the current selection.
struct TaskStudyPlan:Hashable {
    let work:Int
    let rest:Int
    static let standard=TaskStudyPlan(work:1500,rest:300)
    static let presets=[standard,TaskStudyPlan(work:3000,rest:600),TaskStudyPlan(work:5400,rest:900)]
    var valid:Bool {(1...DurationText.limit).contains(work) && (1...DurationText.limit).contains(rest)}
    var choices:[Self] {[self]+Self.presets.filter{$0 != self}}

    static func resolve(_ minutes:Int?,saved:Self)->Self? {
        guard let minutes else{return saved}
        guard (1...1440).contains(minutes) else{return nil}
        return presets.first{$0.work==minutes*60} ?? (saved.work==minutes*60 ? saved:nil)
    }

    static func duration(_ seconds:Int)->String {
        if seconds%60==0 {return OrbitFormat.current.minutes(seconds/60)}
        return DurationText.display(seconds)
    }
}

extension Tile {
    var savedTaskPlan:TaskStudyPlan? {
        guard let work=Int(options["studyWork"] ?? ""),let rest=Int(options["studyRest"] ?? "") else{return nil}
        let plan=TaskStudyPlan(work:work,rest:rest)
        return plan.valid ? plan:nil
    }

    // Persist only the temporary pair with the current run so pause and
    // restore keep its break. Neither value replaces a saved preference.
    var taskPlanOverride:TaskStudyPlan? {
        get {
            guard let raw=options["inkTaskPlan"] else{return nil}
            let parts=raw.split(separator:",",omittingEmptySubsequences:false)
            guard parts.count==2,let work=Int(parts[0]),let rest=Int(parts[1]) else{return nil}
            let plan=TaskStudyPlan(work:work,rest:rest)
            return plan.valid ? plan:nil
        }
        set {options["inkTaskPlan"]=newValue.map{"\($0.work),\($0.rest)"}}
    }
}

struct StudyTaskSession:View {
    @ObservedObject var tile:Tile
    let row:StudyAction
    @State private var saved:TaskStudyPlan
    @State private var selection:TaskStudyPlan
    @State private var timerID:UUID?
    @State private var problem:String?
    @Environment(\.dismiss) private var dismiss
    init(tile:Tile,row:StudyAction,minutes:Int?=nil) {
        self.tile=tile
        self.row=row
        let timer=tile.desktop?.studyCard
        let original=timer?.savedTaskPlan ?? .standard
        _timerID=State(initialValue:timer?.id)
        _saved=State(initialValue:original)
        _selection=State(initialValue:TaskStudyPlan.resolve(minutes,saved:original) ?? original)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text(orbitText("Bu işle çalış","Focus on this")).font(ShellStyle.section)
            Text(tile.studySession.name(row)).lineLimit(2).fixedSize(horizontal:false,vertical:true)
            VStack(spacing:5) {
                ForEach(saved.choices,id:\.self) { plan in
                    option(plan)
                }
            }
            if let problem {Text(problem).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            HStack(spacing:8) {
                if selection != saved {
                    Text(orbitText("Yalnız bu tur","This session only")).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength:0)
                Button(orbitText("Vazgeç","Cancel")){dismiss()}.keyboardShortcut(.cancelAction)
                Button(orbitText("Başlat","Start")) {
                    guard let desk=tile.desktop,desk.validTask(row,on:tile) else {problem=StudyIssue.changed.errorDescription;return}
                    if let active=desk.runningCounter() {
                        problem=active.hint
                        return
                    }
                    guard timerID==desk.studyCard?.id,(desk.studyCard?.savedTaskPlan ?? .standard)==saved else {
                        problem=StudyIssue.changed.errorDescription
                        return
                    }
                    if desk.startInkTask(row,plan:selection,source:tile) {dismiss()}
                    else {problem=desk.failure ?? desk.message ?? StudyIssue.changed.errorDescription}
                }.buttonStyle(ShellButton(.primary)).keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width:338)
    }

    private func option(_ plan:TaskStudyPlan)->some View {
        let selected=plan==selection
        let work=TaskStudyPlan.duration(plan.work),rest=TaskStudyPlan.duration(plan.rest)
        let title=orbitText("Kayıtlı plan","Saved plan")
        let description=orbitText("Odak \(work), mola \(rest)","Focus \(work), break \(rest)")
        return Button { selection=plan } label:{
            HStack(spacing:7) {
                Image(systemName:selected ? "checkmark.circle.fill":"circle")
                    .foregroundStyle(selected ? Color.accentColor:Color.secondary)
                Label(work,systemImage:"scope").frame(width:80,alignment:.leading)
                Label(rest,systemImage:"cup.and.saucer").frame(width:80,alignment:.leading)
                Spacer(minLength:0)
                if plan==saved {Text(title).font(.caption).foregroundStyle(.secondary)}
            }.font(.system(size:12,weight:.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal,10).frame(height:36)
                .background(selected ? Color.accentColor.opacity(0.12):Color.primary.opacity(0.045),
                            in:RoundedRectangle(cornerRadius:10,style:.continuous))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel((plan==saved ? title+", ":"")+description)
            .accessibilityAddTraits(selected ? .isSelected:[]).help(description)
    }
}


/// The task that the running session belongs to, on the list and on the wide card.
struct StudyTaskActive:View {
    @ObservedObject var tile:Tile
    @ObservedObject var timer:Tile
    let row:StudyAction
    var square=false
    @State private var choose=false
    @State private var resume=false
    /// Somebody can see the card. Behind another window its seconds rest.
    @State private var visible=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var finished:Bool {timer.timer.phase == .finished}
    private var valid:Bool {
        guard let desk=tile.desktop,desk.linkedStudyTimer(for:tile) === timer else{return false}
        return timer.options["inkTaskID"]==row.id.uuidString && desk.validTask(row,on:tile)
    }
    /// A full minute keeps its zeros, so no digit changes its place.
    nonisolated static func clock(_ seconds:Int)->String {
        let left=max(0,seconds)
        return String(format:"%d:%02d",left/60,left%60)
    }
    private func releaseLink() {
        timer.options["inkTaskCardID"]=nil
        timer.options["inkTaskID"]=nil
        tile.desktop?.objectWillChange.send()
        tile.desktop?.save()
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            if square,!row.course.isEmpty {Text(row.course).cardText(.label).padding(.bottom,6)}
            HStack(alignment:.top,spacing:8) {
                Text(row.title).font(CardLook.Role.title.font).foregroundStyle(InkColor.hex(CardLook.text))
                    .lineLimit(square ? 3:1).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                Button {resume=true} label:{
                    Image(systemName:"doc.text").font(.system(size:14)).foregroundStyle(InkColor.hex(CardLook.quiet))
                        .frame(width:28,height:28).contentShape(Rectangle())
                }.buttonStyle(CardPress()).help(StudyResumeEditor.title).accessibilityLabel(StudyResumeEditor.title)
                    .popover(isPresented:$resume) {
                        StudyResumeEditor(tile:tile,id:row.id){ _ in if valid && finished {choose=true} }
                    }.padding(.trailing,-7).padding(.vertical,-5)
            }
            if square {Spacer(minLength:0)}
            InkReadings(minimumInterval:1,paused:!visible || !timer.timer.running) {_ in
                clock(at:tile.desktop?.focus.now() ?? .now)
            }.padding(.top,4).background {MeterVisibility(visible:$visible).accessibilityHidden(true)}
            Spacer(minLength:0)
            controls
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).cardInset()
        .disabled(!valid)
        .counterAlert(for:timer)
        .popover(isPresented:$choose) {StudyTaskSession(tile:tile,row:row)}
    }
    /// What is left, and below it how much of the session has passed.
    private func clock(at now:Date)->some View {
        let text=Self.clock(Int(ceil(timer.timer.remaining(at:now))))
        return VStack(alignment:.leading,spacing:10) {
            HStack(spacing:12) {
                RollingDigits(text:text,height:44,still:reduced)
                    .font(CardLook.Role.hero.font).tracking(CardLook.Role.hero.tracking).monospacedDigit().lineLimit(1).fixedSize()
                    .foregroundStyle(InkColor.hex(timer.timer.paused ? CardLook.quiet:CardLook.text)).frame(height:44)
                // Draws itself once, at the end of the session.
                CheckMark().trim(from:0,to:finished ? 1:0)
                    .stroke(InkColor.hex(CardLook.accent),style:.init(lineWidth:3,lineCap:.round,lineJoin:.round)).frame(width:20,height:16)
                    .animation(CardLook.motion(.arrive,reduced:reduced)?.delay(0.2),value:finished).accessibilityHidden(true)
            }
            SystemBar(value:1-timer.timer.fraction(at:now),color:InkColor.hex(CardLook.accent),height:4)
        }
    }
    private var controls:some View {
        let height:CGFloat=square ? 36:28
        return HStack(spacing:8) {
            if finished {
                Button(orbitText("Tamamla","Complete")) {
                    guard valid else{return}
                    tile.studySession.mark(row,done:true)
                    if tile.studySession.resumeRow(row.id)?.finished != nil {releaseLink()}
                }.buttonStyle(PlateButton(main:true,height:height))
                Button(orbitText("Devam et","Continue")) {if valid {choose=true}}
                Button {if valid {releaseLink()}} label:{Image(systemName:"xmark")}
                    .help(orbitText("Kapat","Close")).accessibilityLabel(orbitText("Kapat","Close"))
            } else {
                Button(timer.timerActionLabel) {if valid {timer.toggleInstalledTimer()}}
                    .buttonStyle(PlateButton(main:!timer.timer.running,height:height))
                if !timer.timer.ringing {
                    Button(orbitText("Tura dön","Return to session")) {
                        if valid {tile.desktop?.revealInkFocus(timer)}
                    }
                }
            }
        }.buttonStyle(PlateButton(height:height))
    }
}
