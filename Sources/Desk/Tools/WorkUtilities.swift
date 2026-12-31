import SwiftUI
import IOKit.pwr_mgt

/// Memory only. Stop and lock never modify the system pasteboard.
struct WorkClipboardHistory {
    private(set) var active=false
    private(set) var items=[String]()
    private(set) var version=0
    mutating func start(at version:Int){active=true;self.version=version}
    mutating func clear(at version:Int){items=[];self.version=version}
    mutating func stop(){self=Self()}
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
    @State private var feedback:Bool?
    init(example:Bool=false) {
        self.example=example
        _history=State(initialValue:example ? CardSamples.clipboard:.init())
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(orbitText("Pano geçmişi","Clipboard history")).workType(18,WorkInk.white,.bold)
                Spacer()
                if history.active {
                    WorkButton(orbitText("Temizle","Clear"),symbol:"trash",iconOnly:true){
                        history.clear(at:NSPasteboard.general.changeCount)
                        feedback=nil
                    }
                    WorkButton(orbitText("Durdur","Stop"),symbol:"stop.fill"){stop()}
                }
            }
            if !history.active {
                Spacer()
                WorkInputDrawing(kind:.clipboard,height:84).frame(maxWidth:.infinity,alignment:.center)
                Text(orbitText("Başlattıktan sonra kopyaladığın son 20 metin bellekte kalır. Hassas bilgiler görünebilir.",
                               "The last 20 texts copied after you start are kept in memory. Sensitive content may appear."))
                    .font(.system(size:16,weight:.medium)).foregroundStyle(WorkInk.white)
                    .fixedSize(horizontal:false,vertical:true)
                    .multilineTextAlignment(.center).frame(maxWidth:.infinity,alignment:.center)
                Spacer()
                WorkButton(orbitText("İzlemeyi başlat","Start monitoring"),WorkInk.violet,symbol:"play.fill") {
                    history.start(at:NSPasteboard.general.changeCount)
                }
            } else if history.items.isEmpty {
                Spacer()
                Text(orbitText("Bir metin kopyala.","Copy some text.")).workType(17)
                Text(orbitText("Durdurunca geçmiş silinir.","Stopping clears the history.")).workType(14,WorkInk.gray)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:7) {
                        ForEach(history.items,id:\.self){item in
                            Button {
                                guard history.active,history.items.contains(item) else{return}
                                feedback=workCopyConfirmed(item)
                                history.start(at:NSPasteboard.general.changeCount)
                            } label:{
                                HStack {
                                    VStack(alignment:.leading,spacing:4) {
                                        Text(String(item.prefix(170))).font(.system(size:15,weight:.medium))
                                            .foregroundStyle(WorkInk.white).lineLimit(2).multilineTextAlignment(.leading)
                                        Text(String(item.count)+orbitText(" karakter",item.count==1 ? " character":" characters"))
                                            .workType(12,WorkInk.gray)
                                    }
                                    Spacer(minLength:8)
                                    Image(systemName:"doc.on.doc").foregroundStyle(WorkInk.violet)
                                        .workArrival()
                                }
                                .padding(9).background(WorkInk.plate,in:RoundedRectangle(cornerRadius:12))
                                .contentShape(Rectangle())
                            }.buttonStyle(ClockPressure()).privacySensitive()
                        }
                    }.padding(.trailing,4)
                }.widgetInput(scrollOnly:true)
            }
            if history.active {
                HStack {
                    Text("\(history.items.count) / 20").workType(13,WorkInk.gray).monospacedDigit()
                    Spacer()
                    if let feedback {
                        Text(feedback ? orbitText("Kopyalandı","Copied"):orbitText("Bu öğe atlandı.","Item skipped."))
                            .workType(13,WorkInk.gray)
                    }
                }
            }
        }
        .onDisappear {stop()}
        .workHideSensitive{stop()}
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
                feedback=history.receive(text,at:version,blocked:blocked) ? nil:false
            }
        }
    }
    private func stop(){history.stop();feedback=nil}
}

