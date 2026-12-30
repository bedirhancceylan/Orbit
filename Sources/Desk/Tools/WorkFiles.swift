import SwiftUI
import UniformTypeIdentifiers
import ImageIO

enum WorkFileIndex {
    struct Entry:Equatable,Identifiable,Sendable {
        var path:String
        var size:Int64?
        var id:String {path}
    }
    struct Snapshot:Equatable {
        var source=""
        var entries=[Entry]()
        var newPaths=Set<String>()
        mutating func update(_ items:[Entry],source:String) {
            newPaths=self.source==source ? Set(items.map(\.path)).subtracting(entries.map(\.path)):[]
            self.source=source
            entries=items
        }
    }
    // The shelf is JSON-backed. Build the shared-name index from the same
    // snapshot as the visible rows, without decoding or scanning it per row.
    static func repeatedNames(in entries:[Entry])->Set<String> {
        guard entries.count>1 else{return []}
        var seen=Set<String>(),repeated=Set<String>()
        for entry in entries {
            let name=URL(fileURLWithPath:entry.path).lastPathComponent
            if !seen.insert(name).inserted {repeated.insert(name)}
        }
        return repeated
    }
    static func folder(_ path:String)throws->[Entry] {
        guard path.hasPrefix("/") else {throw CocoaError(.fileReadInvalidFileName)}
        let urls=try FileManager.default.contentsOfDirectory(at:URL(fileURLWithPath:path),
                    includingPropertiesForKeys:[.fileSizeKey,.isDirectoryKey,.isSymbolicLinkKey],options:[.skipsHiddenFiles])
        return urls.sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}
            .map {url in
                let flags=try? url.resourceValues(forKeys:[.fileSizeKey,.isDirectoryKey,.isSymbolicLinkKey])
                let file=flags?.isDirectory==false && flags?.isSymbolicLink==false
                // Preserve the selected root spelling when Foundation returns
                // a canonical alias (for example /private/var versus /var).
                let child=URL(fileURLWithPath:path).appendingPathComponent(url.lastPathComponent)
                return Entry(path:child.path,size:file ? flags?.fileSize.map(Int64.init):nil)
            }
    }
    static func photos(_ path:String)throws->[String] {
        guard path.hasPrefix("/") else {throw CocoaError(.fileReadInvalidFileName)}
        let root=URL(fileURLWithPath:path)
        let flags=try root.resourceValues(forKeys:[.isDirectoryKey])
        if flags.isDirectory != true {return [path]}
        return try folder(path).compactMap {item in
            let url=URL(fileURLWithPath:item.path)
            guard UTType(filenameExtension:url.pathExtension)?.conforms(to:.image)==true,
                  let info=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),
                  info.isRegularFile==true,info.isSymbolicLink==false else{return nil}
            return item.path
        }
    }
    static func thumbnail(_ file:String)->CGImage? {
        let url=URL(fileURLWithPath:file)
        guard file.hasPrefix("/"),let values=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),
              values.isRegularFile==true,values.isSymbolicLink==false,
              let source=CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary)
        else{return nil}
        let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,
                      kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1280,
                      kCGImageSourceShouldCacheImmediately:true]
        return CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary)
    }
    static func application(_ url:URL)->Bool {
        guard url.isFileURL,url.pathExtension.lowercased()=="app",
              let values=try? url.resourceValues(forKeys:[.isDirectoryKey,.isApplicationKey]),
              values.isDirectory==true,values.isApplication==true,
              let bundle=Bundle(url:url),bundle.object(forInfoDictionaryKey:"CFBundlePackageType") as? String=="APPL",
              let executable=bundle.executableURL?.resolvingSymlinksInPath(),
              executable.path.hasPrefix(url.resolvingSymlinksInPath().path+"/Contents/MacOS/"),
              FileManager.default.isExecutableFile(atPath:executable.path) else{return false}
        return true
    }
    static func inserting(_ urls:[URL],into list:[String],apps:Bool)->[String] {
        var result=list,seen=Set(list)
        for url in urls where url.isFileURL && (!apps || application(url)) {
            let path=url.standardizedFileURL.path
            if seen.insert(path).inserted {result.append(path)}
        }
        return result
    }
}

struct WorkPhotoMotion:Equatable {
    let interval:Int
    let count:Int
    let visible:Bool
    let paused:Bool
    let reduced:Bool
    var available:Bool {count>1 && [10,30,120].contains(interval)}
    var canAdvance:Bool {available && visible && !paused && !reduced}
}

