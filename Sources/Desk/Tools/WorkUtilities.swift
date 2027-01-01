import SwiftUI
import IOKit.pwr_mgt

/// Memory only. Stop ends the recording and keeps the list, forget ends both.
/// Neither of them modifies the system pasteboard.
struct WorkClipboardHistory {
    private(set) var active=false
    private(set) var items=[String]()
    private(set) var version=0
    mutating func start(at version:Int){active=true;self.version=version}
    mutating func clear(at version:Int){items=[];self.version=version}
    /// Leaves out what this card itself wrote to the pasteboard.
    mutating func skip(to version:Int){self.version=version}
    mutating func stop(){active=false}
    mutating func forget(){self=Self()}
    mutating func receive(_ text:String?,at version:Int,blocked:Bool)->Bool {
        guard active,version != self.version else{return false}
        self.version=version
        guard !blocked,let text,!text.isEmpty,text.utf8.count<=65536 else{return false}
        items.removeAll{$0==text}
        items.insert(text,at:0)
        items=Array(items.prefix(20))
        return true
    }
}

struct WorkClipboard:View {
    private let example:Bool
    @State private var history:WorkClipboardHistory
    /// The last text that could not be taken in.
    @State private var skipped=false
    /// The row that was just copied. It says so itself.
    @State private var copied:String?
    @State private var notice:WorkNotice?
    @Environment(\.workStill) private var still
    init(example:Bool=false,history:WorkClipboardHistory?=nil,copied:String?=nil) {
        self.example=example
        _history=State(initialValue:history ?? (example ? CardSamples.clipboard:.init()))
        _copied=State(initialValue:copied)
    }
    /// What the card does now and how many texts it holds.
    static func state(active:Bool,count:Int)->String {
        let now=active ? orbitText("İzliyor","Recording"):orbitText("Durduruldu","Stopped")
        return now+" · "+orbitText("\(count) metin",count==1 ? "1 text":"\(count) texts")
    }
    private var detail:Text {
        let word=skipped ? Text(orbitText("Bir öğe atlandı","Skipped an item")).foregroundStyle(WorkInk.gold)
            :Text(verbatim:Self.state(active:history.active,count:history.items.count))
        return history.active ? Text(verbatim:"● ").foregroundStyle(WorkInk.mint)+word:word
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            if !history.active && history.items.isEmpty {
                WorkHeader(orbitText("Pano geçmişi","Clipboard history"))
                Spacer()
                WorkInputDrawing(kind:.clipboard,height:84).frame(maxWidth:.infinity,alignment:.center)
                Text(orbitText("Başlattıktan sonra kopyaladığın son 20 metin bellekte kalır. Hassas bilgiler görünebilir.",
                               "The last 20 texts copied after you start are kept in memory. Sensitive content may appear."))
                    .font(CardLook.Role.label.font).foregroundStyle(WorkInk.gray)
                    .fixedSize(horizontal:false,vertical:true)
                    .multilineTextAlignment(.center).frame(maxWidth:.infinity,alignment:.center).padding(.top,10)
                Spacer()
                WorkButton(orbitText("İzlemeyi başlat","Start monitoring"),WorkInk.ice,symbol:"play.fill",size:.regular){start()}
                    .frame(maxWidth:.infinity,alignment:.leading)
            } else {
                WorkHeader(orbitText("Pano geçmişi","Clipboard history"),detail:detail,hint:orbitText("En çok 20 metin tutulur","Keeps up to 20 texts"),notice:$notice) {
                    if !history.active {
                        WorkButton(orbitText("Sürdür","Resume"),WorkInk.ice,symbol:"play.fill",iconOnly:true,size:.regular){start()}
                    }
                    WorkMenu(orbitText("Seçenekler","Options"),[
                        history.active ? WorkCommand(orbitText("Durdur, liste kalsın","Stop and keep the list"),"stop.fill") {history.stop();skipped=false}
                            :WorkCommand(orbitText("Sürdür","Resume"),"play.fill",action:start),
                        WorkCommand(orbitText("Listeyi sil","Delete list"),"trash",destructive:true,enabled:!history.items.isEmpty,separated:true) {
                            history.clear(at:NSPasteboard.general.changeCount)
                            skipped=false
                        }])
                }
                if history.items.isEmpty {
                    Spacer()
                    Text(orbitText("Bir metin kopyala","Copy some text")).cardText(.title,WorkInk.white)
                    Text(orbitText("Kilit ve uyku listeyi siler","Lock and sleep delete the list")).cardText(.label,WorkInk.gray).padding(.top,4)
                    Spacer()
                } else {
                    ScrollView {
                        // A new text comes in from above and moves the others down. One that leaves does so at once,
                        // because no picture of a private text may stay in a transition.
                        LazyVStack(alignment:.leading,spacing:0) {
                            ForEach(history.items,id:\.self) {item in
                                row(item).transition(.asymmetric(insertion:.offset(y:-12).combined(with:.opacity),removal:.identity))
                            }
                        }.animation(CardLook.travel(reduced:still),value:history.items)
                    }.transition(.identity).scrollIndicators(.never).widgetInput(scrollOnly:true).padding(.top,8)
                }
            }
        }
        // Texts can be private. They do not outlive the card or an unlocked session.
        .onDisappear {forget()}
        .workHideSensitive{forget()}
        .task(id:history.active){
            guard history.active,!example else{return}
            while !Task.isCancelled {
                do {try await Task.sleep(for:.seconds(1))} catch{return}
                let board=NSPasteboard.general
                let version=board.changeCount
                guard history.active,!Task.isCancelled,version != history.version else{continue}
                let blocked=WorkPrivatePasteboard.shouldSkip(board)
                let text=blocked ? nil:board.string(forType:.string)
                guard board.changeCount==version else{continue}
                skipped = !history.receive(text,at:version,blocked:blocked)
            }
        }
        .task(id:copied) {
            guard copied != nil,!example else{return}
            do {try await Task.sleep(for:.seconds(1.7))} catch{return}
            copied=nil
        }
    }
    /// The whole row copies. The sign at its end is quiet until it has something to say.
    private func row(_ item:String)->some View {
        let done=copied==item,length=item.count
        return Button {
            guard history.items.contains(item) else{return}
            if workCopyConfirmed(item) {copied=item} else {notice = .failed(WorkSecret.copyTitle(false))}
            history.skip(to:NSPasteboard.general.changeCount)
        } label:{
            HStack(spacing:10) {
                Text(String(item.prefix(170))).font(CardLook.Role.label.font).foregroundStyle(WorkInk.white)
                    .lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
                CopySign(done:done,quiet:WorkInk.gray,lit:WorkInk.mint)
            }.padding(.vertical,8).frame(minHeight:38)
                .overlay(alignment:.bottom) {if item != history.items.last {Rectangle().fill(WorkInk.track).frame(height:1)}}
                .contentShape(Rectangle())
        }.buttonStyle(CardPress(dims: true)).privacySensitive()
            .help(orbitText("Kopyala · \(length) karakter","Copy · \(length) "+(length==1 ? "character":"characters")))
            .accessibilityHint(orbitText("Kopyalar","Copies it")).accessibilityValue(done ? WorkSecret.copyTitle(true):"")
    }
    private func start(){history.start(at:NSPasteboard.general.changeCount);skipped=false}
    private func forget(){history.forget();skipped=false;copied=nil}
}

