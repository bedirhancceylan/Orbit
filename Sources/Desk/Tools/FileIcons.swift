import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Icons come from a system service that can answer late or not at all. They
/// are drawn away from the main thread, so the desktop and the catalog keep
/// responding. One stalled request holds one thread and nothing else.
enum FileIcons {
    /// Draws one icon after another. A request without an answer steps aside after
    /// a while and the next one gets a thread of its own. Four such requests mean
    /// that the service is down. Then the line rests until one of them returns.
    final class Line:@unchecked Sendable {
        private let queue=DispatchQueue(label:"Orbit.icons",qos:.userInitiated,attributes:.concurrent)
        private let lock=NSLock(),patience:TimeInterval,most:Int
        private var waiting:[@Sendable ()->Void]=[],current:Int?,late=Set<Int>(),count=0
        init(patience:TimeInterval=2,most:Int=4) {self.patience=patience;self.most=most}
        /// Whether an icon is still being drawn or waits for its turn.
        var busy:Bool {lock.withLock {current != nil || !late.isEmpty || !waiting.isEmpty}}
        /// Whether the next answer is still due in time.
        var moving:Bool {lock.withLock {current != nil || !waiting.isEmpty && late.count<most}}
        /// The requests that have stepped aside and have not returned.
        var overdue:Set<Int> {lock.withLock {late}}

        func add(_ work:@escaping @Sendable ()->Void) {
            lock.withLock {waiting.append(work)}
            advance()
        }
        private func advance() {
            let next:(id:Int,work:@Sendable ()->Void)?=lock.withLock {
                guard current==nil,late.count<most,!waiting.isEmpty else{return nil}
                count += 1
                current=count
                return (count,waiting.removeFirst())
            }
            guard let next else{return}
            queue.async {
                next.work()
                self.lock.withLock {
                    if self.current==next.id {self.current=nil}
                    self.late.remove(next.id)
                }
                self.advance()
            }
            DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+patience) {[weak self] in
                guard let self else{return}
                self.lock.withLock {
                    guard self.current==next.id else{return}
                    self.current=nil
                    self.late.insert(next.id)
                }
                self.advance()
            }
        }
    }
    /// A picture of a card is complete once no icon is on its way.
    static let line=Line()
    private static let cache:NSCache<NSString,CGImage> = {
        let cache=NSCache<NSString,CGImage>()
        cache.countLimit=96
        cache.totalCostLimit=32*1024*1024
        return cache
    }()

    /// Files of one type share an icon in the examples of the catalog.
    static func key(_ path:String,byType:Bool,pixels:Int=128)->String {
        (pixels == 128 ? "":"\(pixels).")+(byType ? "type."+(path as NSString).pathExtension.lowercased():path)
    }
    /// The bitmap that stays sharp at this size on this display.
    static func pixels(_ side:CGFloat,scale:CGFloat)->Int {
        let wanted=side*scale
        return wanted<=128 ? 128:wanted<=256 ? 256:512
    }
    static func cached(_ key:String)->CGImage? {cache.object(forKey:key as NSString)}

    static func load(_ path:String,byType:Bool,pixels:Int=128) async->CGImage? {
        // Made from the words alone. A URL would ask the disk here, before the request has a thread of its own.
        let type=UTType(filenameExtension:(path as NSString).pathExtension) ?? .data
        return await draw(key(path,byType:byType,pixels:pixels)) {
            // Even naming the first icon waits for the service.
            // Safari is a link in the Applications folder. Its icon would carry the arrow of an alias.
            let place=path.hasSuffix(".app") ? URL(fileURLWithPath:path).resolvingSymlinksInPath().path:path
            let source=byType ? NSWorkspace.shared.icon(for:type):NSWorkspace.shared.icon(forFile:place)
            var rect=CGRect(x:0,y:0,width:pixels,height:pixels)
            return source.cgImage(forProposedRect:&rect,context:nil,hints:nil)
        }
    }
    /// A picture that macOS itself draws, like its full and its empty Trash.
    static func system(_ name:NSImage.Name,pixels:Int) async->CGImage? {
        await draw("system.\(name).\(pixels)") {
            var rect=CGRect(x:0,y:0,width:pixels,height:pixels)
            return NSImage(named:name)?.cgImage(forProposedRect:&rect,context:nil,hints:nil)
        }
    }
    static func draw(_ key:String,on line:Line=line,_ make:@escaping @Sendable ()->CGImage?) async->CGImage? {
        await withCheckedContinuation {done in
            line.add {
                let image=make()
                if let image {cache.setObject(image,forKey:key as NSString,cost:image.bytesPerRow*image.height)}
                done.resume(returning:image)
            }
        }
    }
}

struct FileIcon:View {
    let path:String
    let byType:Bool
    let app:Bool
    /// The longer side in points. A large icon gets a finer bitmap.
    let side:CGFloat
    /// Hands the loaded icon on, for the picture that follows a drag.
    let loaded:((CGImage)->Void)?
    @State private var image:CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.displayScale) private var display

    init(path:String,byType:Bool,app:Bool,side:CGFloat=64,loaded:((CGImage)->Void)?=nil) {
        self.path=path
        self.byType=byType
        self.app=app
        self.side=side
        self.loaded=loaded
        _image=State(initialValue:FileIcons.cached(FileIcons.key(path,byType:byType,pixels:FileIcons.pixels(side,scale:2))) ??
                                  FileIcons.cached(FileIcons.key(path,byType:byType)))
    }
    var body:some View {
        ZStack {
            if let image {
                Image(decorative:image,scale:1).resizable().interpolation(.high).transition(.opacity)
            } else {
                Image(systemName:app ? "app":"doc").font(.system(size:side == 64 ? 21:side*0.4,weight:.light)).foregroundStyle(WorkInk.gray)
            }
        }
        .accessibilityHidden(true)
        .task(id:"\(path)|\(FileIcons.pixels(side,scale:max(2,display)))") {
            // A replaced app or file can have a new icon under the same path.
            let fresh=await FileIcons.load(path,byType:byType,pixels:FileIcons.pixels(side,scale:max(2,display)))
            guard !Task.isCancelled,let fresh else{return}
            loaded?(fresh)
            withAnimation(reduced || image != nil ? nil:.easeOut(duration:0.16)) {image=fresh}
        }
    }
}
