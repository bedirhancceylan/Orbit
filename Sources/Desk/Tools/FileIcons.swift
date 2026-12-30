import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Icons come from a system service that can answer late or not at all. They
/// are drawn on a queue of their own, so the desktop and the catalog keep
/// responding. One stalled request holds one thread and nothing else.
enum FileIcons {
    private struct Source:@unchecked Sendable {let image:NSImage}
    private static let queue=DispatchQueue(label:"Orbit.icons",qos:.userInitiated)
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

    @MainActor static func load(_ path:String,byType:Bool) async->CGImage? {
        let type=UTType(filenameExtension:URL(fileURLWithPath:path).pathExtension) ?? .data
        // This only names the icon. Drawing it asks the service.
        let source=Source(image:byType ? NSWorkspace.shared.icon(for:type):NSWorkspace.shared.icon(forFile:path))
        return await draw(key(path,byType:byType)) {
            var rect=CGRect(x:0,y:0,width:128,height:128)
            return source.image.cgImage(forProposedRect:&rect,context:nil,hints:nil)
        }
    }
    static func draw(_ key:String,_ make:@escaping @Sendable ()->CGImage?) async->CGImage? {
        await withCheckedContinuation {done in
            queue.async {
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
