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
    /// How far the text that was found has marked itself and its words have been counted, from 0 to 1.
    @State private var found=0.0
    @State private var way=PageWay()
    private var busy:Bool {job != nil}
    private var words:Int {sample ? 47:(current?.words ?? 0)}
    private var marked:Double {sample || reduce ? (words>0 ? 1:0):found}
    private var title:String {
        if target{return orbitText("Buraya bırak","Drop here")}
        if busy{return orbitText("Taranıyor…","Scanning…")}
        if let failure{return failure}
        if current != nil{return orbitText("Metin bulunamadı","No text found")}
        return orbitText("Görsel veya PDF","Image or PDF")
    }
    /// Which file it is about, or what to do first.
    private var note:String {
        if target{return orbitText("Görsel veya PDF","Image or PDF")}
        return source?.lastPathComponent ?? orbitText("Buraya bırak ya da seç","Drop it here or choose")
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
                // The text is there first, then it marks itself.
                .onChange(of:current) {_,page in
                    guard page != nil else{return}
                    withAnimation(.linear(duration:CardArrival.length)) {found=1}
                }
            }
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
    }
    private var face:some View {
        ZStack(alignment:.topLeading) {
            InkColor.black
            LensArtwork(found:marked,page:position?.page ?? 1,reading:busy,moving:live && !reduce,open:target,way:way)
                .scaleEffect(target && !reduce ? 1.03:1).offset(x:20,y:20)
                .accessibilityHidden(true).allowsHitTesting(false)
            column.frame(width:160,height:131,alignment:.topLeading).offset(x:140,y:17)
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
            .animation(CardLook.travel(reduced:reduce),value:target)
    }
    private var column:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:6) {
                Text(orbitText("Metin Merceği","Text Lens")).cardText(.label)
                Spacer(minLength:0)
                if !sample && (source != nil || busy || failure != nil) {
                    icon("xmark",orbitText("Temizle","Clear")) {follow {clear()}}.transition(.opacity)
                }
            }.frame(height:18)
            ZStack(alignment:.topLeading) {headline}.padding(.top,4)
            if let p=position,p.count>1 {pager(p.page,p.count).transition(.opacity)}
            Spacer(minLength:0)
            buttons.frame(height:36)
        }
    }
    /// The number of words leads. Without one the card says what it waits for, what it does or what went wrong.
    @ViewBuilder private var headline:some View {
        if words>0 && !busy && !target {
            CardNumber(run:marked,value:Double(words),unit:orbitText("kelime",words==1 ? "word":"words"),
                       role:words<1000 ? .hero:.figure) {OrbitFormat.current.number($0.rounded(),grouping:true)}
                .frame(height:44).accessibilityElement(children:.ignore)
                .accessibilityLabel(orbitText("\(words) kelime",words==1 ? "1 word":"\(words) words")).transition(.opacity)
        } else {
            let failed=failure != nil && !busy && !target
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(CardLook.Role.title.font).foregroundStyle(InkColor.hex(failed ? CardLook.critical:CardLook.text))
                    .lineLimit(position == nil ? 2:1).minimumScaleFactor(0.8)
                Text(verbatim:note).cardText(.note).truncationMode(.middle).help(note)
            }.padding(.top,position == nil ? 6:0).transition(.opacity)
        }
    }
    private func pager(_ page:Int,_ count:Int)->some View {
        HStack(spacing:8) {
            icon("chevron.left",orbitText("Önceki sayfa","Previous page"),rest:page<=1) {turn(-1)}
            HStack(spacing:0) {
                RollingDigits(text:String(page),height:16,down:way.side<0,still:reduce)
                Text(verbatim:" / \(count)")
            }.cardText(.label).accessibilityElement(children:.ignore).accessibilityLabel("\(page) / \(count)")
            icon("chevron.right",orbitText("Sonraki sayfa","Next page"),rest:page>=count) {turn(1)}
        }.frame(height:24)
    }
    private var buttons:some View {
        HStack(spacing:8) {
            if sample || (words>0 && !busy) {
                Button {follow {copy()}} label:{copyLabel}.buttonStyle(PlateButton(main:true,height:36))
                Button {expanded=true} label:{Image(systemName:"eye").font(.system(size:14,weight:.medium)).frame(width:14)}
                    .buttonStyle(PlateButton(height:36)).help(orbitText("Metni incele","Review text"))
                    .accessibilityLabel(orbitText("Metni incele","Review text"))
                    .popover(isPresented:$expanded) {
                        if let result=current {
                            let token=revision
                            LensReview(page:result,pdf:source?.pathExtension.lowercased()=="pdf",
                                active:{expanded && token==revision && current==result},
                                copy:{text in write(text)},close:{expanded=false})
                                .id(token)
                        }
                    }
            } else if busy {
                Button(orbitText("Durdur","Stop")) {follow {clear()}}.buttonStyle(PlateButton(height:36))
            } else {
                Button(source==nil ? orbitText("Dosya seç","Choose file"):orbitText("Yeniden seç","Choose again")) {choose()}
                    .buttonStyle(PlateButton(main:true,height:36))
            }
        }
    }
    private var copyLabel:some View {
        HStack(spacing:6) {
            ZStack {
                if copied {WorkCheck(color:InkColor.hex(CardLook.onAccent)).transition(.opacity)}
                else {Image(systemName:"doc.on.doc").font(.system(size:13,weight:.medium)).transition(.opacity)}
            }.frame(width:14)
            Text(copied ? orbitText("Kopyalandı","Copied"):orbitText("Kopyala","Copy"))
        }
    }
    private func icon(_ symbol:String,_ label:String,rest:Bool=false,_ run:@escaping ()->Void)->some View {
        Button(action:run) {
            Image(systemName:symbol).font(.system(size:12,weight:.medium)).foregroundStyle(InkColor.white.opacity(rest ? 0.42:1))
                .frame(width:24,height:24).background(Color.white.opacity(0.07),in:CardLook.corner(24)).contentShape(Rectangle())
        }.buttonStyle(CardPress()).keyboardRest(rest,dim:1).help(label).accessibilityLabel(label)
    }
    /// The eye follows what a click did. A key is answered at once.
    private func follow(_ change:()->Void) {
        withTransaction(PagePassage.change(still:reduce,after:NSApp?.currentEvent?.type)) {change()}
    }
    private func clear(){
        revision=UUID();position=nil
        picker?.cancel(nil);picker=nil
        job?.cancel();job=nil;source=nil;current=nil;expanded=false;failure=nil
        feedback?.cancel();feedback=nil;copied=false
        // The next page begins without marks. They do not go back one by one.
        withTransaction(Transaction(animation:nil)) {found=0}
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
        // The next page comes from the right, the one before from the left.
        way.side=offset>0 ? 1:-1
        follow {scan(url,page.page+offset)}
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
            withAnimation(CardLook.motion(.change,reduced:reduce)) {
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
            if !Task.isCancelled {withAnimation(CardLook.motion(.change,reduced:reduce)) {copied=false}}
        }
        return true
    }
}

