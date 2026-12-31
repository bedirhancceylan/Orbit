import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import Darwin

/// The two shelf tools work from a bounded local snapshot. A document
/// changing on disk after the preview cannot change the reviewed output.
enum ShelfMedia {
    static let fileLimit=24*1024*1024
    static let pixels=48_000_000
    static let imageExtensions:Set<String>=["jpg","jpeg","png","heic","heif","tif","tiff","gif","webp","avif"]
    enum Issue:Error,LocalizedError {
        case unavailable, unsupported, size, locked, tooMany, invalid, destination
        var errorDescription:String? {
            switch self {
            case .unavailable:return orbitText("Yerel kopyaya ulaşılamıyor.","Local copy unavailable.")
            case .unsupported:return orbitText("Desteklenmeyen dosya.","Unsupported file.")
            case .size:return orbitText("Boyut sınırı aşıldı.","Size limit exceeded.")
            case .locked:return orbitText("Korumalı PDF.","Protected PDF.")
            case .tooMany:return orbitText("Paket sınırı aşıldı.","Packet limit exceeded.")
            case .invalid:return orbitText("İçerik okunamadı.","Couldn’t read contents.")
            case .destination:return orbitText("Yeni, kullanılmayan bir dosya adı seç.","Choose a new, unused file name.")
            }
        }
    }
    static func isImage(_ url:URL)->Bool { url.isFileURL && imageExtensions.contains(url.pathExtension.lowercased()) }
    static func read(_ url:URL,limit:Int=fileLimit)throws->Data {
        guard url.isFileURL,ShelfItems.valid(url) != nil,
              ShelfItems.previewable(url) else{throw Issue.unavailable}
        let fd=url.withUnsafeFileSystemRepresentation{path in
            path.map {open($0,O_RDONLY|O_CLOEXEC|O_NONBLOCK|O_NOFOLLOW)} ?? -1
        }
        guard fd>=0 else{throw Issue.unavailable}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer{try? handle.close()}
        var info=stat()
        guard fstat(fd,&info)==0,(info.st_mode & S_IFMT)==S_IFREG,info.st_size>0 else{throw Issue.invalid}
        guard info.st_size<=min(fileLimit,limit) else{throw Issue.size}
        guard let data=try? handle.read(upToCount:Int(info.st_size)+1),data.count==info.st_size else{throw Issue.invalid}
        return data
    }
    static func acceptsPixels(width:Int,height:Int)->Bool {
        width>0 && height>0 && width<=pixels/height && max(width,height)<=32_768
    }
    static func image(_ data:Data,maxSide:Int)throws->CGImage {
        guard data.count<=fileLimit,maxSide>0,maxSide<=2400,
              let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),
              let raw=CGImageSourceGetType(source),let type=UTType(raw as String),
              let ext=type.preferredFilenameExtension,imageExtensions.contains(ext.lowercased()),
              let metadata=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=metadata[kCGImagePropertyPixelWidth] as? Int,let h=metadata[kCGImagePropertyPixelHeight] as? Int,
              w>0,h>0 else{throw Issue.invalid}
        guard acceptsPixels(width:w,height:h) else{throw Issue.size}
        let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:min(max(w,h),maxSide)]
        guard let result=CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else{throw Issue.invalid}
        return result
    }
}

enum ShelfPacket {
    typealias Issue=ShelfMedia.Issue
    static let pageLimit=120, documentLimit=16, byteLimit=96*1024*1024
    struct Entry:Identifiable {
        let url:URL
        let data:Data
        let pages:Int
        let thumbnail:CGImage?
        var lastThumbnail:CGImage?=nil
        var issue:Issue?
        var id:URL {url}
        var isPDF:Bool {url.pathExtension.lowercased()=="pdf"}
    }
    static func supports(_ url:URL)->Bool {
        url.isFileURL && (ShelfMedia.isImage(url) || url.pathExtension.lowercased()=="pdf")
    }
    static func scan(_ urls:[URL])->[Entry] {
        var result=[Entry](), remaining=byteLimit, count=0
        for url in urls.prefix(ShelfItems.limit) {
            if Task.isCancelled {break}
            let row:Entry=autoreleasepool {
                do {
                    guard supports(url) else{throw Issue.unsupported}
                    guard count<documentLimit else{throw Issue.tooMany}
                    let data=try ShelfMedia.read(url,limit:remaining)
                    let record=try inspect(url:url,data:data)
                    remaining-=data.count
                    count+=1
                    return record
                } catch {
                    return Entry(url:url,data:Data(),pages:0,thumbnail:nil,issue:error as? Issue ?? .invalid)
                }
            }
            result.append(row)
        }
        return result
    }