struct WorkSecret:View {
    @State private var secret:String
    @State private var length=20
    @State private var symbols=true
    @State private var shown=false
    @State private var copied=false
    @State private var maskID=UUID()
    // The example stays masked. No password is generated for it.
    init(example:Bool=false) {_secret=State(initialValue:example ? String(repeating:" ",count:20):"")}
    var body:some View {
        VStack(spacing:9) {
            HStack {
                Text(orbitText("Parola","Password")).workType(17,WorkInk.white,.bold)
                Spacer()
                Toggle(orbitText("Sembol","Symbols"),isOn:$symbols).fixedSize().widgetInput()
                Stepper("\(length)",value:$length,in:8...32).monospacedDigit().fixedSize()
                    .accessibilityLabel(orbitText("Uzunluk","Length")).widgetInput()
            }
            HStack {
                Group {
                    if secret.isEmpty {Text(orbitText("Üretilmedi","Not generated"))}
                    else if shown {Text(verbatim:secret)}
                    else {Text(String(repeating:"•",count:secret.count)).workArrival().id(maskID)}
                }.lineLimit(1).minimumScaleFactor(0.63).font(.system(size:18,weight:.medium,design:.monospaced))
                    .foregroundStyle(secret.isEmpty ? WorkInk.gray:WorkInk.gold).privacySensitive()
                Spacer(minLength:3)
                WorkButton(shown ? orbitText("Gizle","Hide"):orbitText("Göster","Show"),
                           symbol:shown ? "eye.slash":"eye",iconOnly:true){shown.toggle()}.disabled(secret.isEmpty)
            }.padding(.horizontal,9).padding(.vertical,6)
                .background(WorkInk.plate,in:RoundedRectangle(cornerRadius:12))
            HStack {
                WorkButton(orbitText("Üret","Generate"),WorkInk.gold,symbol:"key"){generate()}
                if !secret.isEmpty {
                    WorkButton(copied ? orbitText("Kopyalandı","Copied"):orbitText("Kopyala","Copy"),symbol:"doc.on.doc"){
                        guard !secret.isEmpty else{return}
                        copied=workCopyConfirmed(secret,privateText:true)
                        shown=false
                    }
                    Spacer()
                    WorkButton(orbitText("Unut","Forget"),symbol:"xmark",iconOnly:true){clear()}
                } else {
                    Spacer()
                    Text(orbitText("Yalnızca bellekte","Memory only")).workType(13,WorkInk.gray)
                }
            }
        }
        .onDisappear {clear()}
        .workHideSensitive{clear()}
        .onChange(of:length){_,_ in clear()}
        .onChange(of:symbols){_,_ in clear()}
        .task(id:shown){
            guard shown else{return}
            do {try await Task.sleep(for:.seconds(8))} catch{return}
            shown=false
        }
    }
    private func clear(){secret="";shown=false;copied=false}
    private func generate(){
        clear()
        let pool=Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"+(symbols ? "!@#$%&*+,-_?=":""))
        var random=SystemRandomNumberGenerator()
        let next=String((0..<length).compactMap{_ in pool.randomElement(using:&random)})
        if next.count==length {maskID=UUID();secret=next}
    }
}

struct WorkDiff: Identifiable, Equatable {
    let id: Int
    let token: String
    let change: Int

    static func compare(_ old: String, _ new: String, words: Bool) -> [Self]? {
        func tokens(_ text: String) -> [String] {
            if text.isEmpty { return [] }
            return words ? text.split(whereSeparator:\.isWhitespace).map(String.init)
                : text.components(separatedBy:"\n")
        }
        guard old.utf8.count + new.utf8.count <= 131_072 else { return nil }
        let left = tokens(old), right = tokens(new)
        guard left.count + right.count <= 1600 else { return nil }
        let changes = right.difference(from:left)
        let deleted = Set(changes.removals.compactMap { if case .remove(let offset,_,_) = $0 { return offset }; return nil })
        let inserted = Set(changes.insertions.compactMap { if case .insert(let offset,_,_) = $0 { return offset }; return nil })
        var rows = [Self]()
        var i = 0, j = 0
        while i < left.count || j < right.count {
            if deleted.contains(i) {
                rows.append(Self(id:rows.count,token:left[i],change:-1))
                i += 1
            } else if inserted.contains(j) {
                rows.append(Self(id:rows.count,token:right[j],change:1))
                j += 1
            } else if i < left.count, j < right.count {
                rows.append(Self(id:rows.count,token:left[i],change:0))
                i += 1
                j += 1
            } else { return nil }
        }
        return rows
    }
}

extension WorkDiff {
    static func changes(_ rows:[Self])->[Int] {
        var starts=[Int]()
        for (i,row) in rows.enumerated() where row.change != 0 && (i==0 || rows[i-1].change==0) {
            starts.append(row.id)
        }
        return starts
    }
}

