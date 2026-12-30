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

struct StudyTaskSession:View {
    @ObservedObject var tile:Tile
    let row:StudyAction
    @State private var minutes:Int
    @State private var problem:String?
    @Environment(\.dismiss) private var dismiss
    init(tile:Tile,row:StudyAction,minutes:Int) {
        self.tile=tile
        self.row=row
        _minutes=State(initialValue:min(1440,max(1,minutes)))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            Text(orbitText("Bu işle çalış","Focus on this")).font(ShellStyle.section)
            Text(tile.studySession.name(row)).lineLimit(2).fixedSize(horizontal:false,vertical:true)
            Picker(orbitText("Süre","Duration"),selection:$minutes) {
                ForEach(Array(Set([25,50,minutes])).sorted(),id:\.self){m in
                    Text(OrbitFormat.current.minutes(m)).tag(m)
                }
            }.pickerStyle(.segmented)
            if let problem {Text(problem).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            HStack {
                Button(orbitText("Vazgeç","Cancel")){dismiss()}.keyboardShortcut(.cancelAction)
                Spacer()
                Button(orbitText("Başlat","Start")) {
                    guard let desk=tile.desktop,desk.validTask(row,on:tile) else {problem=StudyIssue.changed.errorDescription;return}
                    if desk.inkFocus != nil {
                        problem=orbitText("Mevcut odak turunu bitir veya sıfırla.","Finish or reset the current focus first.")
                        return
                    }
                    if desk.startInkTask(row,minutes:minutes,source:tile) {dismiss()}
                    else {problem=desk.failure ?? desk.message ?? StudyIssue.changed.errorDescription}
                }.buttonStyle(ShellButton(.primary)).keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width:310)
    }
}

struct StudyTaskActive:View {
    @ObservedObject var tile:Tile
    @ObservedObject var timer:Tile
    let row:StudyAction
    @State private var choose=false
    @State private var resume=false
    private var finished:Bool {timer.timer.phase == .finished}
    private var valid:Bool {
        guard let desk=tile.desktop,desk.linkedStudyTimer(for:tile) === timer else{return false}
        return timer.options["inkTaskID"]==row.id.uuidString && desk.validTask(row,on:tile)
    }
    private func releaseLink() {
        timer.options["inkTaskCardID"]=nil
        timer.options["inkTaskID"]=nil
        tile.desktop?.objectWillChange.send()
        tile.desktop?.save()
    }
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(row.title).font(.system(size:16,weight:.semibold)).lineLimit(1)
                Spacer(minLength:4)
                Button {resume=true} label:{Image(systemName:"doc.text")}
                    .buttonStyle(.plain).help(StudyResumeEditor.title).accessibilityLabel(StudyResumeEditor.title)
                    .popover(isPresented:$resume) {
                        StudyResumeEditor(tile:tile,id:row.id){ _ in if valid && finished {choose=true} }
                    }
            }
            InkReadings(minimumInterval:1,paused:!timer.timer.running) {_ in
                let now=tile.desktop?.focus.now() ?? .now
                Text(DurationText.display(max(0,Int(ceil(timer.timer.remaining(at:now))))))
                    .font(.system(size:34,weight:.semibold,design:.rounded)).monospacedDigit()
            }
            HStack(spacing:7) {
                if finished {
                    Button(orbitText("Tamamla","Complete")) {
                        guard valid else{return}
                        tile.studySession.mark(row,done:true)
                        if tile.studySession.resumeRow(row.id)?.finished != nil {releaseLink()}
                    }
                    Button(orbitText("Devam et","Continue")) {if valid {choose=true}}
                    Button {if valid {releaseLink()}} label:{Image(systemName:"xmark")}
                        .accessibilityLabel(orbitText("Kapat","Close"))
                } else {
                    Button(timer.timerActionLabel) {if valid {timer.toggleInstalledTimer()}}
                    if !timer.timer.ringing {
                        Button(orbitText("Tura dön","Return to session")) {
                            if valid {tile.desktop?.revealInkFocus(timer)}
                        }
                    }
                }
            }.buttonStyle(.bordered).controlSize(.small)
        }.frame(maxWidth:.infinity,alignment:.leading)
        .disabled(!valid)
        .popover(isPresented:$choose) {StudyTaskSession(tile:tile,row:row,minutes:max(1,timer.studyWork/60))}
    }
}
