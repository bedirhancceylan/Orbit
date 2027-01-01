import SwiftUI
import Engine

struct FocusSettingsPanel:View {
    let tile:Tile
    var body:some View {
        TimeSettingsPanel {FocusSettings(tile:tile)}
    }
}

private struct StudyActionStyle:ButtonStyle {
    var primary=false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .font(.system(size:13,weight:.semibold,design:.rounded))
            .foregroundStyle(primary ? Color.white:Color.primary)
            .frame(maxWidth:.infinity,minHeight:37)
            .background {
                if primary {
                    LinearGradient(colors:[Color.rgb(0x525be9),Color.rgb(0x7751dc)],startPoint:.leading,endPoint:.trailing)
                } else { Color.primary.opacity(0.075) }
            }
            .clipShape(RoundedRectangle(cornerRadius:11))
            .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(.primary.opacity(0.075)))
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.72:1):0.5)
    }
}

struct FocusSettings:View {
    @ObservedObject var tile:Tile
    var owner:Desktop? = nil
    @Environment(\.colorScheme) private var scheme
    @FocusState private var editingTopic:Bool
    @State private var draftTopic:String?
    @State private var invalidWork=false
    @State private var invalidRest=false
    private var desktop:Desktop? {tile.isPreview ? nil : tile.desktop ?? owner}
    private var busy:Bool {tile.timer.running || tile.timer.paused || tile.timer.ringing}
    private var editingTurn:Bool {!tile.studyBreak && (tile.timer.running || tile.timer.paused)}
    private var accent:Color {Color.rgb(scheme == .dark ? 0xaaa4ff:0x5650c8)}
    private var topic:Binding<String> {
        Binding(get:{
            if let draftTopic {return draftTopic}
            if editingTurn {return tile.options["studyLabel"] ?? tile.label}
            return tile.label
        },set:{value in
            if editingTurn {draftTopic=String(value.prefix(72))}
            else {applyTopic(value)}
        })
    }
    private func applyTopic(_ value:String) {
        draftTopic=nil
        if let desktop {desktop.focus.setTopic(value,for:tile)}
        else {tile.label=String(value.prefix(72))}
    }
    private func commitDraft() {
        if let draftTopic {applyTopic(StudyTopic.clean(draftTopic))}
    }
    private var action:(String,String) {
        if tile.timer.running {return (orbitText("Duraklat","Pause"),"pause.fill")}
        if tile.timer.paused {return (orbitText("Devam et","Resume"),"play.fill")}
        if tile.timer.ringing {return (orbitText("Alarmı sustur","Silence alarm"),"bell.slash.fill")}
        if tile.timer.phase == .finished && !tile.studyBreak {return (orbitText("Molaya başla","Start break"),"cup.and.saucer.fill")}
        return (orbitText("Odaklan","Start focus"),"play.fill")
    }

    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            if tile.inkDesign != .study {header}
            subject
            if tile.inkDesign == .study,let desktop {
                Button {desktop.showFocusHistory()} label:{
                    Label(orbitText("Günlük çalışma","Study history"),systemImage:"chart.bar.xaxis")
                }.buttonStyle(.link)
            }
            if !tile.isPreview {
                HStack(spacing:9) {
                    Button {
                        if !tile.timer.running && !tile.timer.ringing && desktop?.allowCounter(tile)==false {return}
                        commitDraft()
                        editingTopic=false
                        tile.toggleInstalledTimer()
                    } label:{Label(action.0,systemImage:action.1)}
                        .buttonStyle(StudyActionStyle(primary:true))
                        .disabled(!busy && (invalidWork || invalidRest))
                    Button {reset()} label:{
                        Label(orbitText("Sıfırla","Reset"),systemImage:"arrow.counterclockwise")
                    }.buttonStyle(StudyActionStyle()).frame(width:113)
                        .help(orbitText("Çalıştığın süre geçmişte kalır.","Time already studied stays in your history."))
                }
            }
            if tile.options["interrupted"]=="1" {
                Label(orbitText("Tur duraklatıldı. Kaldığın yerden devam edebilirsin.","Session paused. Resume from your last checkpoint."),systemImage:"moon.zzz.fill")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            plan
            FocusAlarmBox(tile:tile)
        }.fixedSize(horizontal:false,vertical:true)
            .onChange(of:editingTopic) {_,active in if !active {commitDraft()}}
            .counterAlert(for:tile)
            .onDisappear(perform:commitDraft)
            .onChange(of:busy) {_,new in if new {invalidWork=false;invalidRest=false}}
    }

    private var header:some View {
        HStack(spacing:12) {
            TimerFrames(tile:tile) { date in
                ZStack {
                    GaugeRing(value:tile.timer.ringing ? 1:tile.timer.fraction(at:date),
                              color:tile.studyBreak ? .mint:Color.rgb(0x86d7ff),width:3.2,track:.white.opacity(0.20))
                    Image(systemName:tile.studyBreak ? "cup.and.saucer.fill":"book.fill")
                        .font(.system(size:20,weight:.medium))
                }.frame(width:53,height:53)
                VStack(alignment:.leading,spacing:1) {
                    Text(tile.timer.display(at:date)).font(.system(size:29,weight:.bold,design:.rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    Text(status).font(.system(size:12,weight:.medium,design:.rounded))
                        .opacity(0.86).lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            Spacer(minLength:0)
            if let desktop {
                Button {desktop.showFocusHistory()} label:{
                    Label(orbitText("Geçmiş","History"),systemImage:"chart.bar.fill")
                        .font(.system(size:12,weight:.semibold)).padding(.horizontal,11).frame(height:31)
                        .background(.white.opacity(0.14),in:Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.23)))
                }.buttonStyle(.plain).help(orbitText("Günlük çalışma","Study history"))
            }
        }.foregroundStyle(.white).padding(.horizontal,16).frame(maxWidth:.infinity,minHeight:86)
            .background {
                if tile.inkDesign != nil {InkColor.black}
                else {
                    OrbitBackdrop()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius:17))
            .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(.white.opacity(0.17)))
    }
    private var status:String {
        let mode=tile.studyBreak ? orbitText("Mola","Break"):orbitText("Odak","Focus")
        if tile.timer.paused {return mode+" · "+orbitText("Duraklatıldı","Paused")}
        if tile.timer.running {return mode+" · "+orbitText("Sürüyor","In progress")}
        if tile.timer.ringing || tile.timer.phase == .finished {return mode+" · "+orbitText("Bitti","Done")}
        return orbitText("Ders Odak","Study Focus")
    }
    private var subject:some View {
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(orbitText("Çalışma konusu","Study topic")).font(.system(size:13,weight:.semibold))
                Spacer()
                if tile.studyBreak || tile.timer.ringing || tile.timer.phase == .finished {
                    Text(orbitText("Sonraki tur","Next session")).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing:9) {
                Image(systemName:"bookmark.fill").font(.system(size:13)).foregroundStyle(accent)
                TextField(orbitText("Ders veya konu yaz","Enter a subject"),text:topic)
                    .font(.system(size:14,weight:.medium)).textFieldStyle(.plain)
                    .focused($editingTopic)
                    .onSubmit {applyTopic(StudyTopic.clean(topic.wrappedValue));editingTopic=false}
                if !topic.wrappedValue.isEmpty {
                    Button {topic.wrappedValue="";editingTopic=true} label:{
                        Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain).accessibilityLabel(orbitText("Konuyu temizle","Clear topic"))
                }
                if let desktop {
                    Divider().frame(height:19)
                    RecentTopicsMenu(store:desktop.focus,selection:Binding(get:{topic.wrappedValue},set:applyTopic),
                                     accent:accent,editing:editingTopic)
                }
            }.padding(.horizontal,12).frame(height:39)
                .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(editingTopic ? accent:Color.primary.opacity(0.12),lineWidth:editingTopic ? 1.5:1).allowsHitTesting(false))
        }
    }
    private var plan:some View {
        let current=busy ? tile.taskPlanOverride:nil
        return VStack(alignment:.leading,spacing:8) {
            HStack(spacing:9) {
                FocusDurationBox(title:orbitText("Odak","Focus"),symbol:"scope",color:accent,seconds:current?.work ?? tile.studyWork,
                                 locked:busy,invalid:$invalidWork) {tile.configureStudy(work:$0,rest:tile.studyRest)}
                FocusDurationBox(title:orbitText("Mola","Break"),symbol:"cup.and.saucer.fill",
                                 color:scheme == .dark ? .mint:Color.rgb(0x007464),seconds:current?.rest ?? tile.studyRest,
                                 locked:busy,invalid:$invalidRest) {tile.configureStudy(work:tile.studyWork,rest:$0)}
            }
            if busy {
                Label(orbitText("Süreleri değiştirmek için turu sıfırla.","Reset this session to change durations."),systemImage:"lock.fill")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing:7) {
                    ForEach([25,50,90],id:\.self) {minutes in
                        let rest=minutes==25 ? 5:minutes==50 ? 10:15
                        let selected=tile.studyWork==minutes*60 && tile.studyRest==rest*60
                        Button {
                            invalidWork=false;invalidRest=false
                            tile.configureStudy(work:minutes*60,rest:rest*60)
                        } label:{
                            Text("\(minutes) / \(rest)").font(.system(size:12,weight:.semibold,design:.rounded))
                                .foregroundStyle(selected ? accent:Color.secondary)
                                .frame(maxWidth:.infinity,minHeight:27)
                                .background(accent.opacity(selected ? 0.15:0.055),in:Capsule())
                                .overlay(Capsule().strokeBorder(accent.opacity(selected ? 0.7:0)))
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
                            .help(orbitText("\(minutes) dk odak, \(rest) dk mola","\(minutes) min focus, \(rest) min break"))
                    }
                }
                if invalidWork || invalidRest {
                    Text(orbitText("1 sn – 24 sa arası gir. Örneğin 25 veya 25:30.","Enter 1 second to 24 hours, e.g. 25 or 25:30."))
                        .foregroundStyle(WorkInk.gold).font(.caption)
                }
            }
        }
    }
    private func reset() {
        invalidWork=false;invalidRest=false
        tile.reset()
    }
}

