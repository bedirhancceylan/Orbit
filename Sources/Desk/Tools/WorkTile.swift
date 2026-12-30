import SwiftUI
import UniformTypeIdentifiers

struct WorkTile: View {
    @ObservedObject var tile: Tile
    var body: some View {
        Group {
            switch tile.kind {
            case .note: WorkNote(tile: tile)
            case .quote: WorkQuotes(tile: tile)
            case .photos: WorkPhotos(tile: tile)
            case .apps, .dropZone, .folder: WorkFiles(tile: tile)
            case .shortcut, .home, .reading: WorkLinks(tile: tile)
            case .clipboard: WorkClipboard()
            case .calculator: WorkCalculator()
            case .convert: WorkConverter(tile: tile)
            case .password: WorkSecret()
            case .compare: WorkCompare()
            case .toolbox: WorkAwake()
            case .git: WorkGit(tile: tile)
            case .terminal: WorkPrompt(tile: tile)
            case .trash: WorkTrash()
            case .dropTools: WorkImages()
            case .reminders: WorkReminders()
            case .music: WorkMusic(tile: tile)
            default: EmptyView()
            }
        }
        .tint(tile.tint)
        .buttonStyle(.borderless)
        .disabled(tile.isPreview)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Tile {
    func workOption(_ key: String, _ fallback: String = "") -> Binding<String> {
        Binding(get: { self.options[key] ?? fallback }, set: { self.options[key] = $0 })
    }

    var workItems: [String] {
        get {
            guard let raw = options["workItems"] else { return [] }
            return (try? JSONDecoder().decode([String].self, from: Data(raw.utf8))) ?? []
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                options["workItems"] = String(decoding: data, as: UTF8.self)
            }
        }
    }
}

struct WorkHeading: View {
    var title: String
    var symbol: String
    init(_ title: String, _ symbol: String) { self.title = title; self.symbol = symbol }
    var body: some View {
        Label(title, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .font(.headline)
            .lineLimit(1)
    }
}

struct WorkGuide: View {
    var symbol: String
    var text: String
    init(_ symbol: String, _ text: String) { self.symbol = symbol; self.text = text }
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 36, weight: .light)).foregroundStyle(.tint)
            Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    func workCard(_ tint: Color = .primary, _ amount: Double = 0.065) -> some View {
        background(tint.opacity(amount), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

@MainActor
func workChoose(_ types: [UTType], folders: Bool = false, multiple: Bool = false) -> [URL] {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = folders
    panel.canChooseFiles = !types.isEmpty
    if !types.isEmpty { panel.allowedContentTypes = types }
    panel.allowsMultipleSelection = multiple
    panel.canCreateDirectories = false
    return panel.runModal() == .OK ? panel.urls : []
}

func workCopy(_ text: String, privateText: Bool = false) {
    _ = workCopyConfirmed(text, privateText: privateText)
}

func workCopyConfirmed(_ text: String, privateText: Bool = false) -> Bool {
    let board = NSPasteboard.general
    board.clearContents()
    if privateText {
        board.declareTypes([.string, .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType")], owner: nil)
        guard board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")),
              board.setData(Data(), forType: .init("org.nspasteboard.TransientType")) else { return false }
    }
    return board.setString(text, forType: .string)
}

struct WorkNote:View {
    @ObservedObject var tile:Tile
    @State private var current=0
    @State private var confirm=false
    @FocusState private var editing:Bool
    private let fonts:[Font.Design]=[.default,.rounded,.serif,.monospaced]
    private let papers:[Color]=[.rgb(0xffdc87),.rgb(0xc6e4fc),.rgb(0xb5efd2),.rgb(0xffc6dc),.rgb(0xe6e9ef)]
    private let ink=Color.rgb(0x252126)
    private var notes:[String] {let list=tile.workItems;return list.isEmpty ? [""]:list}
    private var selected:Int {min(current,notes.count-1)}
    private var paper:Int {
        let value=Int(tile.options["paper"] ?? "") ?? 0
        return papers.indices.contains(value) ? value:0
    }
    private var font:Font {
        let value=Int(tile.options["font"] ?? "") ?? 0
        let size=Int(tile.options["size"] ?? "") ?? 18
        return .system(size:[14,18,24,32].contains(size) ? CGFloat(size):18,
                       design:fonts[fonts.indices.contains(value) ? value:0])
    }

    var body:some View {
        VStack(spacing:9) {
            HStack(spacing:6) {
                if notes.count==1 {
                    Text(orbitText("Not","Note")).workType(19,WorkInk.white,.bold)
                    Spacer()
                } else {tabs}
                WorkButton(orbitText("Notu sil","Delete note"),symbol:"trash",iconOnly:true){confirm=true}
                    .disabled(notes.count==1 && notes[0].isEmpty)
                WorkButton(orbitText("Yeni not","New note"),WorkInk.gold,symbol:"plus",iconOnly:true){
                    var values=notes
                    values.append("")
                    tile.workItems=values
                    current=values.count-1
                    editing=true
                }
            }
            let index=selected
            TextEditor(text:Binding(get:{
                let values=notes
                return values.indices.contains(index) ? values[index]:""
            },set:{text in
                var values=notes
                guard values.indices.contains(index),values[index] != text else{return}
                values[index]=text
                tile.workItems=values
            }))
            .scrollContentBackground(.hidden)
            .focused($editing)
            .widgetInput()
            .font(font)
            .foregroundStyle(ink)
            .tint(.rgb(0x3f3c53))
            .environment(\.colorScheme,.light)
            .padding(12)
            .background(papers[paper].gradient,in:RoundedRectangle(cornerRadius:17,style:.continuous))
            .onExitCommand {editing=false}
            .accessibilityLabel(orbitText("Not","Note")+" \(index+1)")
            HStack(spacing:6) {
                if editing {formatMenu}
                else {palette}
                Spacer(minLength:2)
                let count=notes[index].count
                Text("\(count)"+orbitText(" karakter",count==1 ? " character":" characters")).workType(12,WorkInk.gray)
                    .monospacedDigit()
                if editing {
                    WorkButton(orbitText("Bitti","Done"),symbol:"checkmark",iconOnly:true){editing=false}
                }
            }.frame(height:30)
        }
        .alert(orbitText("Bu not silinsin mi?","Delete this note?"),isPresented:$confirm) {
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
            Button(orbitText("Sil","Delete"),role:.destructive) {
                var values=notes
                values.remove(at:selected)
                tile.workItems=values
                current=max(0,current-1)
            }
        }
    }

    private var currentWidth:CGFloat {notes.count==2 ? 117:78}
    private var tabs:some View {
        ScrollViewReader {reader in
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:6) {
                    let values=notes
                    ForEach(values.indices,id:\.self) {i in
                        let line=String(values[i].prefix(18)).split(whereSeparator:\.isNewline).first.map(String.init)
                        Button {current=i} label:{
                            Text(line ?? orbitText("Not","Note")+" \(i+1)")
                                .workType(13,i==selected ? ink:WorkInk.white,.semibold)
                                .padding(.horizontal,7).frame(width:currentWidth,height:29)
                                .background(i==selected ? papers[paper]:WorkInk.plate,in:Capsule())
                        }.buttonStyle(ClockPressure()).id(i)
                    }
                }
            }.widgetInput(scrollOnly:true)
                .onChange(of:current){_,index in reader.scrollTo(index)}
        }.frame(height:30)
    }
    private var palette:some View {
        HStack(spacing:1) {
            ForEach(papers.indices,id:\.self){i in
                Button {tile.options["paper"]=String(i)} label:{
                    Circle().fill(papers[i]).frame(width:15,height:15)
                        .overlay(Circle().strokeBorder(WorkInk.gray,lineWidth:1))
                        .padding(3).overlay(Circle().stroke(i==paper ? WorkInk.white:.clear,lineWidth:1.5))
                        .frame(width:28,height:28).contentShape(Rectangle())
                }.buttonStyle(ClockPressure()).accessibilityLabel(orbitText("Renk","Color")+" \(i+1)")
                    .accessibilityAddTraits(i==paper ? .isSelected:[])
            }
        }
    }
    private var formatMenu:some View {
        Menu {
            Picker(orbitText("Yazı tipi","Font"),selection:tile.workOption("font","0")) {
                let labels=[orbitText("Sistem","System"),orbitText("Yuvarlak","Rounded"),"Serif","Mono"]
                ForEach(labels.indices,id:\.self){i in Text(labels[i]).tag(String(i))}
            }
            Picker(orbitText("Boyut","Size"),selection:tile.workOption("size","18")) {
                ForEach(["14","18","24","32"],id:\.self){Text($0)}
            }
        } label:{
            Label(orbitText("Biçim","Format"),systemImage:"textformat.size").workType(13)
        }.fixedSize().menuStyle(.borderlessButton).widgetInput()
    }
}

enum WorkQuotePage {
    static func values(_ text:String,english:Bool)->[String] {
        let items=text.split(whereSeparator:\.isNewline).map(String.init)
            .filter{!$0.trimmingCharacters(in:.whitespaces).isEmpty}
        if !items.isEmpty {return items}
        return english ? [
            "What could you understand a little better today?",
            "What can you make time for today?",
            "When did you last try something new?",
            "How does the question look after a short walk?",
            "Which detail stands out when you step back?",
            "What did you discover today?"
        ]:[
            "Bugün neyi biraz daha iyi anlayabilirsin?",
            "Bugün neye zaman ayırabilirsin?",
            "En son ne zaman bir şeyi ilk kez denedin?",
            "Kısa bir yürüyüşten sonra aynı soruya nasıl bakarsın?",
            "Uzaklaşınca hangi ayrıntıyı fark ettin?",
            "Bugünün küçük keşfi neydi?"
        ]
    }
    static func index(period:String,offset:Int,count:Int,now:Date,calendar:Calendar = .autoupdatingCurrent)->Int {
        guard count>0 else{return 0}
        let day=calendar.ordinality(of:.day,in:.era,for:now) ?? 0
        let step=period=="Elle" ? 0:period=="Saatlik" ? day*24+calendar.component(.hour,from:now):day
        return (step%count+max(0,offset)%count)%count
    }
}

struct WorkQuotes:View {
    @ObservedObject var tile:Tile
    @State private var editing=false
    @State private var visible=false
    @State private var now=Date.now
    private var period:String {tile.options["period"] ?? "Günlük"}
    private var active:Bool {visible && !tile.isPreview && !editing && period != "Elle"}
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Image(systemName:"quote.opening").font(.title2).foregroundStyle(WorkInk.violet)
                Spacer(minLength:1)
                Picker(orbitText("Sıklık","Frequency"),selection:tile.workOption("period","Günlük")) {
                    Text(orbitText("Günlük","Daily")).tag("Günlük")
                    Text(orbitText("Saatlik","Hourly")).tag("Saatlik")
                    Text(orbitText("Elle","Manual")).tag("Elle")
                }.labelsHidden().fixedSize().widgetInput()
                WorkButton(editing ? orbitText("Bitti","Done"):orbitText("Düzenle","Edit"),
                           symbol:editing ? "checkmark":"pencil",iconOnly:true){editing.toggle()}
            }
            if editing {
                Text(orbitText("Her satıra bir söz yaz.","Write one quote per line.")).workType(12,WorkInk.gray)
                TextEditor(text:tile.workOption("quotes")).scrollContentBackground(.hidden)
                    .widgetInput().padding(5).background(WorkInk.plate,in:RoundedRectangle(cornerRadius:10))
            } else {
                let values=WorkQuotePage.values(tile.options["quotes"] ?? "",english:OrbitFormat.current.english)
                let offset=Int(tile.options["offset"] ?? "") ?? 0
                let line=values[WorkQuotePage.index(period:period,offset:offset,count:values.count,now:now)]
                Button {tile.options["offset"]=String((max(0,offset)%values.count+1)%values.count)} label:{
                    Text(line).font(.system(size:23,weight:.medium,design:.serif)).foregroundStyle(WorkInk.white)
                        .multilineTextAlignment(.leading).minimumScaleFactor(0.72).lineLimit(4)
                        .workReading(line,numeric:false)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(ClockPressure()).help(line).accessibilityHint(orbitText("Sonraki söz","Next quote"))
            }
        }
        .background {if !tile.isPreview {MeterVisibility(visible:$visible)}}
        .task(id:active ? period:"") {
            guard active else{return}
            while !Task.isCancelled {
                now = .now
                let unit:Calendar.Component=period=="Saatlik" ? .hour:.day
                guard let edge=Calendar.autoupdatingCurrent.dateInterval(of:unit,for:now)?.end else{return}
                do {try await Task.sleep(for:.seconds(max(1,edge.timeIntervalSince(now))))} catch {return}
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in now = .now}
    }
}