struct WorkCompare:View {
    @State private var original=""
    @State private var new=""
    @State private var words=false
    @State private var blank=false
    @State private var exceeded=false
    @State private var rows:[WorkDiff]?
    @State private var request:UUID?
    init(example:Bool=false) {_rows=State(initialValue:example ? CardSamples.diff:nil)}
    private var oneBlank:Bool {original.isEmpty != new.isEmpty}
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(orbitText("Metin farkı","Text diff")).workType(18,WorkInk.white,.bold)
                Spacer()
                if rows != nil {
                    WorkButton(orbitText("Düzenle","Edit"),symbol:"pencil"){rows=nil}
                } else {
                    Picker(orbitText("Mod","Mode"),selection:$words) {
                        Text(orbitText("Satır","Lines")).tag(false)
                        Text(orbitText("Sözcük","Words")).tag(true)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize().widgetInput()
                }
            }
            if let rows {WorkDiffRows(rows:rows)}
            else {
                HStack(spacing:7) {
                    editor(orbitText("Önce","Before"),$original)
                    editor(orbitText("Sonra","After"),$new)
                }
                if oneBlank {
                    Toggle(orbitText("Boş alanı boş metin say","Treat the blank field as empty text"),isOn:$blank)
                        .widgetInput()
                }
                if exceeded {
                    Text(orbitText("En çok 1.600 satır veya sözcük ve 128 KB.","Up to 1,600 lines or words and 128 KB."))
                        .workType(13,WorkInk.ember)
                }
                HStack {
                    WorkButton(orbitText("Karşılaştır","Compare"),WorkInk.ice,symbol:"arrow.left.arrow.right"){
                        request=UUID()
                    }
                    .disabled((original.isEmpty && new.isEmpty) || (oneBlank && !blank))
                    Spacer()
                    if request != nil {ProgressView().controlSize(.small)}
                    WorkButton(orbitText("Sil","Clear"),symbol:"trash",iconOnly:true){
                        original="";new="";blank=false;exceeded=false
                    }
                }
            }
        }
        .disabled(request != nil)
        .onChange(of:oneBlank){_,_ in blank=false}
        .onChange(of:[original,new]){_,_ in exceeded=false}
        .task(id:request){
            guard let token=request else{return}
            let before=original,after=new,split=words
            let diff=await Task.detached(priority:.userInitiated){WorkDiff.compare(before,after,words:split)}.value
            guard !Task.isCancelled,request==token else{return}
            request=nil
            exceeded=diff==nil
            rows=diff
        }
        .onDisappear{request=nil}
    }
    private func editor(_ label:String,_ text:Binding<String>)->some View {
        VStack(alignment:.leading,spacing:5) {
            Text(label).workType(13,WorkInk.gray)
            TextEditor(text:text).font(.system(size:14,design:.monospaced))
                .scrollContentBackground(.hidden).widgetInput().padding(6)
                .background(WorkInk.plate,in:RoundedRectangle(cornerRadius:12))
                .accessibilityLabel(label)
        }
    }
}