private struct RecentTopicsMenu:View {
    let store:FocusStore
    @Binding var selection:String
    let accent:Color
    let editing:Bool
    @State private var names:[String]=[]
    var body:some View {
        Menu {
            if names.isEmpty {Text(orbitText("Henüz kayıtlı konu yok","No previous topics"))}
            ForEach(names,id:\.self){name in Button(name){selection=name}}
        } label:{
            Image(systemName:"clock.arrow.circlepath").font(.system(size:14,weight:.medium)).foregroundStyle(accent)
        }.menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel(orbitText("Son konular","Recent topics"))
            .help(orbitText("Son konuları kullan","Reuse a recent topic"))
            .onAppear {names=Array(store.recentTopics().prefix(20))}
            .onChange(of:editing) {_,focused in if !focused {names=Array(store.recentTopics().prefix(20))}}
    }
}


private struct FocusDurationBox:View {
    @Environment(\.requestedDuration) private var request
    let title:String
    let symbol:String
    let color:Color
    let seconds:Int
    let locked:Bool
    @Binding var invalid:Bool
    let change:(Int)->Void
    @State private var draft=""
    @State private var original=0
    @FocusState private var focused:Bool

    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            Label(title,systemImage:symbol).font(.system(size:12,weight:.semibold)).foregroundStyle(color)
            HStack(spacing:4) {
                if locked {
                    Text(DurationText.display(seconds))
                } else {
                    TextField("25:00",text:$draft)
                        .multilineTextAlignment(.leading).textFieldStyle(.plain)
                        .focused($focused).accessibilityLabel(title)
                        .onChange(of:request,initial:true) {_,id in
                            if id != nil,!locked,symbol=="scope" {focused=true}
                        }
                        .padding(.horizontal,5).frame(height:26)
                        .background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:6))
                        .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(color.opacity(focused ? 0.9:0.22)).allowsHitTesting(false))
                        .help(orbitText("Dakika, dk:sn veya sa:dk:sn","Minutes, mm:ss or h:mm:ss"))
                        .onChange(of:focused) {_,value in
                            if value {original=seconds} else {sync()}
                        }
                        .onChange(of:draft) {_,new in
                            guard focused else{return}
                            if let parsed=DurationText.parse(new) {
                                invalid=false
                                if parsed != seconds {change(parsed)}
                            } else {
                                invalid=true
                                if original>0,original != seconds {change(original)}
                            }
                        }
                        .onSubmit {
                            guard let value=DurationText.parse(draft) else{invalid=true;return}
                            change(value)
                            focused=false
                        }
                }
                if locked ? seconds%60==0 : !draft.contains(":") {
                    Text(orbitText("dk","min")).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength:0)
                if !locked {
                    ForEach([-1,1],id:\.self) {step in
                        Button {
                            let next=max(1,min(DurationText.limit,seconds+step*60))
                            focused=false;invalid=false
                            draft=DurationText.display(next)
                            change(next)
                        } label:{
                            Image(systemName:step==1 ? "plus":"minus").font(.system(size:10,weight:.bold))
                                .frame(width:22,height:22).background(.primary.opacity(0.08),in:Circle())
                        }.buttonStyle(.plain)
                            .accessibilityLabel(title + (step==1 ? orbitText(" artır"," increase"):orbitText(" azalt"," decrease")))
                    }
                }
            }.font(.system(size:18,weight:.semibold,design:.rounded)).monospacedDigit().frame(height:24)
        }.padding(.horizontal,12).padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading)
            .background(color.opacity(0.085),in:RoundedRectangle(cornerRadius:13))
            .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(invalid ? .orange:color.opacity(focused ? 0.8:0.16)).allowsHitTesting(false))
            .onAppear {sync()}
            .onChange(of:seconds) {_,new in
                if !focused || (DurationText.parse(draft) != new && new != original) {
                    if focused {original=new}
                    sync()
                }
            }
            .onChange(of:locked) {_,_ in sync()}
    }
    private func sync() {draft=DurationText.display(seconds);invalid=false}
}

