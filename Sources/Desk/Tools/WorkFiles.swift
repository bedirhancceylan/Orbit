import SwiftUI
import UniformTypeIdentifiers
import ImageIO

enum WorkFileIndex {
    struct Entry:Equatable,Identifiable,Sendable {
        var path:String
        var size:Int64?
        /// A plain folder, neither a link nor a package like an app.
        var folder=false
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
            // A URL made from a path asks the disk whether it is a folder, and this runs at every drawing.
            let name=(entry.path as NSString).lastPathComponent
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
                var folder=flags?.isDirectory==true && flags?.isSymbolicLink==false
                // Only a name with an ending can stand for a package. Asking costs time.
                if folder,!url.pathExtension.isEmpty {
                    folder=(try? url.resourceValues(forKeys:[.isPackageKey]))?.isPackage != true
                }
                // Preserve the selected root spelling when Foundation returns
                // a canonical alias (for example /private/var versus /var).
                let child=URL(fileURLWithPath:path).appendingPathComponent(url.lastPathComponent)
                return Entry(path:child.path,size:file ? flags?.fileSize.map(Int64.init):nil,folder:folder)
            }
    }
    /// 812 bayt, 3 KB, 4,2 MB. Counted like in Finder, written in the language of the card.
    static func size(_ bytes:Int64,format:OrbitFormat = .current)->String {
        let count=max(0,bytes)
        guard count>=1000 else {
            let unit=format.english ? (count==1 ? " byte":" bytes"):" bayt"
            return String(count)+unit
        }
        let units:[(name:String,digits:Int)]=[("KB",0),("MB",1),("GB",2),("TB",2)]
        var value=Double(count)/1000,unit=0
        func rounded(_ digits:Int)->Double {
            let factor=pow(10,Double(digits))
            return (value*factor).rounded()/factor
        }
        while unit<units.count-1,rounded(units[unit].digits)>=1000 {
            value/=1000
            unit+=1
        }
        // 4 MB, not 4,0 MB.
        let shown=rounded(units[unit].digits)
        let digits=(0...units[unit].digits).first{rounded($0)==shown} ?? 0
        return format.number(shown,digits:digits)+" "+units[unit].name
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
    /// Where a photo stands in a list that was read again. One that has gone makes room for the first.
    static func place(of photo:String?,in files:[String])->Int {files.firstIndex{$0==photo} ?? 0}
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
    /// Back to its place, also when the list has changed since.
    static func restoring(_ path:String,at index:Int,in list:[String])->[String] {
        guard !list.contains(path) else{return list}
        var result=list
        result.insert(path,at:min(max(0,index),list.count))
        return result
    }
    /// The names that Finder shows, for example Takvim for Calendar on a Turkish Mac.
    static func appNames(_ paths:[String])->[String:String] {
        var names=[String:String]()
        for path in paths where FileManager.default.fileExists(atPath:path) {
            let name=FileManager.default.displayName(atPath:path)
            names[path]=name.lowercased().hasSuffix(".app") ? String(name.dropLast(4)):name
        }
        return names
    }
}

/// The cards for apps, files and a folder. Each has a face of its own.
struct WorkFiles:View {
    let tile:Tile
    var body:some View {
        switch tile.kind {
        case .apps:AppsTile(tile:tile)
        case .folder:FolderTile(tile:tile)
        default:ShelfTile(tile:tile)
        }
    }
}