struct WorkSecret:View {
    @State private var secret:String
    @State private var length=20
    @State private var symbols=true
    @State private var shown=false
    /// Nil before a try. False when macOS did not take the marked password.
    @State private var copied:Bool?
    @State private var maskID=UUID()
    /// A click on a new password lets it land. A key, another length and other characters change it at once.
    @State private var lands=false
    private enum Step:Hashable {case generate,copy}
    @FocusState private var focused:Step?
    @Environment(\.workStill) private var still
    static func copyTitle(_ done:Bool?)->String {
        switch done {
        case true?:return orbitText("Kopyalandı","Copied")
        case false?:return orbitText("Kopyalanamadı","Couldn’t copy")
        case nil:return orbitText("Kopyala","Copy")
        }
    }
    // The example stays masked. No password is generated for it.
    init(example:Bool=false,secret:String?=nil,length:Int=20,shown:Bool=false) {
        _secret=State(initialValue:secret ?? (example ? String(repeating:" ",count:20):""))
        _length=State(initialValue:length)
        _shown=State(initialValue:shown)
    }
    static let lengths=8...32
    static func count(_ length:Int)->String {orbitText("\(length) karakter","\(length) characters")}
    /// Between minus and plus there is room for about eleven letters. VoiceOver says the whole word.
    static func label(_ length:Int)->String {orbitText("\(length) karakter","\(length) chars")}
    /// The password leads. Below it stands how long it is, and at the lower right the next step:
    /// generate one, then copy it.
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                Text(orbitText("Parola","Password")).cardText(.title,WorkInk.white)
                if copied==false {Text(Self.copyTitle(false)).cardText(.label,WorkInk.ember)}
                Spacer(minLength:0)
                if !secret.isEmpty {
                    WorkButton(shown ? orbitText("Gizle","Hide"):orbitText("Göster","Show"),
                               symbol:shown ? "eye.slash":"eye",iconOnly:true,size:.regular){shown.toggle()}
                }
                WorkMenu(orbitText("Seçenekler","Options"),[
                    WorkCommand(orbitText("Sembol kullan","Use symbols"),checked:symbols) {
                        symbols.toggle()
                        renew()
                    },
                    WorkCommand(orbitText("Parolayı unut","Forget the password"),"xmark",enabled:!secret.isEmpty,separated:true,action:clear)])
            }.frame(height:32)
            Group {
                if secret.isEmpty {
                    Text(orbitText("Henüz üretilmedi. Yalnızca bellekte tutulur.","Not generated yet. It only stays in memory."))
                        .cardText(.label,WorkInk.gray)
                } else {letters.privacySensitive()}
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
            // The length and a new password stand on the left, so a longer word in the last button moves nothing.
            HStack(spacing:0) {
                HStack(spacing:0) {
                    step("minus",orbitText("Kısalt","Shorter"),-1)
                    Text(Self.label(length)).cardText(.label,WorkInk.white).frame(maxWidth:.infinity).accessibilityLabel(Self.count(length))
                    step("plus",orbitText("Uzat","Longer"),1)
                }.frame(width:128,height:32).background(WorkInk.plate,in:Capsule())
                    // A held button repeats only if the press reaches it at once and does not wait for a drag of the card.
                    .widgetInput()
                if !secret.isEmpty {
                    WorkButton(orbitText("Yeni parola üret","Generate a new one"),symbol:"arrow.clockwise",iconOnly:true,size:.regular,action:generate).padding(.leading,4)
                }
                Spacer(minLength:0)
                if secret.isEmpty {
                    WorkButton(orbitText("Üret","Generate"),WorkInk.ice,symbol:"key",size:.regular,action:generate)
                        .focused($focused,equals:.generate)
                } else {
                    WorkButton(Self.copyTitle(copied==true ? true:nil),WorkInk.ice,symbol:copied==true ? "checkmark":"doc.on.doc",size:.regular) {
                        guard !secret.isEmpty else{return}
                        copied=workCopyConfirmed(secret,privateText:true)
                        shown=false
                    }.focused($focused,equals:.copy)
                }
            }.frame(height:32).keyboardPass($focused,when:secret.isEmpty) {_ in secret.isEmpty ? .generate:.copy}
        }
        .padding(CardLook.inset-WidgetSize.inset)
        .onDisappear {clear()}
        .workHideSensitive{clear()}
        .task(id:shown){
            guard shown else{return}
            do {try await Task.sleep(for:.seconds(8))} catch{return}
            shown=false
        }
    }
    /// A hidden password gives this row nothing but its length, so no motion can show a letter of it.
    @ViewBuilder private var letters:some View {
        let marks:[Character]=shown ? Array(secret):Array(repeating:"•",count:secret.count)
        Group {
            if lands {Arriving(ready:true) {run in SecretRow(run:run,marks:marks)}.id(maskID)}
            else {SecretRow(run:1,marks:marks).id(maskID)}
        }.transition(.identity).accessibilityElement(children:.ignore)
            .accessibilityLabel(shown ? secret:orbitText("Gizli parola, ","Hidden password, ")+Self.count(secret.count))
    }
    private func step(_ symbol:String,_ title:String,_ change:Int)->some View {
        let possible=Self.lengths.contains(length+change)
        return Button {
            guard possible else {return}
            length+=change
            renew()
        } label:{
            Image(systemName:symbol).font(.system(size:12,weight:.semibold)).foregroundStyle(WorkInk.white).frame(width:27,height:32).contentShape(Rectangle())
        }.buttonStyle(CardPress()).buttonRepeatBehavior(.enabled).keyboardRest(!possible)
            .accessibilityLabel(title).accessibilityValue(Self.count(length)).help(title)
    }
    /// Another length or other characters need another password. Without one there is nothing to renew.
    private func renew(){if !secret.isEmpty {lands=false;generate(keepsShown:true)}}
    private func clear(){secret="";shown=false;copied=nil}
    private func generate(){
        lands = !still && NSApp?.currentEvent?.type != .keyDown
        generate(keepsShown:false)
    }
    private func generate(keepsShown:Bool){
        let visible=shown && keepsShown
        clear()
        shown=visible
        let pool=Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"+(symbols ? "!@#$%&*+,-_?=":""))
        var random=SystemRandomNumberGenerator()
        let next=String((0..<length).compactMap{_ in pool.randomElement(using:&random)})
        if next.count==length {maskID=UUID();secret=next}
    }
}