struct WorkDiffRows:View {
    let rows:[WorkDiff]
    @State private var index=0
    @State private var all=false
    var body:some View {
        let starts=WorkDiff.changes(rows)
        ScrollViewReader {reader in
            VStack(alignment:.leading,spacing:9) {
                HStack {
                    Text(starts.isEmpty ? orbitText("Fark yok","No differences"):
                            "\(index+1) / \(starts.count)"+orbitText(" fark",starts.count==1 ? " change":" changes")).workType(15,WorkInk.mint,.semibold)
                            .monospacedDigit().workReading(index)
                    Spacer()
                    Toggle(orbitText("Tümünü göster","Show all"),isOn:$all).widgetInput()
                }
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:4) {
                        ForEach(rows.filter{all || $0.change != 0}){row in
                            let color:Color=row.change==0 ? WorkInk.gray:row.change>0 ? WorkInk.mint:WorkInk.pink
                            HStack(alignment:.top) {
                                Text(row.change==0 ? "·":row.change>0 ? "+":"−").foregroundStyle(color)
                                Text(row.token.isEmpty ? "↵":row.token).textSelection(.enabled).widgetInput()
                                    .foregroundStyle(WorkInk.white)
                                Spacer(minLength:0)
                            }
                            .font(.system(size:14,design:.monospaced)).padding(7)
                            .background(color.opacity(starts.indices.contains(index) && starts[index]==row.id ? 0.21:0.09),
                                        in:RoundedRectangle(cornerRadius:9))
                            .id(row.id)
                        }
                    }.padding(.trailing,6)
                }.widgetInput(scrollOnly:true)
                if !starts.isEmpty {
                    HStack(spacing:9) {
                        Text("+\(rows.filter{$0.change>0}.count)").workType(15,WorkInk.mint)
                        Text("−\(rows.filter{$0.change<0}.count)").workType(15,WorkInk.pink)
                        Spacer()
                        WorkButton(orbitText("Sonraki fark","Next change"),symbol:"chevron.down"){
                            index=(index+1)%starts.count
                            reader.scrollTo(starts[index],anchor:.top)
                        }.disabled(starts.count<2)
                    }
                }
            }
        }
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

    private func label(_ minutes:Int) -> String {
        minutes == 0 ? orbitText("Durdurana kadar","Until stopped") : OrbitFormat.current.minutes(minutes)
    }

    var body: some View {
        HStack(spacing:11) {
            Group {
                if let image = Self.screen { Image(nsImage:image).resizable() }
                else { Image(systemName:"display").resizable().scaledToFit() }
            }.frame(width:91,height:80)
                .overlay {
                    RoundedRectangle(cornerRadius:7,style:.continuous)
                        .stroke(colors.accent,lineWidth:2)
                        .frame(width:84,height:54).offset(y:-5)
                        .opacity(assertion.active ? 1:0)
                        .workReading(assertion.active,numeric:false)
                        .allowsHitTesting(false)
                }.accessibilityHidden(true)
            VStack(alignment:.leading,spacing:7) {
                Text(orbitText("Uyku seçenekleri","Sleep Controls"))
                    .font(.system(size:17,weight:.semibold))
                    .lineLimit(1).minimumScaleFactor(0.82)
                HStack(spacing:8) {
                    duration
                    Spacer(minLength:0)
                    if assertion.active && assertion.minutes == 0 {
                        Image(systemName:"infinity").font(.system(size:17,weight:.semibold))
                            .foregroundStyle(colors.accent)
                            .accessibilityLabel(orbitText("Durdurana kadar","Until stopped"))
                    } else if let end = assertion.end {
                        Text(end,style:.timer).font(.system(size:17,weight:.semibold))
                            .monospacedDigit().foregroundStyle(colors.accent)
                            .lineLimit(1).fixedSize()
                    }
                }
                Toggle(isOn:$assertion.display) {
                    Text(orbitText("Ekran da açık kalsın","Keep display on"))
                        .font(.system(size:13,weight:.medium))
                        .foregroundStyle(assertion.active ? colors.detail : colors.ink)
                        .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                }
                .toggleStyle(ScreenSwitch(colors:colors))
                .disabled(assertion.active)
                HStack(spacing:5) {
                    if assertion.failed {
                        Text(orbitText("Başlatılamadı","Couldn’t start"))
                            .font(.system(size:12,weight:.medium)).foregroundStyle(colors.error)
                            .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                    SleepControlAction(active:assertion.active,retry:assertion.failed) {
                        guard enabled else { return }
                        if assertion.active { assertion.stop() } else { assertion.start() }
                    }.frame(maxWidth:assertion.failed ? 108 : .infinity)
                }.padding(.top,10)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .foregroundStyle(colors.ink)
            .onDisappear { assertion.stop() }
    }

    private struct ScreenSwitch: ToggleStyle {
        let colors: SleepControlColors
        @Environment(\.isEnabled) private var enabled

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
        let locked = assertion.active || !enabled
        let choice = HStack(spacing:8) {
            let prefix = assertion.active || assertion.minutes == 0 ? "" : title+" · "
            Text(prefix+label(assertion.minutes)).lineLimit(1).font(.system(size:13,weight:.semibold)).monospacedDigit()
            Image(systemName:"chevron.down").font(.system(size:10,weight:.bold)).accessibilityHidden(true)
        }.foregroundStyle(assertion.active ? colors.detail : colors.ink)
            .padding(.horizontal,9).frame(height:28)
            .background(colors.plate,in:RoundedRectangle(cornerRadius:8,style:.continuous))
        if locked {
            choice.accessibilityElement(children:.combine).accessibilityLabel(title)
                .accessibilityValue(label(assertion.minutes))
        } else {
            Menu {
                Picker(title,selection:$assertion.minutes) {
                    ForEach(WorkAssertion.choices,id:\.self) { value in Text(label(value)).tag(value) }
                }.labelsHidden()
            } label: { choice }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(title).accessibilityValue(label(assertion.minutes)).help(title)
        }
    }
}