struct WorkPhotos:View {
    @ObservedObject var tile:Tile
    @State private var paths:[String]
    @State private var current:Int
    @State private var selected:String?
    @State private var photo:CGImage?
    @State private var state:Phase
    @State private var visible=false
    @State private var shield=Set<String>()
    @State private var revision=UUID()
    @Environment(\.accessibilityReduceMotion) private var reduced
    init(tile:Tile) {
        self.tile=tile
        let sample=tile.showsExample ? CardSamples.photo:nil
        _photo=State(initialValue:sample)
        _paths=State(initialValue:sample==nil ? []:(1...12).map{"/\($0).jpg"})
        _current=State(initialValue:sample==nil ? 0:2)
        _state=State(initialValue:sample==nil ? .unselected:.ready)
    }
    private enum Phase {case unselected,loading,failed,empty,ready}
    private struct Load:Equatable {let source:String;let revision:UUID;let live:Bool}
    private struct Selection:Equatable {let load:Load;let path:String?}
    private var source:String {tile.options["source"] ?? ""}
    private var load:Load {Load(source:source,revision:revision,live:visible && shield.isEmpty && !tile.isPreview)}
    private var path:String? {paths.indices.contains(current) ? paths[current]:nil}
    private var motion:WorkPhotoMotion {
        WorkPhotoMotion(interval:Int(tile.options["period"] ?? "0") ?? 0,count:paths.count,visible:load.live,
                        paused:tile.motionPaused,reduced:reduced)
    }
    private var fit:Bool {tile.options["photoFit"]=="1"}
    var body:some View {
        VStack(spacing:9) {
            HStack {
                Text(orbitText("Fotoğraflar","Photos")).workType(18,WorkInk.white,.bold)
                Spacer()
                Picker(orbitText("Geçiş","Advance"),selection:tile.workOption("period","0")) {
                    Text(orbitText("Elle","Manual")).tag("0")
                    ForEach(["10","30","120"],id:\.self){Text($0+orbitText(" sn"," s")).tag($0)}
                }.fixedSize().labelsHidden().widgetInput()
                WorkButton(source.isEmpty ? orbitText("Seç","Choose"):orbitText("Yeniden seç","Choose again"),
                           symbol:"folder",iconOnly:state == .ready) {
                    guard let url=workChoose([.image],folders:true).first else{return}
                    photo=nil
                    paths=[]
                    selected=nil
                    tile.options["source"]=url.path
                    revision=UUID()
                }
            }
            if let photo,let path {
                GeometryReader {space in
                    Image(photo,scale:1,label:Text(URL(fileURLWithPath:path).lastPathComponent)).resizable().interpolation(.high)
                        .aspectRatio(contentMode:fit ? .fit:.fill)
                        .frame(width:space.size.width,height:space.size.height)
                        .clipShape(RoundedRectangle(cornerRadius:16,style:.continuous))
                        .workArrival()
                }
            } else {
                Spacer(minLength:0)
                if state == .loading {ProgressView().controlSize(.small)}
                else {
                    WorkInputDrawing(kind:.photos)
                    Text(message).workType(15,WorkInk.gray)
                }
                Spacer(minLength:0)
            }
            if !paths.isEmpty {
                HStack(spacing:9) {
                    WorkButton(orbitText("Önceki","Previous"),symbol:"chevron.left",iconOnly:true){advance(-1)}
                        .disabled(paths.count<2)
                    Text("\(current+1) / \(paths.count)").workType(14).monospacedDigit()
                    WorkButton(orbitText("Sonraki","Next"),symbol:"chevron.right",iconOnly:true){advance(1)}
                        .disabled(paths.count<2)
                    Spacer()
                    WorkButton(fit ? orbitText("Doldur","Fill"):orbitText("Sığdır","Fit"),
                               symbol:fit ? "arrow.up.left.and.arrow.down.right":"arrow.down.right.and.arrow.up.left",
                               iconOnly:true){tile.options["photoFit"]=fit ? "0":"1"}
                    WorkButton(orbitText("Aç","Open"),symbol:"arrow.up.right"){
                        guard let path,FileManager.default.isReadableFile(atPath:path),
                              NSWorkspace.shared.open(URL(fileURLWithPath:path)) else{clear();state = .failed;return}
                    }.disabled(photo==nil)
                }
            }
        }
        .background {if !tile.isPreview {MeterVisibility(visible:$visible)}}
        .onChange(of:motion.available,initial:true){_,value in if !tile.isPreview {tile.motionAvailable=value}}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)){_ in shield.insert("sleep");clear()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in shield.remove("sleep")}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in shield.insert("user");clear()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)){_ in shield.remove("user")}
        .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))){_ in shield.insert("lock");clear()}
        .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsUnlocked"))){_ in shield.remove("lock")}
        .onDisappear{clear();tile.motionAvailable=false}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
            if load.live,!source.isEmpty {revision=UUID()}
        }
        .task(id:load) {
            guard !tile.isPreview else{return}
            let key=load
            clear()
            guard key.live,!key.source.isEmpty else{state = .unselected;return}
            state = .loading
            let files=await Task.detached(priority:.utility){try? WorkFileIndex.photos(key.source)}.value
            guard !Task.isCancelled,key==load else{return}
            guard let files else{state = .failed;return}
            paths=files
            current=files.firstIndex(where:{$0==selected}) ?? 0
            if files.isEmpty {state = .empty}
        }
        .task(id:Selection(load:load,path:path)) {
            let key=load
            guard key.live,let file=path else{return}
            if selected != file {photo=nil;state = .loading}
            let image=await Task.detached(priority:.utility){WorkFileIndex.thumbnail(file)}.value
            guard !Task.isCancelled,key==load,path==file else{return}
            selected=file
            photo=image
            state=image==nil ? .failed:.ready
        }
        .task(id:motion) {
            let config=motion
            guard config.canAdvance else{return}
            while !Task.isCancelled {
                do {try await Task.sleep(for:.seconds(config.interval))} catch{return}
                guard config==motion,!Task.isCancelled else{return}
                advance(1)
            }
        }
    }
    private var message:String {
        switch state {
        case .empty:return orbitText("Bu klasörde desteklenen görsel yok.","No supported photos in this folder.")
        case .failed:return orbitText("Görsel okunamadı.","Couldn’t read the photo.")
        default:return orbitText("Bir fotoğraf veya klasör seç.","Choose a photo or folder.")
        }
    }
    private func clear() {
        guard !tile.isPreview else{return}
        paths=[]
        current=0
        photo=nil
    }
    private func advance(_ delta:Int) {
        guard !paths.isEmpty else{return}
        current=(current+paths.count+delta)%paths.count
        if let path,!FileManager.default.isReadableFile(atPath:path) {
            photo=nil
            state = .failed
        }
    }
}