/// The letters of a password, or a dot for each of them. A new one lands from the first to the last within 0.28 s.
struct SecretRow:View,Animatable {
    /// From `Arriving`.
    var run:Double
    let marks:[Character]
    var animatableData:Double {
        get {run}
        set {run=newValue}
    }
    /// The longest password fits in one line, and the usual one fills it.
    nonisolated static func size(_ count:Int)->CGFloat {min(22,280/(CGFloat(max(1,count))*0.62))}
    /// The wave of a whole card takes a little longer than this row has.
    nonisolated static func share(_ run:Double,_ place:Int,of count:Int)->Double {
        CardArrival.share(min(1,run*CardArrival.length/CardLook.Pace.arrive.rawValue),place,of:count)
    }
    var body:some View {
        HStack(spacing:0) {
            ForEach(marks.indices,id:\.self) {place in
                let share=Self.share(run,place,of:marks.count)
                Text(String(marks[place])).contentTransition(.identity).offset(y:CGFloat(share-1)*8).opacity(share)
            }
        }.font(.system(size:Self.size(marks.count),weight:.medium,design:.monospaced)).foregroundStyle(WorkInk.white).lineLimit(1).fixedSize()
    }
}

/// A temporary assertion, never a change to the user's energy preferences.
final class WorkAssertion: ObservableObject {
    static let choices = [15,30,60,120,300,0]
    @Published var minutes = 30
    @Published var display = false
    @Published private(set) var active = false
    @Published private(set) var end: Date?
    @Published private(set) var failed = false
    private let lease: IdleSleepLease