/// The page that is read, between the four corners of the lens. A line goes over it while Orbit reads, and every line of
/// text that was found marks itself, the first one first.
private struct LensArtwork:View,Animatable {
    /// How much of the text is marked, from 0 to 1.
    var found:Double
    let page:Int
    let reading:Bool
    let moving:Bool
    /// A file hangs over the card.
    let open:Bool
    let way:PageWay
    private static let lines:[CGFloat]=[34,52,48,36,52,44,28]
    var animatableData:Double { get {found} set {found=newValue} }

    var body:some View {
        ZStack {
            sheet.id(page).transition(PagePassage(way:way))
            if reading {LensScan(moving:moving).frame(width:90,height:100).transition(.opacity)}
            LensCorners().stroke(InkColor.hex(open ? CardLook.accent:CardLook.quiet),style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round))
                .padding(1.25)
        }.frame(width:106,height:128)
    }
    private var sheet:some View {
        VStack(alignment:.leading,spacing:8) {
            ForEach(Self.lines.indices,id:\.self) {index in line(index)}
        }.frame(width:52,alignment:.leading).frame(width:76,height:100)
            .background(InkColor.hex(CardLook.active),in:RoundedRectangle(cornerRadius:8,style:.continuous))
    }
    private func line(_ index:Int)->some View {
        let share=CardArrival.share(found,index,of:Self.lines.count)
        return ZStack {
            Capsule().fill(InkColor.hex(0x5C6068))
            Capsule().fill(InkColor.white).mask {PartShape(share:share).fill(.black)}
        }.frame(width:Self.lines[index],height:index==0 ? 7:4)
    }
}

private struct LensCorners:Shape {
    func path(in rect:CGRect)->Path {
        var path=Path()
        for right in [false,true] {
            for below in [false,true] {
                let x=right ? rect.maxX:rect.minX,y=below ? rect.maxY:rect.minY
                let dx:CGFloat=right ? -1:1,dy:CGFloat=below ? -1:1
                path.move(to:CGPoint(x:x,y:y+15*dy))
                path.addLine(to:CGPoint(x:x,y:y+8*dy))
                path.addQuadCurve(to:CGPoint(x:x+8*dx,y:y),control:CGPoint(x:x,y:y))
                path.addLine(to:CGPoint(x:x+15*dx,y:y))
            }
        }
        return path
    }
}

/// The line over the page. Core Animation moves it, so the card itself rests. With less motion it stands still.
private struct LensScan:NSViewRepresentable {
    let moving:Bool
    func makeNSView(context:Context)->LensScanStage {LensScanStage(frame:.zero)}
    func updateNSView(_ view:LensScanStage,context:Context) {view.show(moving)}
}

@MainActor final class LensScanStage:LayerStage {
    private var moving=false,began=0.0,room=CGSize.zero

    func show(_ next:Bool) {
        guard next != moving else{return}
        if next {began=EndlessMotion.moment.media}
        moving=next
        rebuild()
    }
    override func layout() {
        super.layout()
        if room != bounds.size {rebuild()}
    }
    /// Down the page and up again, slower at both ends. A share of its height for a share of the round.
    nonisolated static func place(_ share:Double)->Double {0.06+0.44*(1-cos(2*Double.pi*share))}

    override func compose() {
        guard let stage=layer,bounds.width>0 else{return}
        room=bounds.size
        stage.sublayers=nil
        let height=bounds.height,mark=CALayer(),line=CALayer(),dot=CALayer()
        mark.bounds=CGRect(x:0,y:0,width:bounds.width,height:8)
        mark.position=CGPoint(x:bounds.midX,y:bounds.midY)
        line.frame=CGRect(x:0,y:3,width:bounds.width,height:2)
        line.backgroundColor=NSColor(InkColor.mint).cgColor
        line.cornerRadius=1
        dot.frame=CGRect(x:0,y:0,width:8,height:8)
        dot.backgroundColor=NSColor(InkColor.mint).cgColor
        dot.cornerRadius=4
        mark.addSublayer(line)
        mark.addSublayer(dot)
        stage.addSublayer(mark)
        guard moving else{return}
        EndlessMotion.play(mark,"position.y",every:2.4,began:began,steps:32) {share in CGFloat(Self.place(share))*height}
    }
}