struct WorkFiles:View {
    @ObservedObject var tile:Tile
    @State private var listing:WorkFileIndex.Snapshot
    @State private var issue:Problem?
    @State private var missing:String?
    @State private var running=Set<String>()
    @State private var opening=Set<String>()
    @State private var highlighted=false
    @State private var visible=false
    @State private var revision=UUID()
    init(tile:Tile) {
        self.tile=tile
        let sample=tile.showsExample && tile.kind == .folder ? tile.options["source"]:nil
        _listing=State(initialValue:sample.map(CardSamples.folder) ?? .init())
    }
    private enum Problem {
        case access,invalidApp,failed,missing,duplicate
        var label:String {
            switch self {
            case .access:return orbitText("Klasöre erişilemiyor.","Folder inaccessible.")
            case .invalidApp:return orbitText("Bir uygulama paketi seç.","Choose an application bundle.")
            case .failed:return orbitText("Öğe açılamadı.","Couldn’t open the item.")
            case .missing:return orbitText("Öğe bulunamadı.","Item unavailable.")
            case .duplicate:return orbitText("Bu öğe zaten listede.","Already in the list.")
            }
        }
    }
    private struct Source:Equatable {
        let path:String
        let revision:UUID
        let visible:Bool
    }
    private var apps:Bool {tile.kind == .apps}
    private var folder:Bool {tile.kind == .folder}
    private var source:String {tile.options["source"] ?? ""}
    private var key:Source {Source(path:source,revision:revision,visible:visible && !tile.isPreview)}
    private var entries:[WorkFileIndex.Entry] {
        if folder {return listing.source==source ? listing.entries:[]}
        return tile.workItems.map{WorkFileIndex.Entry(path:$0)}
    }
    private var title:String {
        if folder {return source.isEmpty ? orbitText("Klasör","Folder"):URL(fileURLWithPath:source).lastPathComponent}
        return apps ? orbitText("Uygulamalar","Apps"):orbitText("Dosya rafı","File shelf")
    }

    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(title).workType(19,WorkInk.white,.bold).truncationMode(.middle)
                Spacer(minLength:2)
                if folder,!source.isEmpty {
                    WorkButton(orbitText("Finder’da aç","Open in Finder"),symbol:"folder",iconOnly:true){
                        guard FileManager.default.isReadableFile(atPath:source),
                              NSWorkspace.shared.open(URL(fileURLWithPath:source)) else{issue = .access;return}
                    }
                }
                WorkButton(addTitle,WorkInk.ice,symbol:folder ? "folder.badge.plus":"plus"){choose()}
            }
            if let issue {
                HStack {
                    Text(issue.label).workType(13,WorkInk.ember)
                    Spacer()
                    if let missing,!folder {
                        WorkButton(orbitText("Yeniden seç","Choose again")){replace(missing)}
                    }
                }
            }
            let rows=entries
            if rows.isEmpty {
                Spacer()
                if issue==nil {
                    WorkInputDrawing(kind:tile.kind,active:highlighted && !folder).frame(maxWidth:.infinity)
                    Text(emptyText).workType(16,WorkInk.white).frame(maxWidth:.infinity)
                }
                Spacer()
            } else {
                let repeated=folder ? Set<String>():WorkFileIndex.repeatedNames(in:rows)
                ScrollView {
                    LazyVStack(spacing:7) {
                        ForEach(rows){entry in row(entry,repeated:repeated)}
                    }.padding(.trailing,5)
                }.widgetInput(scrollOnly:true)
                Text(String(rows.count)+orbitText(" öğe",rows.count==1 ? " item":" items"))
                    .workType(13,WorkInk.gray).monospacedDigit()
            }
        }
        .background {if !tile.isPreview {MeterVisibility(visible:$visible)}}
        .overlay(RoundedRectangle(cornerRadius:14).stroke(WorkInk.ice.opacity(highlighted && !folder ? 1:0),lineWidth:2)
            .allowsHitTesting(false))
        .onDrop(of:[.fileURL],isTargeted:$highlighted){providers in
            guard !tile.isPreview,!folder else{return false}
            for provider in providers {
                _=provider.loadObject(ofClass:URL.self){url,_ in
                    guard let url,url.isFileURL else{return}
                    DispatchQueue.main.async {append([url])}
                }
            }
            return true
        }
        .task(id:key) {
            let selection=key
            guard selection.visible else{return}
            if apps {refreshRunning();return}
            guard folder,!selection.path.isEmpty else{return}
            while !Task.isCancelled {
                let items=await Task.detached(priority:.utility){try? WorkFileIndex.folder(selection.path)}.value
                guard !Task.isCancelled,key==selection else{return}
                if let items {
                    listing.update(items,source:selection.path)
                    issue=nil
                } else {
                    listing = .init()
                    issue = .access
                }
                do {try await Task.sleep(for:.seconds(5))} catch{return}
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didLaunchApplicationNotification)){_ in refreshRunning()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didTerminateApplicationNotification)){_ in refreshRunning()}
        .onDisappear {revision=UUID();visible=false}
    }

    private var addTitle:String {
        if folder {return source.isEmpty ? orbitText("Klasör seç","Choose folder"):orbitText("Yeniden seç","Choose again")}
        return orbitText("Ekle","Add")
    }
    private var emptyText:String {
        if folder {
            if source.isEmpty {return orbitText("Bir klasör seç.","Choose a folder.")}
            if listing.source != source {return orbitText("Klasör okunuyor…","Reading folder…")}
            return orbitText("Klasör boş.","Folder is empty.")
        }
        return apps ? orbitText("Uygulama ekle veya buraya bırak.","Add or drop an app here."):
            orbitText("Dosya ekle veya buraya bırak.","Add or drop files here.")
    }
    private func row(_ entry:WorkFileIndex.Entry,repeated:Set<String>)->some View {
        let path=entry.path,url=URL(fileURLWithPath:path)
        let sameName=repeated.contains(url.lastPathComponent)
        let recent=folder && listing.newPaths.contains(path)
        return HStack(spacing:6) {
            Button {open(path)} label:{
                HStack(spacing:7) {
                    Image(nsImage:icon(path)).resizable().interpolation(.high).frame(width:32,height:32)
                    VStack(alignment:.leading,spacing:2) {
                        Text(apps ? url.deletingPathExtension().lastPathComponent:url.lastPathComponent)
                            .workType(15,recent ? WorkInk.mint:WorkInk.white,.semibold)
                            .truncationMode(.middle)
                            .workReading(recent,numeric:false)
                        if sameName {Text(url.deletingLastPathComponent().lastPathComponent).workType(12,WorkInk.gray)}
                    }
                    Spacer(minLength:1)
                    if apps,running.contains(path) {
                        Circle().fill(WorkInk.mint).frame(width:7,height:7)
                            .accessibilityLabel(orbitText("Açık","Running"))
                    }
                    if let size=entry.size {
                        Text(ByteCountFormatter.string(fromByteCount:size,countStyle:.file)).workType(12,WorkInk.gray)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(ClockPressure()).disabled(opening.contains(path)).help(url.lastPathComponent)
            WorkButton(orbitText("Finder’da göster","Show in Finder"),symbol:"folder",iconOnly:true){reveal(path)}
            if !folder {
                WorkButton(orbitText("Listeden çıkar","Remove from list"),symbol:"xmark",iconOnly:true) {
                    tile.workItems=tile.workItems.filter{$0 != path}
                    issue=nil
                    missing=nil
                }
            }
            Image(systemName:"line.3.horizontal").frame(width:28,height:30).foregroundStyle(WorkInk.gray)
                .contentShape(Rectangle())
                .onDrag {NSItemProvider(object:url as NSURL)}
                .widgetInput().accessibilityLabel(orbitText("Dışarı sürükle","Drag out"))
        }
        .padding(.horizontal,6).padding(.vertical,7)
        .background(WorkInk.plate,in:RoundedRectangle(cornerRadius:12))
    }
    // An example names files that do not exist. Its icons come from the type.
    private func icon(_ path:String)->NSImage {
        if tile.showsExample,!apps {
            return NSWorkspace.shared.icon(for:UTType(filenameExtension:URL(fileURLWithPath:path).pathExtension) ?? .data)
        }
        return NSWorkspace.shared.icon(forFile:path)
    }
    private func choose() {
        if folder {
            guard let url=workChoose([],folders:true).first else{return}
            tile.options["source"]=url.path
            revision=UUID()
            issue=nil
        } else {append(workChoose(apps ? [.applicationBundle]:[.item],folders:!apps,multiple:true))}
    }
    private func append(_ urls:[URL]) {
        guard !urls.isEmpty,!tile.isPreview else{return}
        let list=WorkFileIndex.inserting(urls,into:tile.workItems,apps:apps)
        issue=apps && urls.contains(where:{!WorkFileIndex.application($0)}) ? .invalidApp:nil
        missing=nil
        if list != tile.workItems {tile.workItems=list}
        refreshRunning()
    }
    private func replace(_ path:String) {
        var list=tile.workItems
        guard let index=list.firstIndex(of:path),
              let picked=workChoose(apps ? [.applicationBundle]:[.item],folders:!apps).first else{return}
        guard !apps || WorkFileIndex.application(picked) else{issue = .invalidApp;return}
        let target=picked.standardizedFileURL.path
        guard path==target || !list.contains(target) else{issue = .duplicate;return}
        list[index]=target
        tile.workItems=list
        issue=nil
        missing=nil
        refreshRunning()
    }
    private func refreshRunning() {
        guard apps,key.visible,!tile.workItems.isEmpty else{return}
        let watched=Set(tile.workItems)
        running=Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleURL?.path)).intersection(watched)
    }
    private func reveal(_ path:String) {
        guard !tile.isPreview,path.hasPrefix("/"),FileManager.default.fileExists(atPath:path)
        else{issue = .missing;missing=path;return}
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:path)])
    }
    private func open(_ path:String) {
        guard !tile.isPreview,!opening.contains(path) else{return}
        let url=URL(fileURLWithPath:path)
        guard path.hasPrefix("/"),FileManager.default.fileExists(atPath:path),!apps || WorkFileIndex.application(url)
        else{issue = .missing;missing=path;return}
        issue=nil
        missing=nil
        if !apps {
            if !NSWorkspace.shared.open(url) {issue = .failed}
            return
        }
        if let app=NSWorkspace.shared.runningApplications.first(where:{$0.bundleURL?.path==path}) {
            if !app.activate(options:[]) {issue = .failed}
            return
        }
        opening.insert(path)
        let config=NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance=false
        NSWorkspace.shared.openApplication(at:url,configuration:config){_,error in
            DispatchQueue.main.async {
                opening.remove(path)
                if error != nil {issue = .failed}
                refreshRunning()
            }
        }
    }
}
