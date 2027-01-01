import SwiftUI
import QuickLook
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// Paths use the same local store as Files. Web URLs, which can contain
/// private queries, remain in the widget's memory and never enter a Record.
struct ShelfItems {
    static let limit=48
    let urls:[URL]
    init(paths:[String],links:[URL]) {
        var seen=Set<URL>()
        let files=paths.compactMap{path in path.hasPrefix("/") ? URL(fileURLWithPath:path,isDirectory:false):nil}
        urls=(files+links).compactMap(Self.valid).filter{seen.insert($0).inserted}
    }
    static func valid(_ url:URL)->URL? {
        guard url.baseURL == nil, url.absoluteString.utf8.count <= 8192,
              url.user==nil, url.password==nil else{return nil}
        if url.isFileURL {
            let path=url.path
            guard url.path(percentEncoded:true).removingPercentEncoding == path,
                  ["","localhost"].contains(url.host?.lowercased() ?? ""), url.port==nil,
                  path.hasPrefix("/"),!path.hasPrefix("//"),path != "/",
                  !path.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains),
                  url.query==nil, url.fragment==nil else{return nil}
            return URL(fileURLWithPath:path,isDirectory:false)
        }
        guard let scheme=url.scheme?.lowercased(), ["https","http"].contains(scheme),
              let host=url.host,!host.isEmpty else{return nil}
        return url
    }
    func additions(_ incoming:[URL])->[URL] {
        var seen=Set(urls)
        var result=[URL]()
        for url in incoming {
            guard seen.count<Self.limit else{break}
            if let candidate=Self.valid(url),seen.insert(candidate).inserted {result.append(candidate)}
        }
        return result
    }
    func index(_ selected:URL?,offset:Int=0)->Int {
        guard !urls.isEmpty else{return 0}
        let base=selected.flatMap{urls.firstIndex(of:$0)} ?? 0
        return (base+offset%urls.count+urls.count)%urls.count
    }
    func title(at index:Int)->String {
        guard urls.indices.contains(index) else{return ""}
        let url=urls[index]
        return url.isFileURL ? url.lastPathComponent:url.host ?? ""
    }
    // No fetching favicons, remote thumbnails or iCloud placeholders.
    static func previewable(_ url:URL)->Bool {
        guard url.isFileURL,let kind=UTType(filenameExtension:url.pathExtension),
              kind.conforms(to:.image) || kind.conforms(to:.pdf),
              let properties=try? url.resourceValues(forKeys:[.volumeIsLocalKey,.isRegularFileKey,
                    .isSymbolicLinkKey,.isUbiquitousItemKey,.ubiquitousItemDownloadingStatusKey]),
              properties.isRegularFile==true,properties.volumeIsLocal==true,properties.isSymbolicLink != true else{return false}
        return properties.isUbiquitousItem != true || properties.ubiquitousItemDownloadingStatus == .current
    }
}

extension Tile {
    func unparkShelf(_ url:URL) {
        guard inkDesign == .shelf,!isPreview,url.isFileURL else{return}
        personalPaths.removeAll{$0 == url.path}
    }
}

enum ShelfAction {
    case add, next, previous, open, quickLook, reveal, remove, batch, packet, palette
}

/// The dock and text lens keep no document previews while macOS is
/// locked, asleep, or showing another user's session. Window occlusion
/// alone is not a lock and must not discard the user's in-progress review.
struct ShelfPrivacy:ViewModifier {
    var clear:()->Void
    @State private var locked=false
    @State private var asleep=false
    @State private var inactive=false

    func body(content:Content)->some View {
        let hidden=locked || asleep || inactive
        let workspace=NSWorkspace.shared.notificationCenter
        let distributed=DistributedNotificationCenter.default()
        Group {
            if hidden {
                ZStack {
                    InkColor.black
                    Image(systemName:"lock.fill").foregroundStyle(.white).font(.title)
                }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36))
            } else {content}
        }
            .onReceive(distributed.publisher(for:.init("com.apple.screenIsLocked"))) {_ in locked=true;clear()}
            .onReceive(distributed.publisher(for:.init("com.apple.screenIsUnlocked"))) {_ in locked=false}
            .onReceive(workspace.publisher(for:NSWorkspace.willSleepNotification)) {_ in asleep=true;clear()}
            .onReceive(workspace.publisher(for:NSWorkspace.didWakeNotification)) {_ in asleep=false}
            .onReceive(workspace.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) {_ in inactive=true;clear()}
            .onReceive(workspace.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)) {_ in inactive=false}
    }
}