    static func inspect(url:URL,data:Data)throws->Entry {
        guard supports(url) else{throw Issue.unsupported}
        guard data.count<=ShelfMedia.fileLimit else{throw Issue.size}
        if ShelfMedia.isImage(url) {
            return Entry(url:url,data:data,pages:1,thumbnail:try ShelfMedia.image(data,maxSide:100))
        }
        let doc=try pdf(data)
        func thumbnail(_ number:Int)throws->CGImage {
            guard let page=doc.page(at:number) else{throw Issue.invalid}
            let bounds=try box(page)
            let ratio=180/max(bounds.width,bounds.height)
            let preview=CGRect(x:0,y:0,width:bounds.width*ratio,height:bounds.height*ratio).integral
            guard let ctx=CGContext(data:nil,width:Int(preview.width),height:Int(preview.height),bitsPerComponent:8,
                  bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{throw Issue.invalid}
            ctx.setFillColor(CGColor(gray:1,alpha:1));ctx.fill(preview)
            draw(page,on:ctx,in:preview)
            guard let image=ctx.makeImage() else{throw Issue.invalid}
            return image
        }
        return try Entry(url:url,data:data,pages:doc.numberOfPages,thumbnail:thumbnail(1),
                         lastThumbnail:doc.numberOfPages==1 ? nil:thumbnail(doc.numberOfPages))
    }
    private static func pdf(_ data:Data)throws->CGPDFDocument {
        guard let provider=CGDataProvider(data:data as CFData),let doc=CGPDFDocument(provider) else{throw Issue.invalid}
        guard !doc.isEncrypted,doc.isUnlocked,doc.allowsCopying else{throw Issue.locked}
        guard (1...pageLimit).contains(doc.numberOfPages) else{throw Issue.tooMany}
        return doc
    }
    private static func box(_ page:CGPDFPage)throws->CGRect {
        let rect=page.getBoxRect(.cropBox)
        guard rect.origin.x.isFinite,rect.origin.y.isFinite,(1...14_400).contains(rect.width),
              (1...14_400).contains(rect.height) else{throw Issue.size}
        let rotated=page.rotationAngle%180 != 0
        return CGRect(x:0,y:0,width:rotated ? rect.height:rect.width,height:rotated ? rect.width:rect.height)
    }
    private static func draw(_ page:CGPDFPage,on ctx:CGContext,in box:CGRect) {
        ctx.saveGState()
        ctx.concatenate(page.getDrawingTransform(.cropBox,rect:box,rotate:0,preserveAspectRatio:true))
        ctx.drawPDFPage(page)
        ctx.restoreGState()
    }
    private static func page(_ rect:CGRect,in ctx:CGContext,draw:()->Void) {
        var box=rect
        let bytes=Data(bytes:&box,count:MemoryLayout<CGRect>.size)
        ctx.beginPDFPage([kCGPDFContextMediaBox as String:bytes] as CFDictionary)
        draw()
        ctx.endPDFPage()
    }
    static func assemble(_ entries:[Entry])throws->Data {
        guard !entries.isEmpty,entries.count<=documentLimit,
              entries.allSatisfy({$0.issue==nil && (1...pageLimit).contains($0.pages) && $0.data.count<=ShelfMedia.fileLimit}),
              entries.reduce(0,{$0+$1.pages})<=pageLimit,entries.reduce(0,{$0+$1.data.count})<=byteLimit else{throw Issue.tooMany}
        let sink=PacketSink()
        guard let consumer=sink.consumer(),let ctx=CGContext(consumer:consumer,mediaBox:nil,nil) else{throw Issue.invalid}
        for entry in entries {
            try Task.checkCancellation()
            try autoreleasepool {
                if entry.isPDF {
                    let doc=try pdf(entry.data)
                    guard doc.numberOfPages==entry.pages else{throw Issue.invalid}
                    for n in 1...doc.numberOfPages {
                        try Task.checkCancellation()
                        guard let sheet=doc.page(at:n) else{throw Issue.invalid}
                        let bounds=try box(sheet)
                        page(bounds,in:ctx){draw(sheet,on:ctx,in:bounds)}
                        if sink.full {throw Issue.size}
                    }
                } else {
                    let image=try ShelfMedia.image(entry.data,maxSide:2400)
                    let width=max(1,image.width/2),height=max(1,image.height/2)
                    let bounds=CGRect(x:0,y:0,width:width,height:height)
                    page(bounds,in:ctx){ctx.draw(image,in:bounds)}
                }
            }
            if sink.full {throw Issue.size}
        }
        ctx.closePDF()
        guard !sink.full else{throw Issue.size}
        guard !sink.data.isEmpty,let provider=CGDataProvider(data:sink.data as CFData),
              let check=CGPDFDocument(provider), check.numberOfPages==entries.reduce(0,{$0+$1.pages}) else{throw Issue.invalid}
        return sink.data
    }
    static func writeNew(_ data:Data,to url:URL,sources:[URL],
                         write:(FileHandle,Data)throws->Void={try $0.write(contentsOf:$1)})throws {
        try Task.checkCancellation()
        guard !data.isEmpty,url.isFileURL,url.pathExtension.lowercased()=="pdf",ShelfItems.valid(url) != nil,
              !sources.contains(where:{$0.standardizedFileURL==url.standardizedFileURL}) else{throw Issue.destination}
        try place(data,at:url,write:write)
    }
    /// The name appears only with the whole content behind it. A full disk or a
    /// cancelled task leaves neither half a file nor a changed one.
    static func place(_ data:Data,at url:URL,mode:mode_t=0o600,
                      write:(FileHandle,Data)throws->Void={try $0.write(contentsOf:$1)})throws {
        let folder=url.deletingLastPathComponent(),temporary=folder.appendingPathComponent(".orbit-"+UUID().uuidString)
        // Stage a private complete file. The final rename is exclusive even if
        // another app creates the destination after the save panel returns.
        let fd=temporary.withUnsafeFileSystemRepresentation{path in
            path.map{open($0,O_CREAT|O_EXCL|O_CLOEXEC|O_WRONLY,mode)} ?? -1
        }
        guard fd>=0 else{throw Issue.destination}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        do {
            try write(handle,data)
            guard try handle.offset()==UInt64(data.count) else{throw Issue.destination}
            try handle.synchronize()
            try handle.close()
            try Task.checkCancellation()
            let status=temporary.withUnsafeFileSystemRepresentation {from in
                url.withUnsafeFileSystemRepresentation {to -> Int32 in
                    guard let from,let to else{return -1}
                    let status=renamex_np(from,to,UInt32(RENAME_EXCL))
                    return status != 0 && errno==ENOTSUP ? claim(from,to):status
                }
            }
            guard status==0 else{throw Issue.destination}
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at:temporary)
            throw Issue.destination
        }
    }
    /// Memory cards and some shared drives have no exclusive rename. An empty
    /// file takes the free name first, then the complete one replaces it.
    static func claim(_ from:UnsafePointer<CChar>,_ to:UnsafePointer<CChar>)->Int32 {
        let fd=open(to,O_CREAT|O_EXCL|O_CLOEXEC|O_WRONLY,0o600)
        guard fd>=0 else{return -1}
        close(fd)
        guard rename(from,to)==0 else{unlink(to);return -1}
        return 0
    }
}