    init(lease: IdleSleepLease = IdleSleepLease()) { self.lease = lease }

    func start() {
        guard !active, Self.choices.contains(minutes) else { return }
        let seconds = TimeInterval(minutes * 60)
        guard lease.request(seconds:seconds,display:display,didEnd:{ [weak self] in self?.stop() }) else {
            failed = true
            return
        }
        failed = false
        end = minutes == 0 ? nil : Date().addingTimeInterval(seconds)
        active = true
    }

    func stop() {
        lease.stop()
        active = false
        end = nil
    }

    deinit { lease.stop() }
}

struct WorkAwake: View {
    @StateObject private var assertion: WorkAssertion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.workStill) private var still
    private var colors: SleepControlColors { SleepControlColors(scheme) }
    static let screen = NSImage(data:Data(#"""
<svg xmlns="http://www.w3.org/2000/svg" width="91" height="80" viewBox="0 0 182 160" fill="none" role="img" aria-label="Display">
 <defs>
  <linearGradient id="frame" x2=".8" y2="1">
   <stop stop-color="#CAFBFF"/><stop offset=".21" stop-color="#79BAD7"/><stop offset=".60" stop-color="#494C86"/><stop offset="1" stop-color="#989AC9"/>
  </linearGradient>
  <linearGradient id="base"><stop stop-color="#4D679A"/><stop offset=".3" stop-color="#9AB2E6"/><stop offset="1" stop-color="#686DB2"/></linearGradient>
  <linearGradient id="sky" x2=".8" y2="1"><stop stop-color="#20213C"/><stop offset=".5" stop-color="#414482"/><stop offset="1" stop-color="#8884DF"/></linearGradient>
  <linearGradient id="mount" x2="0" y2="1"><stop stop-color="#71C6CD"/><stop offset="1" stop-color="#314487"/></linearGradient>
  <linearGradient id="moon" x2="0" y2="1"><stop stop-color="#FFFBE2"/><stop offset="1" stop-color="#FFBA76"/></linearGradient>
  <radialGradient id="glow"><stop stop-color="#FCE58A" stop-opacity=".52"/><stop offset="1" stop-color="#FF9A5F" stop-opacity="0"/></radialGradient>
 </defs>
 <path d="M76 107h30l6 27 14 4c5 2 5 7-1 7H55c-5 0-6-5-1-7l16-4Z" fill="url(#base)"/>
 <path d="M73 123h36l2 9H71Z" fill="#161D41" opacity=".48"/>
 <rect x="9" y="17" width="164" height="105" rx="13" fill="url(#frame)"/>
 <rect x="12" y="20" width="158" height="98" rx="10" fill="#10132D"/>
 <rect x="17" y="25" width="148" height="87" rx="6" fill="url(#sky)"/>
 <circle cx="99" cy="58" r="38" fill="url(#glow)"/>
 <path d="M106 38a20 20 0 1 0 13 28 19 19 0 0 1-13-28Z" fill="url(#moon)"/>
 <path d="M52 38l2 6 6 2-6 2-2 6-2-6-6-2 6-2ZM126 47l1.5 4.5 4.5 1.5-4.5 1.5L126 59l-1.5-4.5L120 53l4.5-1.5ZM145 31l1 3 3 1-3 1-1 3-1-3-3-1 3-1Z" fill="#F4FDFF"/>
 <path d="M17 87 41 73l24 8 20 13 47-20 16 6 17-10v36q0 6-6 6H23q-6 0-6-6Z" fill="url(#mount)"/>
 <path d="M17 78c32-3 63 40 95 17 22-16 47-17 53-17v28q0 6-6 6H23q-6 0-6-6Z" fill="#193C6B"/>
 <path d="M17 90c34 15 63 12 88 0 28-13 47 6 60-2v18q0 6-6 6H23q-6 0-6-6Z" fill="#1A2851"/>
 <path d="M55 140h68" stroke="#C7DBFA" stroke-width="1.8" stroke-linecap="round"/>
</svg>
"""#.utf8))

    init(assertion: @autoclosure @escaping () -> WorkAssertion = WorkAssertion()) {
        _assertion = StateObject(wrappedValue:assertion())
    }

    static func label(_ minutes:Int) -> String {
        minutes == 0 ? orbitText("Durdurana kadar","Until stopped") : OrbitFormat.current.duration(minutes:minutes)
    }
    /// What the card does, above the time. A start that failed says so in the same place.
    static func state(active:Bool,failed:Bool) -> String {
        failed ? orbitText("Başlatılamadı","Couldn’t start") : active ? orbitText("Uyanık kalıyor","Staying awake") : orbitText("Uyanık tut","Keep awake")
    }

    /// The time leads: how long it will be, or how much is left. While it runs there is nothing
    /// to set, so the choice and the switch give way to words in the same places.
    var body: some View {
        HStack(spacing:13) {
            Group {
                if let image = Self.screen { Image(nsImage:image).resizable() }
                else { Image(systemName:"display").resizable().scaledToFit() }
            }.frame(width:91,height:80)
                .overlay {
                    // The edge of the display closes when it starts and opens again when it ends.
                    RoundedRectangle(cornerRadius:7,style:.continuous)
                        .trim(from:0,to:assertion.active ? 1:0).stroke(colors.accent,style:.init(lineWidth:2,lineCap:.round))
                        .frame(width:84,height:54).offset(y:-5)
                        .animation(CardLook.motion(.arrive,reduced:still),value:assertion.active)
                        .allowsHitTesting(false)
                }.accessibilityHidden(true)
            VStack(alignment:.leading,spacing:0) {
                Text(Self.state(active:assertion.active,failed:assertion.failed))
                    .font(.system(size:13,weight:assertion.failed ? .semibold : .medium))
                    .foregroundStyle(assertion.failed ? colors.error : colors.detail).frame(height:17)
                Group {
                    if !assertion.active { duration }
                    else if let end = assertion.end { Text(end,style:.timer).monospacedDigit().transition(.opacity) }
                    else { Text(Self.label(0)).transition(.opacity) }
                }.font(CardLook.Role.figure.font).tracking(CardLook.Role.figure.tracking).lineLimit(1).minimumScaleFactor(0.6).frame(height:38,alignment:.leading)
                Group {
                    if assertion.active {
                        Text(assertion.display ? orbitText("Ekran da açık kalıyor","Display stays on") : orbitText("Ekran uyuyabilir","Display may sleep"))
                            .font(.system(size:13,weight:.medium)).foregroundStyle(colors.detail)
                    } else {
                        Toggle(isOn:$assertion.display) {
                            Text(orbitText("Ekran da açık kalsın","Keep display on")).font(.system(size:13,weight:.medium)).foregroundStyle(colors.ink)
                        }.toggleStyle(ScreenSwitch(colors:colors))
                    }
                }.lineLimit(1).minimumScaleFactor(0.85).frame(height:24)
                Spacer(minLength:0)
                SleepControlAction(active:assertion.active,retry:assertion.failed) {
                    guard enabled else { return }
                    if assertion.active { assertion.stop() } else { assertion.start() }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).frame(height:131)
                .animation(CardLook.motion(.change,reduced:still),value:assertion.active)
            // The picture has its own edge on the left, and the first line begins three points below its box.
        }.padding(.top,1).padding([.bottom,.trailing],CardLook.inset-WidgetSize.inset)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .foregroundStyle(colors.ink)
            .onDisappear { assertion.stop() }
    }

    private struct ScreenSwitch: ToggleStyle {
        let colors: SleepControlColors
        @Environment(\.isEnabled) private var enabled
        @Environment(\.workStill) private var still

        func makeBody(configuration: Configuration) -> some View {
            let label = HStack(spacing:3) {
                configuration.label.multilineTextAlignment(.leading)
                Spacer(minLength:0)
                Capsule()
                    .fill(configuration.isOn ? colors.accent : Color.rgb(colors.dark ? 0x41454e : 0x858b96))
                    .frame(width:32,height:19)
                    .overlay(alignment:configuration.isOn ? .trailing : .leading) {
                        Circle().fill(configuration.isOn ? colors.selected : .white)
                            .frame(width:15,height:15).padding(2)
                    }
                    .animation(CardLook.travel(reduced:still || NSApp?.currentEvent?.type == .keyDown),value:configuration.isOn)
            }.contentShape(Rectangle())
            Group {
                if enabled {
                    Button { configuration.isOn.toggle() } label: { label }.buttonStyle(.plain)
                } else {
                    label
                }
            }
            .accessibilityRepresentation {
                Toggle(isOn:configuration.$isOn) { configuration.label }.toggleStyle(.switch)
            }
        }
    }


    @ViewBuilder private var duration: some View {
        let title = orbitText("Uyanık tut","Keep awake")
        let choice = HStack(spacing:8) {
            Text(Self.label(assertion.minutes)).font(CardLook.Role.figure.font).monospacedDigit()
            Image(systemName:"chevron.down").font(.system(size:12,weight:.semibold)).foregroundStyle(colors.detail).accessibilityHidden(true)
        }.foregroundStyle(colors.ink).contentShape(Rectangle())
        if !enabled {
            choice.accessibilityElement(children:.combine).accessibilityLabel(title)
                .accessibilityValue(Self.label(assertion.minutes))
        } else {
            Menu {
                Picker(title,selection:$assertion.minutes) {
                    ForEach(WorkAssertion.choices,id:\.self) { value in Text(Self.label(value)).tag(value) }
                }.labelsHidden()
            } label: { choice }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel(title).accessibilityValue(Self.label(assertion.minutes)).help(title)
        }
    }
}