struct InkShelf:View {
    @ObservedObject var tile:Tile
    let visible:Bool
    @State private var links=[URL]()
    @State private var selected:URL?
    @State private var preview:URL?
    @State private var batch=false
    @State private var receiving=false
    @State private var error:String?
    @State private var packet=false
    @FocusState private var dockFocus:Bool
    @State private var palette=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var thumbnail:(URL,NSImage)?
    @Environment(\.displayScale) private var scale
    private var items:ShelfItems {ShelfItems(paths:tile.personalPaths,links:links)}
    private var writable:Bool {!tile.isPreview && tile.desktop?.writable == true}
    var body:some View {
        if tile.isPreview {InkShelfFace.sample}
        else {local}
    }
    private var local:some View {
        let list=items
        let index=list.index(selected)
        let current=list.urls.isEmpty ? nil:list.urls[index]
        let target=visible && !tile.isPreview && current?.isFileURL==true ? current:nil
        return Group {
            if palette,let current,ShelfMedia.isImage(current) {
                ShelfPaletteLoader(url:current){palette=false}.id(current)
            } else {
                InkShelfFace(items:list,index:index,thumbnail:thumbnail?.0==current ? thumbnail?.1:nil,
                             batch:batch && list.urls.count>1,receiving:receiving,interactive:true,action:perform)
                    .focusable().focused($dockFocus)
            }
        }.animation(reduced ? nil:.smooth(duration:0.2),value:palette)
            .dropDestination(for:URL.self,action:{urls,_ in accept(urls)}, isTargeted:{receiving=$0})
            .quickLookPreview($preview)
            .popover(isPresented:$packet) {
                ShelfPacketPanel(urls:list.urls) {message in
                    packet=false
                    error=message
                }
            }
            .onChange(of:packet) {wasOpen,open in
                if wasOpen && !open {dockFocus=true}
            }
            .task(id:target) {
                thumbnail=nil
                guard let target else{return}
                // Debounce fast browsing. A late callback cannot paint a
                // different file or keep rendering after occlusion.
                do {try await Task.sleep(for:.milliseconds(90))} catch{return}
                let answer=await FileReach.shared.ask(target.path) {ShelfItems.previewable(URL(fileURLWithPath:$0,isDirectory:false))}
                guard answer == .yes,!Task.isCancelled else{return}
                let request=QLThumbnailGenerator.Request(fileAt:target,size:CGSize(width:112,height:112),
                    scale:max(scale,2)*max(1,tile.scale),representationTypes:.thumbnail)
                await withTaskCancellationHandler {
                    if let result=try? await QLThumbnailGenerator.shared.generateBestRepresentation(for:request),!Task.isCancelled {
                        thumbnail=(target,result.nsImage)
                    }
                } onCancel:{QLThumbnailGenerator.shared.cancel(request)}
            }
            .alert(orbitText("Dosya İskelesi","File Dock"),isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) {
                Button(orbitText("Tamam","OK"),role:.cancel){}
            } message:{Text(error ?? "")}
            .modifier(ShelfPrivacy {
                packet=false;palette=false;preview=nil;error=nil;thumbnail=nil
            })
    }
    @discardableResult private func accept(_ urls:[URL])->Bool {
        guard writable else{return false}
        let before=items, added=before.additions(urls)
        if let first=added.first {
            let files=added.filter(\.isFileURL)
            if !files.isEmpty {tile.parkPersonal(files)}
            links += added.filter{!$0.isFileURL}
            selected=first
            palette=false
            batch=false
        } else if let existing=urls.compactMap(ShelfItems.valid).first(where:before.urls.contains) {
            selected=existing
            return true
        }
        if urls.contains(where:{ShelfItems.valid($0)==nil}) {
            error=orbitText("Yalnızca yerel dosyalar ve web bağlantıları eklenebilir.",
                            "Only local files and web links can be added.")
        } else if before.urls.count+added.count >= ShelfItems.limit,added.count < urls.count {
            error=orbitText("İskelede en fazla 48 öğe tutulur.","The dock holds up to 48 items.")
        }
        return !added.isEmpty
    }
    private func perform(_ action:ShelfAction) {
        guard writable else{return}
        let list=items, index=list.index(selected)
        if action == .add {
            let panel=NSOpenPanel()
            panel.allowsMultipleSelection=true
            panel.canChooseDirectories=false
            panel.canCreateDirectories=false
            DeskPanel.askForKeys()
            if panel.runModal() == .OK {accept(panel.urls)}
            return
        }
        guard list.urls.indices.contains(index) else{return}
        let url=list.urls[index]
        switch action {
        case .previous,.next:
            batch=false
            selected=list.urls[list.index(url,offset:action == .next ? 1:-1)]
        case .palette:palette=true
        case .packet:packet=true
        case .batch:batch.toggle()
        case .remove:
            preview=nil
            batch=false
            selected=list.urls.count>1 ? list.urls[list.index(url,offset:1)]:nil
            if url.isFileURL {tile.unparkShelf(url)}
            else {links.removeAll{$0==url}}
        case .open,.quickLook,.reveal:
            guard url.isFileURL else {
                open(url)
                return
            }
            FileReach.shared.press(url.path,on:tile.id,shown:{[weak tile] in tile?.isOnDesk == true}) {answer in
                guard writable,items.urls.contains(url) else{return}
                switch answer {
                case .yes:use(url,action)
                case .no:error=orbitText("Dosyaya ulaşılamıyor. Taşındıysa yeniden sürükle.","File unavailable. If moved, drag it here again.")
                case .silent:error=orbitText("Dosyaya ulaşılamıyor. Diski yanıt vermiyor.","File unavailable. Its disk doesn’t answer.")
                }
            }
        case .add:break
        }
    }
    private func open(_ url:URL) {
        if !NSWorkspace.shared.open(url) {error=orbitText("Öğe açılamadı.","Couldn’t open item.")}
    }
    private func use(_ url:URL,_ action:ShelfAction) {
        switch action {
        case .quickLook:
            // A disk that took long answers for a file that is no longer the one in front.
            let list=items
            if list.urls[list.index(selected)]==url {DeskPanel.askForKeys();preview=url}
        case .reveal:NSWorkspace.shared.activateFileViewerSelecting([url])
        default:open(url)
        }
    }
}

