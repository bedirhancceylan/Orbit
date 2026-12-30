import SwiftUI
import UniformTypeIdentifiers

struct WorkReadingQueue {
    struct Removal:Equatable,Identifiable {
        let id=UUID()
        let url:String
        let index:Int
        func restoring(_ current:[String])->[String] {
            guard !current.contains(url) else{return current}
            var values=current
            values.insert(url,at:min(index,values.count))
            return values
        }
    }
    static func endpoint(_ value:String)->URL? {
        guard value.count<=8192,!value.contains(where:\.isWhitespace),!value.contains("\\"),
              let url=URL(string:value,encodingInvalidCharacters:false),
              ["http","https"].contains(url.scheme?.lowercased() ?? ""),
              url.host?.isEmpty==false,url.user==nil,url.password==nil,
              (1...65535).contains(url.port ?? 443) else{return nil}
        return url
    }
    static func subtitle(_ value:String)->String {
        guard let url=endpoint(value),let components=URLComponents(url:url,resolvingAgainstBaseURL:false)
        else{return value}
        let path=components.percentEncodedPath.isEmpty ? "/":components.percentEncodedPath
        let query=components.percentEncodedQuery.map{"?"+$0} ?? ""
        let fragment=components.percentEncodedFragment.map{"#"+$0} ?? ""
        return path+query+fragment
    }
}

enum WorkShortcut {
    static func allowed(_ name:String,count:Int,home:Bool)->Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !name.contains(where:\.isNewline)
            && count<(home ? 6:12)
    }

    // The list is read only after the user confirms the named shortcut. A
    // missing or ambiguous name never falls through to running by name.
    static func identifier(for name:String,in listing:String)->UUID? {
        var ids=[UUID]()
        for line in listing.split(whereSeparator:\.isNewline) {
            let text=String(line)
            guard text.hasSuffix(")"),let tail=text.range(of:" (",options:.backwards) else{return nil}
            let raw=String(text[tail.upperBound...].dropLast())
            guard let id=UUID(uuidString:raw) else{return nil}
            if text[..<tail.lowerBound]==name {ids.append(id)}
        }
        return ids.count==1 ? ids.first:nil
    }
    static func find(_ name:String) async ->UUID? {
        await Task.detached(priority:.userInitiated) {
            let process=Process()
            process.executableURL=URL(fileURLWithPath:"/usr/bin/shortcuts")
            process.arguments=["list","--show-identifiers"]
            process.standardInput=FileHandle.nullDevice
            process.standardError=FileHandle.nullDevice
            let pipe=Pipe()
            process.standardOutput=pipe
            do {try process.run()} catch {return nil}
            DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+12){
                if process.isRunning {process.terminate()}
            }
            let output=pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus==0,let list=String(data:output,encoding:.utf8) else{return nil}
            return identifier(for:name,in:list)
        }.value
    }

    static func run(_ id:UUID) async ->Bool {
        guard !Task.isCancelled else{return false}
        let process=Process()
        process.executableURL=URL(fileURLWithPath:"/usr/bin/shortcuts")
        process.arguments=["run",id.uuidString]
        process.standardInput=FileHandle.nullDevice
        process.standardError=FileHandle.nullDevice
        process.standardOutput=FileHandle.nullDevice
        return await withCheckedContinuation {done in
            process.terminationHandler={task in done.resume(returning:task.terminationStatus==0)}
            do {try process.run()} catch {done.resume(returning:false)}
        }
    }
}

