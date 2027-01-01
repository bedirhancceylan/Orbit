import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import Darwin

/// Only the explicitly supplied, local page is opened. The result is transient
/// UI state. Neither the source nor the extracted text is written to a Tile.
struct LensPage: Equatable, Sendable {
    let page:Int
    let count:Int
    let text:String
    var thumbnail:Data?=nil
    var words:Int {text.split(whereSeparator:\.isWhitespace).count}
    enum Problem:Error {case unreadable, tooLarge, locked, copyRestricted, longText}
    static let fileLimit=64*1024*1024
    static let textLimit=512*1024

    func quote(_ range:NSRange,isPDF:Bool)->String? {
        guard isPDF,page>0,page<=count,range.location != NSNotFound,range.length>0,
              range.location>=0,range.location<=text.utf16.count,
              range.length<=text.utf16.count-range.location,let selection=Range(range,in:text),
              selection.lowerBound.samePosition(in:text) != nil,selection.upperBound.samePosition(in:text) != nil,
              !text[selection].trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return nil}
        return String(text[selection])+"\n"+orbitText("PDF s. \(page)","PDF p. \(page)")
    }

    static func checked(_ text:String)throws->String {
        guard text.utf8.count<=textLimit else{throw Problem.longText}
        return text.trimmingCharacters(in:.whitespacesAndNewlines)
    }

    static func read(_ source:URL,page:Int) throws -> LensPage {
        guard let url=ShelfItems.valid(source),url.isFileURL,page>=1 else{throw Problem.unreadable}
        let access=url.startAccessingSecurityScopedResource()
        defer{if access {url.stopAccessingSecurityScopedResource()}}
        guard ShelfItems.previewable(url),
              let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size>0 else{throw Problem.unreadable}
        guard size<=fileLimit else{throw Problem.tooLarge}
        try Task.checkCancellation()
        return try autoreleasepool {
            if url.pathExtension.lowercased()=="pdf" {
                // Check permissions and render from exactly one bounded snapshot.
                // A later path replacement must not change the OCR source.
                let fd=url.withUnsafeFileSystemRepresentation {path in
                    path.map{open($0,O_RDONLY|O_CLOEXEC|O_NONBLOCK|O_NOFOLLOW)} ?? -1
                }
                guard fd>=0 else{throw Problem.unreadable}
                let file=FileHandle(fileDescriptor:fd,closeOnDealloc:true)
                defer{try? file.close()}
                var info=stat()
                guard fstat(fd,&info)==0,(info.st_mode & S_IFMT)==S_IFREG,
                      info.st_size==size,let data=try file.read(upToCount:size+1),
                      data.count==size else{throw Problem.unreadable}
                return try readPDF(data,page:page) {try WorkImageEngine.scan($0,qr:false)}
            }
            guard page==1 else{throw Problem.unreadable}
            let image=try WorkImageEngine.thumbnail(url,side:3200)
            try Task.checkCancellation()
            let text=try checked(WorkImageEngine.scan(image,qr:false))
            try Task.checkCancellation()
            return Self(page:1,count:1,text:text)
        }
    }

    static func readPDF(_ data:Data,page:Int,recognize:(CGImage)throws->String)throws->Self {
        guard data.count<=fileLimit else{throw Problem.tooLarge}
        guard let document=PDFDocument(data:data) else{throw Problem.unreadable}
        guard !document.isLocked else{throw Problem.locked}
        guard document.allowsCopying else{throw Problem.copyRestricted}
        guard page>=1,page<=document.pageCount,let sheet=document.page(at:page-1),
              let reference=sheet.pageRef else{throw Problem.unreadable}
        try Task.checkCancellation()
        let embedded=try checked(sheet.string ?? "")
        let text:String
        if embedded.isEmpty {
            let raster=try render(reference,maxSide:4096)
            try Task.checkCancellation()
            text=try checked(recognize(raster))
        } else {text=embedded}
        try Task.checkCancellation()
        let image=try render(reference,maxSide:196)
        let preview=try? WorkImageEngine.encode(image,type:.png)
        return Self(page:page,count:document.pageCount,text:text,thumbnail:preview)
    }

    private static func render(_ page:CGPDFPage,maxSide:CGFloat)throws->CGImage {
        let rect=page.getBoxRect(.cropBox)
        guard rect.origin.x.isFinite,rect.origin.y.isFinite,rect.width.isFinite,rect.height.isFinite,
              rect.width>0,rect.height>0 else{throw Problem.unreadable}
        let rotated=page.rotationAngle%180 != 0
        let scale=min(2,maxSide/max(rect.width,rect.height))
        let box=CGRect(x:0,y:0,width:(rotated ? rect.height:rect.width)*scale,
                       height:(rotated ? rect.width:rect.height)*scale).integral
        guard box.width>0,box.height>0,box.width<=maxSide+1,box.height<=maxSide+1,
              let context=CGContext(data:nil,width:Int(box.width),height:Int(box.height),bitsPerComponent:8,
                  bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        else{throw Problem.unreadable}
        context.setFillColor(CGColor(gray:1,alpha:1))
        context.fill(box)
        context.concatenate(page.getDrawingTransform(.cropBox,rect:box,rotate:0,preserveAspectRatio:true))
        context.drawPDFPage(page)
        guard let image=context.makeImage() else{throw Problem.unreadable}
        return image
    }
}