struct FocusAlarmBox:View {
    @ObservedObject var tile:Tile
    @Environment(\.colorScheme) private var scheme
    private var accent:Color {Color.rgb(scheme == .dark ? 0xb2abff:0x554dc8)}
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                Label(orbitText("Alarm sesi","Alarm sound"),systemImage:"waveform")
                Spacer(minLength:4)
                Menu {
                    ForEach(Tone.allCases,id:\.self) {tone in
                        Button {
                            tile.timer.tone=tone
                            if !tile.isPreview { tile.previewTone(tone) }
                        } label:{
                            if tile.timer.tone==tone {Label(tone.menuLabel,systemImage:"checkmark")}
                            else {Text(tone.menuLabel)}
                        }
                    }
                } label:{Text(tile.timer.tone.menuLabel)}
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel(orbitText("Alarm sesi","Alarm sound"))
                    .accessibilityValue(tile.timer.tone.menuLabel)
                Button {tile.previewTone(tile.timer.tone)} label:{
                    Image(systemName:"speaker.wave.2.fill").font(.system(size:11))
                        .frame(width:26,height:26).foregroundStyle(accent)
                        .background(accent.opacity(0.12),in:Circle())
                }.buttonStyle(.plain).disabled(tile.timer.tone == .silent)
                    .help(orbitText("Sesi dinle","Preview sound"))
                    .accessibilityLabel(orbitText("Sesi dinle","Preview sound"))
            }.frame(minHeight:39).disabled(tile.timer.ringing)
            Divider().padding(.leading,25)
            HStack {
                Label(orbitText("Çalma süresi","Play for"),systemImage:"repeat")
                Spacer(minLength:4)
                Picker(orbitText("Çalma süresi","Play for"),selection:$tile.timer.length) {
                    ForEach(RingLength.allCases,id:\.self) {length in Text(length.menuLabel).tag(length)}
                }.labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize()
            }.frame(minHeight:37).disabled(tile.timer.ringing || tile.timer.tone == .silent)
            if !tile.isPreview {
                Divider().padding(.leading,25)
                StudyNoticeSettings(tile:tile,useSwitch:true).padding(.vertical,8)
            }
        }.font(.system(size:13,weight:.medium))
            .labelStyle(SoundLabel(accent:accent))
            .padding(.horizontal,13).padding(.vertical,2)
            .background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:14))
            .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(.primary.opacity(0.075)).allowsHitTesting(false))
    }
    private struct SoundLabel:LabelStyle {
        let accent:Color
        func makeBody(configuration:Configuration)->some View {
            HStack(spacing:9) {
                configuration.icon.foregroundStyle(accent).frame(width:16)
                configuration.title
            }
        }
    }
}