struct WorkLinks:View {
    @ObservedObject var tile:Tile
    @State private var draft=""
    @State private var selected:String?
    @State private var pending:String?
    @State private var running:String?
    @State private var feedback:Status?
    @State private var undo:WorkReadingQueue.Removal?
    @State private var highlighted=false
    @State private var page=0
    @State private var confirmed=[String:UUID]()
    private var reading:Bool {tile.kind == .reading}
    private var home:Bool {tile.kind == .home}
    private var items:[String] {tile.workItems}
    private var title:String {
        if reading {return orbitText("Okuma listesi","Reading list")}
        return home ? orbitText("Ev kestirmeleri","Home shortcuts"):orbitText("Kestirmeler","Shortcuts")
    }
    private enum Status {
        case invalid,full,choose,sent,failed
        var message:String {
            switch self {
            case .invalid:return orbitText("Geçerli bir web adresi gir.","Enter a valid web address.")
            case .full:return orbitText("Liste dolu.","List is full.")
            case .choose:return orbitText("Kestirme eşleşmedi. Yeniden seç.","No unique match. Choose again.")
            case .sent:return orbitText("Kestirme çalıştırıldı.","Shortcut ran.")
            case .failed:return orbitText("Açılamadı. Yeniden dene.","Couldn’t open. Try again.")
            }
        }
    }
    private var pageSize:Int {home ? 6:4}
    private var pages:Int {max(1,(items.count+pageSize-1)/pageSize)}

    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(title).workType(19,WorkInk.white,.bold)
                Spacer()
                Text(String(items.count)+(reading ? "":" / \(home ? 6:12)")).workType(14,WorkInk.gray).monospacedDigit()
            }
            HStack(spacing:6) {
                TextField(reading ? "https://…":orbitText("Kestirmenin tam adı","Exact shortcut name"),text:$draft)
                    .textFieldStyle(.roundedBorder).disableAutocorrection(true).widgetInput().textEntry()
                    .onSubmit {append(draft)}
                WorkButton(orbitText("Ekle","Add"),WorkInk.ice,symbol:"plus"){append(draft)}
                    .disabled(draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
            if let feedback {
                Text(feedback.message).workType(13,feedback == .sent ? WorkInk.mint:WorkInk.ember)
            }
            if items.isEmpty {
                Spacer()
                WorkInputDrawing(kind:tile.kind,active:reading && highlighted).frame(maxWidth:.infinity,alignment:.center)
                Text(reading ? orbitText("Bir bağlantı bırak veya adresini yaz.","Drop a link or enter its address."):
                     orbitText("Kestirmeler’deki adıyla ekle.","Use the name shown in Shortcuts.")).workType(16,WorkInk.white).frame(maxWidth:.infinity,alignment:.center)
                Spacer()
            } else if reading {readingList}
            else {commands}
            if let undo {
                HStack {
                    Text(orbitText("Okundu","Read")).workType(13,WorkInk.mint)
                    Spacer()
                    WorkButton(orbitText("Geri al","Undo"),symbol:"arrow.uturn.backward") {
                        tile.workItems=undo.restoring(items)
                        selected=undo.url
                        self.undo=nil
                    }
                }.task(id:undo.id) {
                    do {try await Task.sleep(for:.seconds(6))} catch{return}
                    if self.undo?.id==undo.id {self.undo=nil}
                }
            }
        }
        .overlay(RoundedRectangle(cornerRadius:12).stroke(WorkInk.ice.opacity(highlighted && reading ? 1:0),lineWidth:2)
            .allowsHitTesting(false))
        .onDrop(of:[.url],isTargeted:$highlighted){providers in
            guard reading,!tile.isPreview else{return false}
            for provider in providers {
                _=provider.loadObject(ofClass:URL.self){url,_ in
                    guard let url else{return}
                    DispatchQueue.main.async {append(url.absoluteString)}
                }
            }
            return true
        }
        .alert(orbitText("Kestirme çalıştırılsın mı?","Run shortcut?"),
               isPresented:Binding(get:{pending != nil},set:{if !$0 {pending=nil}}),presenting:pending){name in
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
            Button(orbitText("Çalıştır","Run")){if !tile.isPreview,running==nil {running=name}}
        } message:{name in Text("“\(name)”")}
        .task(id:running){
            guard let name=running,!tile.isPreview else{return}
            defer {if running==name {running=nil}}
            let target=await WorkShortcut.find(name)
            guard !Task.isCancelled,running==name,items.contains(name) else{return}
            guard let target,confirmed[name]==nil || confirmed[name]==target else {
                feedback = .choose
                return
            }
            confirmed[name]=target
            let success=await WorkShortcut.run(target)
            guard !Task.isCancelled,running==name else{return}
            feedback=success ? .sent:.failed
        }
        .workHideSensitive{pending=nil;running=nil;undo=nil}
        .onDisappear{running=nil;pending=nil;undo=nil}
    }
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var readingList:some View {
        ScrollViewReader {reader in
            ScrollView {
                LazyVStack(spacing:6) {
                    ForEach(items,id:\.self){entry in
                        let url=WorkReadingQueue.endpoint(entry)
                        HStack {
                            Button {
                                guard let url,NSWorkspace.shared.open(url) else{feedback = .failed;return}
                                feedback=nil
                                selected=entry
                            } label:{
                                HStack {
                                    Image(systemName:"book.closed.fill").foregroundStyle(WorkInk.violet)
                                        .font(.system(size:21))
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(url?.host ?? "—").workType(16,WorkInk.white,.semibold).truncationMode(.middle)
                                        Text(WorkReadingQueue.subtitle(entry)).workType(13,WorkInk.gray).truncationMode(.middle)
                                    }
                                    Spacer(minLength:3)
                                }.contentShape(Rectangle())
                            }.buttonStyle(ClockPressure()).help(entry)
                            WorkButton(orbitText("Okundu","Mark as read"),symbol:"checkmark.circle",iconOnly:true){
                                guard let index=items.firstIndex(of:entry) else{return}
                                undo = .init(url:entry,index:index)
                                var list=items
                                list.remove(at:index)
                                tile.workItems=list
                                selected=list.isEmpty ? nil:list[min(index,list.count-1)]
                            }
                        }
                        .padding(8).background(selected==entry ? WorkInk.violet.opacity(0.14):WorkInk.plate,
                                               in:RoundedRectangle(cornerRadius:12))
                        .id(entry).transition(reduced ? .identity:.opacity)
                    }
                }.padding(.trailing,4)
                    .animation(reduced ? nil:.easeOut(duration:0.18),value:items.count)
            }.widgetInput(scrollOnly:true)
                .onChange(of:selected){_,entry in if let entry {reader.scrollTo(entry)}}
        }
    }
    private var commands:some View {
        let columns=Array(repeating:GridItem(.flexible(),spacing:8),count:2)
        return VStack {
            Spacer(minLength:1)
            LazyVGrid(columns:columns,spacing:8) {
                ForEach(Array(items.dropFirst(page*pageSize).prefix(pageSize).enumerated()),id:\.element){i,name in
                    let tint=[WorkInk.mint,.orange,WorkInk.violet,WorkInk.ice,WorkInk.gold,WorkInk.pink][i]
                    HStack(spacing:3) {
                        Button {pending=name;feedback=nil} label:{
                            HStack(spacing:6) {
                                if running==name {ProgressView().controlSize(.small)}
                                else {Image(systemName:home ? "house.fill":"play.fill").foregroundStyle(tint)}
                                Text(name).workType(14,WorkInk.white,.semibold)
                                Spacer(minLength:1)
                            }.frame(height:43).contentShape(Rectangle())
                        }.buttonStyle(ClockPressure()).help(name)
                        WorkButton(orbitText("Kaldır","Remove"),symbol:"xmark",iconOnly:true){
                            tile.workItems=items.filter{$0 != name}
                            confirmed.removeValue(forKey:name)
                            page=min(page,pages-1)
                            feedback=nil
                        }
                    }
                    .padding(.horizontal,7).padding(.vertical,4)
                    .background(tint.opacity(0.13),in:RoundedRectangle(cornerRadius:13))
                    .disabled(running != nil)
                }
            }
            Spacer(minLength:1)
            if pages>1 {
                HStack {
                    WorkButton(orbitText("Önceki","Previous"),symbol:"chevron.left",iconOnly:true){page=max(0,page-1)}
                        .disabled(page==0)
                    Spacer()
                    Text("\(page+1) / \(pages)").workType(14,WorkInk.gray)
                    Spacer()
                    WorkButton(orbitText("Sonraki","Next"),symbol:"chevron.right",iconOnly:true){page=min(pages-1,page+1)}
                        .disabled(page>=pages-1)
                }
            }
        }
    }
    private func append(_ input:String) {
        let value=input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty,!tile.isPreview else{return}
        feedback=nil
        if reading,WorkReadingQueue.endpoint(value)==nil {feedback = .invalid;return}
        if let index=items.firstIndex(of:value) {
            selected=value
            page=index/pageSize
            draft=""
            return
        }
        if !reading,!WorkShortcut.allowed(value,count:items.count,home:home) {feedback = .full;return}
        tile.workItems=items+[value]
        selected=value
        page=pages-1
        draft=""
        if undo?.url==value {undo=nil}
    }
}