/// The selected range, page identity and permission are all checked again
/// when the menu action fires. Opening a menu never touches the pasteboard.
@MainActor final class LensSelectionView:NSTextView {
    var page:LensPage?
    var active:()->Bool={false}
    var write:(String)->Bool={_ in false}

    var selectedQuote:String? {
        guard active(),let page,string==page.text else{return nil}
        return page.quote(selectedRange(),isPDF:true)
    }

    override func menu(for event:NSEvent)->NSMenu? {
        let menu=super.menu(for:event)
        guard selectedQuote != nil else{return menu}
        let options=menu?.copy() as? NSMenu ?? NSMenu()
        let item=NSMenuItem(title:orbitText("Sayfayla kopyala","Copy with page"),
                            action:#selector(copyWithPage),keyEquivalent:"")
        item.target=self
        options.insertItem(item,at:0)
        return options
    }

    @objc func copyWithPage() {
        guard let text=selectedQuote else{return}
        _=write(text)
    }

    func clearSelection() {
        active={false}
        write={_ in false}
        page=nil
        string=""
    }
}

private struct LensText:NSViewRepresentable {
    let page:LensPage
    let pdf:Bool
    let active:()->Bool
    let copy:(String)->Bool

    func makeNSView(context:Context)->NSScrollView {
        let scroll=NSScrollView()
        scroll.hasVerticalScroller=true
        scroll.drawsBackground=false
        let text=LensSelectionView(frame:.zero)
        text.isEditable=false
        text.isSelectable=true
        text.isRichText=false
        text.drawsBackground=false
        text.isVerticallyResizable=true
        text.isHorizontallyResizable=false
        text.autoresizingMask=[.width]
        text.textContainer?.widthTracksTextView=true
        text.textContainer?.containerSize=CGSize(width:0,height:CGFloat.greatestFiniteMagnitude)
        text.font = .systemFont(ofSize:14)
        text.textColor = .labelColor
        text.string=page.text
        scroll.documentView=text
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) {
        guard let text=scroll.documentView as? LensSelectionView else{return}
        if text.string != page.text {text.string=page.text}
        text.page=pdf ? page:nil
        text.active=active
        text.write=copy
        text.setAccessibilityLabel(orbitText("Metin Merceği","Text Lens"))
    }
    static func dismantleNSView(_ scroll:NSScrollView,coordinator:Void) {
        (scroll.documentView as? LensSelectionView)?.clearSelection()
    }
}

struct LensReview:View {
    let page:LensPage
    let pdf:Bool
    let active:()->Bool
    let copy:(String)->Bool
    let close:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(orbitText("Metin Merceği","Text Lens")).font(.headline)
                Spacer()
                Button(orbitText("Kapat","Close"),action:close).keyboardShortcut(.cancelAction)
            }
            HStack(alignment:.top,spacing:10) {
                if pdf,let bytes=page.thumbnail,let image=NSImage(data:bytes) {
                    Image(nsImage:image).resizable().scaledToFit().frame(width:68,height:94).accessibilityHidden(true)
                }
                VStack(alignment:.leading,spacing:7) {
                    if pdf {Text(orbitText("PDF s. \(page.page)","PDF p. \(page.page)")).font(.callout).foregroundStyle(.secondary)}
                    LensText(page:page,pdf:pdf,active:active,copy:copy)
                }
            }
        }.padding(18).frame(width:352,height:294)
    }
}

