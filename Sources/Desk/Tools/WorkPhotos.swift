import SwiftUI
import UniformTypeIdentifiers

struct WorkPhotoMotion:Equatable {
    let interval:Int
    let count:Int
    let visible:Bool
    let paused:Bool
    let reduced:Bool
    /// How often somebody turned to another photo. Each time begins a whole interval, so the chosen photo stays as long
    /// as any other.
    var turns=0
    var available:Bool {count>1 && [10,30,120].contains(interval)}
    var canAdvance:Bool {available && visible && !paused && !reduced}
}

struct WorkPhotos:View {
    /// For all photo cards together, so two of them never wait for the same share twice.
    private static let lists=DiskReader{try? WorkFileIndex.photos($0)}
    private static let pictures=DiskReader {file in
        let image=WorkFileIndex.thumbnail(file)
        return Picture(image:image,gone:image==nil && !FileReach.readable(file))
    }
    /// A damaged photo is there and is not read again. One that is gone may come back with its disk.
    private struct Picture {let image:CGImage?;let gone:Bool}
    @ObservedObject var tile:Tile
    @State private var paths:[String]
    @State private var current:Int
    @State private var selected:String?
    /// The source whose photos are in the list.
    @State private var listed:String?
    @State private var photo:CGImage?
    /// The last photo stays until the next one is read, so nothing flashes between the two.
    @State private var former:CGImage?
    /// Another photo, another number. The same one read again changes nothing.
    @State private var turn=0
    /// Counts the photos that a person asked for.
    @State private var turns=0
    /// From the side that a person asked for. A photo that follows by itself only fades in.
    @State private var way=PageWay()
    @State private var state:Phase
    @State private var visible=false
    @State private var shield=Set<String>()
    @State private var revision=UUID()
    /// Counts the times that a photo was there and its disk then gave no answer.
    @State private var attempt=0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workStill) private var still
    init(tile:Tile) {
        self.tile=tile
        let sample=tile.showsExample ? CardSamples.photo:nil
        _photo=State(initialValue:sample)
        _paths=State(initialValue:sample==nil ? []:(1...12).map{"/\($0).jpg"})
        _current=State(initialValue:sample==nil ? 0:2)
        _state=State(initialValue:sample==nil ? .unselected:.ready)
    }
    private enum Phase {case unselected,loading,failed,unreachable,empty,ready}
    private struct Load:Equatable {let source:String;let revision:UUID;let live:Bool}
    private struct Selection:Equatable {let load:Load;let path:String?;let attempt:Int}
    private var source:String {tile.options["source"] ?? ""}
    private var load:Load {Load(source:source,revision:revision,live:visible && shield.isEmpty && !tile.isPreview)}
    private var path:String? {paths.indices.contains(current) ? paths[current]:nil}
    private var motion:WorkPhotoMotion {
        WorkPhotoMotion(interval:Int(tile.options["period"] ?? "0") ?? 0,count:paths.count,visible:load.live,
                        paused:tile.motionPaused,reduced:reduced,turns:turns)
    }
    private var fit:Bool {tile.options["photoFit"]=="1"}
    private var shown:CGImage? {photo ?? (state == .loading ? former:nil)}
    /// Somebody pressed a button for the photo that comes.
    private var asked:Bool {way.side != 0}
    var body:some View {
        VStack(spacing:8) {
            HStack(spacing:8) {
                Text(orbitText("Fotoğraflar","Photos")).cardText(.title,WorkInk.white)
                Spacer(minLength:0)
                Picker(orbitText("Geçiş","Advance"),selection:tile.workOption("period","0")) {
                    Text(orbitText("Elle","Manual")).tag("0")
                    ForEach(["10","30","120"],id:\.self){Text($0+orbitText(" sn"," s")).tag($0)}
                }.fixedSize().labelsHidden().widgetInput()
                WorkButton(source.isEmpty ? orbitText("Seç","Choose"):orbitText("Yeniden seç","Choose again"),
                           symbol:"folder",iconOnly:state == .ready) {
                    guard let url=workChoose([.image],folders:true).first else{return}
                    photo=nil
                    former=nil
                    paths=[]
                    selected=nil
                    tile.options["source"]=url.path
                    revision=UUID()
                }
            }
            if let shown,let path {
                GeometryReader {space in
                    ZStack {
                        Image(shown,scale:1,label:Text((path as NSString).lastPathComponent)).resizable().interpolation(.high)
                            .aspectRatio(contentMode:fit ? .fit:.fill)
                            .frame(width:space.size.width,height:space.size.height)
                            .id(turn).transition(PagePassage(way:way))
                    }.frame(width:space.size.width,height:space.size.height)
                        .clipShape(RoundedRectangle(cornerRadius:WidgetSize.radius-CardLook.inset,style:.continuous))
                        .animation(CardLook.motion(.arrive,reduced:still || asked && NSApp?.currentEvent?.type == .keyDown),value:turn)
                        .overlay {slow}
                }.workArrival()
            } else {
                Spacer(minLength:0)
                if state == .loading {ProgressView().controlSize(.small)}
                else {
                    WorkInputDrawing(kind:.photos)
                    Text(message).cardText(.label,WorkInk.gray)
                }
                Spacer(minLength:0)
            }
            if !paths.isEmpty {
                HStack(spacing:8) {
                    WorkButton(orbitText("Önceki","Previous"),symbol:"chevron.left",iconOnly:true){advance(-1)}
                        .disabled(paths.count<2)
                    Text("\(current+1) / \(paths.count)").cardText(.label,WorkInk.gray)
                    WorkButton(orbitText("Sonraki","Next"),symbol:"chevron.right",iconOnly:true){advance(1)}
                        .disabled(paths.count<2)
                    Spacer()
                    WorkButton(fit ? orbitText("Doldur","Fill"):orbitText("Sığdır","Fit"),
                               symbol:fit ? "arrow.up.left.and.arrow.down.right":"arrow.down.right.and.arrow.up.left",
                               iconOnly:true){tile.options["photoFit"]=fit ? "0":"1"}
                    WorkButton(orbitText("Aç","Open"),symbol:"arrow.up.right"){
                        if let path {open(path)}
                    }.disabled(photo==nil)
                }
            }
        }
        .padding(CardLook.inset-WidgetSize.inset)
        .background {if !tile.isPreview {MeterVisibility(visible:$visible)}}
        .onChange(of:motion.available,initial:true){_,value in if !tile.isPreview {tile.motionAvailable=value}}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)){_ in shield.insert("sleep");clear()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in shield.remove("sleep")}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in shield.insert("user");clear()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)){_ in shield.remove("user")}
        .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))){_ in shield.insert("lock");clear()}
        .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsUnlocked"))){_ in shield.remove("lock")}
        .onDisappear{clear();tile.motionAvailable=false}
        // A share that macOS has connected again. Nothing asks for it before.
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didMountNotification)){note in
            let volume=(note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL)?.path
            if load.live,state == .failed || state == .unreachable,FileReach.disk(source)==volume {revision=UUID()}
        }
        .onReceive(NotificationCenter.default.orbitVisits){_ in
            if load.live,!source.isEmpty {revision=UUID()}
        }
        .task(id:load) {
            guard !tile.isPreview else{return}
            let key=load
            // A visit reads the same source again. Its photo stays meanwhile, and so does the one that the click asked for.
            if !key.live || key.source != listed {clear()}
            guard key.live,!key.source.isEmpty else{state = .unselected;return}
            if paths.isEmpty {state = .loading}
            guard let files=await Self.lists.readWhenBack(key.source,late:{if key==load {lose(key.source)}},empty:{$0==nil}),
                  !Task.isCancelled,key==load else{return}
            guard let files else{clear();state = .failed;return}
            let place=WorkFileIndex.place(of:path ?? selected,in:files)
            listed=key.source
            paths=files
            current=place
            if files.isEmpty {clear();state = .empty}
            // The photo can have been lost with its disk, while nothing about its place has changed.
            if photo==nil {attempt += 1}
        }
        .task(id:Selection(load:load,path:path,attempt:attempt)) {
            let key=load
            guard key.live,let file=path else{return}
            if selected != file {
                former=photo ?? former
                photo=nil
                state = .loading
            }
            guard let found=await Self.pictures.readWhenBack(file,late:{if key==load,path==file {lose(file)}},empty:{$0.gone}),
                  !Task.isCancelled,key==load,path==file else{return}
            if selected != file {turn+=1}
            selected=file
            photo=found.image
            former=nil
            state=found.image==nil ? .failed:.ready
        }
        .task(id:motion) {
            let config=motion
            guard config.canAdvance else{return}
            while !Task.isCancelled {
                do {try await Task.sleep(for:.seconds(config.interval))} catch{return}
                guard config==motion,!Task.isCancelled else{return}
                advance(1,asked:false)
            }
        }
    }
    private var message:String {
        switch state {
        case .empty:return orbitText("Bu klasörde desteklenen görsel yok.","No supported photos in this folder.")
        case .failed:return orbitText("Görsel okunamadı.","Couldn’t read the photo.")
        case .unreachable:return orbitText("Görsele ulaşılamıyor.","The photo can’t be reached.")
        default:return orbitText("Bir fotoğraf veya klasör seç.","Choose a photo or folder.")
        }
    }
    private func clear() {
        guard !tile.isPreview else{return}
        paths=[]
        current=0
        photo=nil
        former=nil
    }
    /// Says so only when the next photo takes its time.
    @ViewBuilder private var slow:some View {
        if photo==nil {
            ProgressView().controlSize(.small).padding(8).background(WorkInk.plate,in:Circle())
                .lateSign()
        }
    }
    /// A share holds the read. A photo on this Mac can take long too, while it is downloaded, but it is not out of reach.
    private func lose(_ place:String) {
        guard place.hasPrefix("/Volumes/") else{return}
        photo=nil
        former=nil
        state = .unreachable
    }
    private func open(_ file:String) {
        FileReach.shared.press(file,on:tile.id,shown:{[weak tile] in tile?.isOnDesk == true},FileReach.readable) {answer in
            guard path==file else{return}
            if answer == .silent {
                photo=nil
                state = .unreachable
                // Waits for the disk and brings the photo back with its answer.
                attempt += 1
            } else if answer == .no || !NSWorkspace.shared.open(URL(fileURLWithPath:file)) {
                clear()
                state = .failed
            }
        }
    }
    /// Loading the next photo also finds out whether it can be read.
    private func advance(_ delta:Int,asked:Bool=true) {
        guard !paths.isEmpty else{return}
        way.side=asked ? CGFloat(delta):0
        if asked {turns += 1}
        current=(current+paths.count+delta)%paths.count
    }
}