/// A Finder destination can request a move from some generic drag sources.
/// Advertise copy only, for both one item and a whole stack.
struct ShelfDrag:NSViewRepresentable {
    var urls:[URL]
    /// The icon of the one item. Without it a plain sheet follows the pointer.
    var picture:CGImage?
    var click:()->Void
    init(urls:[URL],picture:CGImage?=nil,click:@escaping ()->Void) {
        self.urls=urls
        self.picture=picture
        self.click=click
    }
    func makeNSView(context:Context)->Source {Source()}
    func updateNSView(_ view:Source,context:Context) {
        view.urls=context.environment.isEnabled ? urls:[]
        view.picture=picture
        view.click=click
    }
    final class Source:NSView,NSDraggingSource {
        var urls=[URL]()
        var picture:CGImage?
        var click:(()->Void)?
        private var origin:CGPoint?
        override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
        override var mouseDownCanMoveWindow:Bool {false}
        override func mouseDown(with event:NSEvent) {origin=event.locationInWindow}
        override func mouseUp(with event:NSEvent) {
            defer {origin=nil}
            if origin != nil,!urls.isEmpty,bounds.contains(convert(event.locationInWindow,from:nil)){click?()}
        }
        override func mouseDragged(with event:NSEvent) {
            let cursor=event.locationInWindow
            guard let origin,hypot(cursor.x-origin.x,cursor.y-origin.y)>3,!urls.isEmpty else{return}
            self.origin=nil
            let point=convert(cursor,from:nil)
            let payload=urls.prefix(ShelfItems.limit).enumerated().map {offset,url in
                let item=NSDraggingItem(pasteboardWriter:url as NSURL)
                if urls.count==1,let picture {
                    let side=min(bounds.width,bounds.height,64)
                    item.setDraggingFrame(CGRect(x:point.x-side/2,y:point.y-side/2,width:side,height:side),
                                          contents:NSImage(cgImage:picture,size:CGSize(width:side,height:side)))
                    return item
                }
                let image=NSImage(systemSymbolName:url.isFileURL ? "doc.fill":"link",accessibilityDescription:nil)
                let shift=CGFloat(min(3,offset))*4
                item.setDraggingFrame(CGRect(x:point.x-14+shift,y:point.y-18+shift,width:28,height:36),contents:image)
                return item
            }
            let session=beginDraggingSession(with:payload,event:event,source:self)
            session.draggingFormation = .pile
        }
        func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation {.copy}
    }
}