struct InkLens:View {
    #if ORBIT_INK_QA
    static var finished:((LensPage)->Void)?
    #endif
    let live:Bool
    var sample=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var current:LensPage?
    @State private var revision=UUID()
    @State private var position:(page:Int,count:Int)?
    @State private var source:URL?
    @State private var failure:String?
    @State private var job:Task<Void,Never>?
    @State private var copied=false
    @State private var picker:NSOpenPanel?
    @State private var target=false
    @State private var expanded=false
    @State private var feedback:Task<Void,Never>?
    private var busy:Bool {job != nil}
    private var words:Int {sample ? 47:(current?.words ?? 0)}
    private var headline:String {
        if target{return orbitText("Buraya bırak","Drop here")}
        if busy{return orbitText("Taranıyor…","Scanning…")}
        if let failure{return failure}
        if current != nil{return orbitText("Metin bulunamadı","No text found")}
        return orbitText("Görsel veya PDF","Image or PDF")
    }

    var body:some View {
        Group {
            if sample {face.allowsHitTesting(false).accessibilityHidden(true)}
            else {
                face.dropDestination(for:URL.self,action:{urls,_ in
                    guard urls.count==1,let url=urls.first,url.isFileURL else{return false}
                    scan(url,1);return true
                },isTargeted:{target=$0})
                .modifier(ShelfPrivacy(clear:clear))
                .onDisappear {clear()}
            }
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
    }
    /// The words of a page have been counted. Their number counts up when a scan is done.
    private var found:Bool {!target && !busy && failure==nil && words>0}
    private var face:some View {
        Arriving(ready:true) {run in
            ZStack {
                InkColor.black
                LensArtwork(moving:live && !reduce && (busy || target || sample))
                    .frame(width:112,height:132).scaleEffect(target && !reduce ? 1.035:1)
                    .animation(CardLook.travel(reduced:reduce),value:target)
                    .fileArrival(run,0,of:3).position(x:CardLook.inset + 56,y:84)
                    .accessibilityHidden(true).allowsHitTesting(false)
                HStack(spacing:8){
                    Text(orbitText("Metin Merceği","Text Lens")).cardText(.label)
                    Spacer(minLength:0)
                    if !sample && (source != nil || busy || failure != nil){
                        icon("xmark",orbitText("Temizle","Clear")){clear()}
                    }
                }.frame(width:156,height:28).fileArrival(run,1,of:3).position(x:222,y:30)
                result.frame(width:156,height:34,alignment:.leading).fileArrival(run,1,of:3).position(x:222,y:62)
                if let p=position,p.count>1 {pages(p)}
                actions.frame(width:156,alignment:.leading).fileArrival(run,2,of:3).position(x:222,y:130)
            }
        }.buttonStyle(CardPress())
        .frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
    }
    @ViewBuilder private var result:some View {
        if found {
            Arriving(ready:true) {run in
                CardNumber(run:run,value:Double(words),unit:orbitText("kelime",words==1 ? "word":"words"),role:.figure) {OrbitFormat.current.number($0,grouping:true)}
            }.accessibilityElement(children:.ignore).accessibilityLabel(orbitText("\(words) kelime",words==1 ? "1 word":"\(words) words"))
        } else {
            Text(headline).cardText(.figure,minimum:0.54)
        }
    }
    private func pages(_ p:(page:Int,count:Int))->some View {
        HStack(spacing:8){
            icon("chevron.left",orbitText("Önceki sayfa","Previous page")){turn(-1)}.keyboardRest(p.page<=1)
            Text("\(p.page) / \(p.count)").cardText(.label,minimum:0.6).frame(width:84)
            icon("chevron.right",orbitText("Sonraki sayfa","Next page")){turn(1)}.keyboardRest(p.page>=p.count)
        }.position(x:222,y:95)
    }
    private var actions:some View {
        HStack(spacing:8){
            if sample {
                chipLabel(orbitText("Kopyala","Copy"),copies:true)
                eye
            } else if words>0 && !busy {
                chip(copied ? orbitText("Kopyalandı","Copied"):orbitText("Kopyala","Copy"),copies:true){copy()}
                Button {expanded=true} label:{eye}
                    .help(orbitText("Metni incele","Review text"))
                    .accessibilityLabel(orbitText("Metni incele","Review text"))
                    .popover(isPresented:$expanded){
                        if let result=current {
                            let token=revision
                            LensReview(page:result,pdf:source?.pathExtension.lowercased()=="pdf",
                                active:{expanded && token==revision && current==result},
                                copy:{text in write(text)},close:{expanded=false})
                                .id(token)
                        }
                    }
            }else if busy{
                chip(orbitText("Durdur","Stop")){clear()}
            }else{
                chip(source==nil ? orbitText("Dosya seç","Choose file"):orbitText("Yeniden seç","Choose again")){choose()}
            }
        }.foregroundStyle(.white)
    }
    private func icon(_ symbol:String,_ label:String,_ run:@escaping ()->Void)->some View {
        Button(action:run){Image(systemName:symbol).font(.system(size:12,weight:.semibold)).foregroundStyle(InkColor.white)
            .frame(width:28,height:28).background(InkColor.hex(CardLook.raised),in:RoundedRectangle(cornerRadius:9,style:.continuous)).contentShape(Rectangle())}
        .help(label).accessibilityLabel(label)
    }
    private var eye:some View {
        Image(systemName:"eye").font(.system(size:14,weight:.medium)).foregroundStyle(InkColor.white).frame(width:36,height:36)
            .background(InkColor.hex(CardLook.raised),in:RoundedRectangle(cornerRadius:12,style:.continuous)).contentShape(Rectangle())
    }
    /// The one main action. After a copy a check draws itself in the place of its sign.
    private func chipLabel(_ title:String,copies:Bool=false)->some View {
        let ink=InkColor.hex(CardLook.onAccent)
        return HStack(spacing:6){
            if copies {CopySign(done:copied,quiet:ink,lit:ink)}
            Text(title).cardText(.title,ink,minimum:0.69)
        }.padding(.horizontal,9).frame(width:copies ? 112:156,height:36)
            .background(InkColor.mint,in:RoundedRectangle(cornerRadius:12,style:.continuous)).contentShape(Rectangle())
    }
    private func chip(_ title:String,copies:Bool=false,_ run:@escaping ()->Void)->some View {
        Button(action:run) {chipLabel(title,copies:copies)}
    }
    private func clear(){
        revision=UUID();position=nil
        picker?.cancel(nil);picker=nil
        job?.cancel();job=nil;source=nil;current=nil;expanded=false;failure=nil
        feedback?.cancel();feedback=nil;copied=false
    }
    private func choose(){
        guard !sample,picker==nil else{return}
        let token=revision
        let panel=NSOpenPanel()
        picker=panel
        panel.allowedContentTypes=[.pdf,.image];panel.canChooseDirectories=false
        panel.allowsMultipleSelection=false
        let question=DeskQuestion(panel)
        panel.begin {response in
            question.end()
            guard token==revision,picker===panel else{return}
            picker=nil
            if response == .OK,let url=panel.url {scan(url,1)}
        }
    }
    private func turn(_ offset:Int){
        guard let url=source,let page=position,(1...page.count).contains(page.page+offset) else{return}
        scan(url,page.page+offset)
    }
    private func scan(_ url:URL,_ page:Int){
        guard !sample else{return}
        let total=source==url ? position?.count:nil
        clear();source=url
        if let total {position=(page,total)}
        let token=revision
        job=Task { @MainActor in
            let worker=Task.detached(priority:.userInitiated){try LensPage.read(url,page:page)}
            let outcome=await withTaskCancellationHandler(operation:{await worker.result},onCancel:{worker.cancel()})
            guard !Task.isCancelled,token==revision else{return}
            switch outcome {
            case .success(let result):
                position=(result.page,result.count)
                current=result
                #if ORBIT_INK_QA
                Self.finished?(result)
                #endif
            case .failure(LensPage.Problem.tooLarge):
                failure=url.pathExtension.lowercased()=="pdf" ? orbitText("PDF · En çok 64 MiB","PDF · 64 MiB max"):orbitText("Dosya çok büyük","File too large")
            case .failure(LensPage.Problem.locked):failure=orbitText("Korumalı belge","Protected document")
            case .failure(LensPage.Problem.copyRestricted):failure=orbitText("Kopyalamaya izin yok","Copying isn’t allowed")
            case .failure(LensPage.Problem.longText):failure=orbitText("Sayfa metni · En çok 512 KiB","Page text · 512 KiB max")
            case .failure:failure=orbitText("Okunamadı","Cannot read")
            }
            job=nil
        }
    }
    private func copy(){
        guard !sample,let result=current,!result.text.isEmpty else{return}
        _=write(result.text)
    }
    private func write(_ text:String)->Bool {
        guard !sample,current != nil,!busy,!text.isEmpty else{return false}
        let paste=NSPasteboard.general
        paste.clearContents()
        guard paste.setString(text,forType:.string) else{return false}
        copied=true;feedback?.cancel()
        feedback=Task{@MainActor in
            try? await Task.sleep(for:.milliseconds(1350))
            if !Task.isCancelled {copied=false}
        }
        return true
    }
}

private struct LensArtwork:View {
    let moving:Bool
    @State private var sweep=false
    private var center:CGFloat {moving ? (sweep ? 109:24):83}
    private let light=Color.rgb(0xff829d)
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:11)
                .fill(LinearGradient(colors:[Color.rgb(0xf66284),Color.rgb(0x803764),Color.rgb(0x310f39)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .frame(width:76,height:95).rotationEffect(.degrees(-13)).offset(x:-3,y:3)
            RoundedRectangle(cornerRadius:10)
                .fill(LinearGradient(colors:[Color.rgb(0xfff9ed),Color.rgb(0xffd8ca),Color.rgb(0xcf637b)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(alignment:.topLeading){
                    VStack(alignment:.leading,spacing:6){
                        HStack(alignment:.top,spacing:6){
                            Text("Aa").font(.system(size:21,weight:.bold,design:.serif)).tracking(-1)
                            VStack(alignment:.leading,spacing:4){
                                Capsule().frame(width:19,height:3)
                                Capsule().frame(width:16,height:3)
                            }.padding(.top,7)
                        }
                        ForEach(0..<6,id:\.self){index in
                            Capsule().frame(width:[53,49,36,53,46,31][index],height:3.3)
                        }
                    }.foregroundStyle(Color.rgb(0x542335)).padding(11)
                }
                .frame(width:77,height:104)
                .shadow(color:.black.opacity(0.34),radius:5,y:3).rotationEffect(.degrees(7)).offset(x:4)
            Canvas{ctx,size in
                for i in [0,1] { for j in [0,1] {
                    var corner=ctx
                    corner.translateBy(x:i==0 ? 3:109,y:j==0 ? 4:128)
                    corner.scaleBy(x:i==0 ? 1:-1,y:j==0 ? 1:-1)
                    var p=Path();p.move(to:CGPoint(x:0,y:15))
                    p.addLine(to:CGPoint(x:0,y:7))
                    p.addQuadCurve(to:CGPoint(x:7,y:0),control:CGPoint.zero)
                    p.addLine(to:CGPoint(x:15,y:0))
                    corner.stroke(p,with:.color(light),style:StrokeStyle(lineWidth:3,lineCap:.round))
                }}
            }
            ZStack {
                LinearGradient(colors:[.clear,light.opacity(0.68),.clear],startPoint:.top,endPoint:.bottom)
                    .frame(width:116,height:32)
                    .mask(LinearGradient(colors:[.clear,.white,.white,.white,.clear],startPoint:.leading,endPoint:.trailing))
                    .blendMode(.plusLighter)
                Capsule().fill(.white).frame(width:105,height:2)
                Circle().fill(.white).frame(width:5).offset(x:-51)
            }.position(x:56,y:center)
        }.frame(width:112,height:132)
        .onChange(of:moving,initial:true){_,active in
            if active {
                withAnimation(.easeInOut(duration:1.5).repeatForever(autoreverses:true)){sweep=true}
            } else {sweep=false}
        }
    }
}
