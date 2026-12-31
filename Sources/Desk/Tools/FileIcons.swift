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
    private static let line=Line()
    private static let cache:NSCache<NSString,CGImage> = {
        let cache=NSCache<NSString,CGImage>()
        cache.countLimit=96
        return cache
    }()

    /// Files of one type share an icon in the examples of the catalog.
    static func key(_ path:String,byType:Bool)->String {
        byType ? "type."+URL(fileURLWithPath:path).pathExtension.lowercased():path
    }
    static func cached(_ key:String)->CGImage? {cache.object(forKey:key as NSString)}

    static func load(_ path:String,byType:Bool) async->CGImage? {
        let type=UTType(filenameExtension:URL(fileURLWithPath:path).pathExtension) ?? .data
        return await draw(key(path,byType:byType)) {
            // Even naming the first icon waits for the service.
            let source=byType ? NSWorkspace.shared.icon(for:type):NSWorkspace.shared.icon(forFile:path)
            var rect=CGRect(x:0,y:0,width:128,height:128)
            return source.cgImage(forProposedRect:&rect,context:nil,hints:nil)
        }
    }
    static func draw(_ key:String,on line:Line=line,_ make:@escaping @Sendable ()->CGImage?) async->CGImage? {
        await withCheckedContinuation {done in
            line.add {
                let image=make()
                if let image {cache.setObject(image,forKey:key as NSString)}
                done.resume(returning:image)
            }
        }
    }
}

struct FileIcon:View {
    let path:String
    let byType:Bool
    let app:Bool
    @State private var image:CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(path:String,byType:Bool,app:Bool) {
        self.path=path
        self.byType=byType
        self.app=app
        _image=State(initialValue:FileIcons.cached(FileIcons.key(path,byType:byType)))
    }
    var body:some View {
        ZStack {
            if let image {
                Image(decorative:image,scale:1).resizable().interpolation(.high).transition(.opacity)
            } else {
                Image(systemName:app ? "app":"doc").font(.system(size:21,weight:.light)).foregroundStyle(WorkInk.gray)
            }
        }
        .accessibilityHidden(true)
        .task(id:path) {
            // A replaced app or file can have a new icon under the same path.
            let fresh=await FileIcons.load(path,byType:byType)
            guard !Task.isCancelled,let fresh else{return}
            withAnimation(reduced || image != nil ? nil:.easeOut(duration:0.16)) {image=fresh}
        }
    }
}