private final class PacketSink {
    private(set) var data=Data()
    private(set) var full=false
    func consumer()->CGDataConsumer? {
        var callbacks=CGDataConsumerCallbacks(putBytes:{info,source,count in
            guard let info else{return 0}
            let sink=Unmanaged<PacketSink>.fromOpaque(info).takeUnretainedValue()
            guard !sink.full,count<=128*1024*1024-sink.data.count else{sink.full=true;return 0}
            sink.data.append(source.assumingMemoryBound(to:UInt8.self),count:count)
            return count
        },releaseConsumer:{info in
            if let info {Unmanaged<PacketSink>.fromOpaque(info).release()}
        })
        let retained=Unmanaged.passRetained(self)
        let result=CGDataConsumer(info:retained.toOpaque(),cbks:&callbacks)
        if result==nil {retained.release()}
        return result
    }
}

extension ShelfPacket {
    /// Selection and order belong to this review, never to the dock. Each
    /// row is an immutable source snapshot. Reordering needs no disk access.
    struct Review {
        let rows:[Entry]
        private(set) var included=[Entry]()
        private(set) var focusID:URL?
        private(set) var acknowledged=false

        init(_ entries:[Entry]) {
            rows=entries
            for entry in entries where mayInclude(entry) {included.append(entry)}
            focusID=included.first?.id
        }
        var pages:Int {included.reduce(0){$0+$1.pages}}
        var excluded:[Entry] {rows.filter{entry in !included.contains(where:{$0.id==entry.id})}}
        var focused:Entry? {included.first{$0.id==focusID}}
        var ready:Bool {!included.isEmpty && (excluded.isEmpty || acknowledged)}
        func mayInclude(_ entry:Entry)->Bool {
            entry.issue==nil && (1...pageLimit).contains(entry.pages) && pages+entry.pages<=pageLimit &&
                (1...ShelfMedia.fileLimit).contains(entry.data.count) &&
                included.reduce(0,{$0+$1.data.count})+entry.data.count<=byteLimit &&
                included.count<documentLimit && !included.contains(where:{$0.id==entry.id})
        }
        func range(for id:URL)->ClosedRange<Int>? {
            var first=1
            for entry in included {
                if entry.id==id {return first...(first+entry.pages-1)}
                first+=entry.pages
            }
            return nil
        }
        mutating func focus(_ id:URL) {
            guard included.contains(where:{$0.id==id}) else{return}
            focusID=id
        }
        mutating func toggle(_ id:URL) {
            if let index=included.firstIndex(where:{$0.id==id}) {
                included.remove(at:index)
                if focusID==id {focusID=included.first?.id}
            } else if let entry=rows.first(where:{$0.id==id}),mayInclude(entry) {
                included.append(entry)
                focusID=entry.id
            } else {return}
            acknowledged=false
        }
        func canMove(by direction:Int)->Bool {
            guard direction==1 || direction == -1,
                  let index=included.firstIndex(where:{$0.id==focusID}) else{return false}
            return included.indices.contains(index+direction)
        }
        mutating func move(by direction:Int) {
            guard canMove(by:direction),let index=included.firstIndex(where:{$0.id==focusID}) else{return}
            included.swapAt(index,index+direction)
            acknowledged=false
        }
        mutating func acceptExclusions() {acknowledged = !included.isEmpty && !excluded.isEmpty}
    }
}
