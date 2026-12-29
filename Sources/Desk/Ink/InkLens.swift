import SwiftUI
import PDFKit
import UniformTypeIdentifiers

/// Only the explicitly supplied, local page is opened. The result is transient
/// UI state. Neither the source nor the extracted text is written to a Tile.
struct LensPage: Equatable, Sendable {
    let page:Int
    let count:Int
    let text:String
    var words:Int {text.split(whereSeparator:\.isWhitespace).count}
    enum Problem:Error {case unreadable, tooLarge}
    static func read(_ source:URL,page:Int) throws -> LensPage {
        guard let url=ShelfItems.valid(source),url.isFileURL,page>=1 else{throw Problem.unreadable}
        let access=url.startAccessingSecurityScopedResource()
        defer{if access {url.stopAccessingSecurityScopedResource()}}
        guard ShelfItems.previewable(url),
              let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size>0 else{throw Problem.unreadable}
        guard size<=64*1024*1024 else{throw Problem.tooLarge}
        try Task.checkCancellation()
        return try autoreleasepool {
            let text:String
            var count=1
            if url.pathExtension.lowercased()=="pdf" {
                guard let doc=PDFDocument(url:url), !doc.isLocked, doc.allowsCopying,
                      page<=doc.pageCount, let sheet=doc.page(at:page-1) else{throw Problem.unreadable}
                count=doc.pageCount
                let embedded=(sheet.string ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
                if !embedded.isEmpty {text=embedded}
                else {
                    try Task.checkCancellation()
                    let (image,_)=try WorkImageEngine.renderPDF(url,page:page)
                    text=try WorkImageEngine.scan(image,qr:false)
                }
            } else {
                guard page==1 else{throw Problem.unreadable}
                let image=try WorkImageEngine.thumbnail(url,side:3200)
                try Task.checkCancellation()
                text=try WorkImageEngine.scan(image,qr:false)
            }
            try Task.checkCancellation()
            guard text.utf8.count<=512*1024 else{throw Problem.tooLarge}
            return Self(page:page,count:count,text:text.trimmingCharacters(in:.whitespacesAndNewlines))
        }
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
    @State private var source:URL?
    @State private var failure:String?
    @State private var job:Task<Void,Never>?
    @State private var copied=false
    @State private var target=false
    @State private var expanded=false
    @State private var feedback:Task<Void,Never>?
    private let rose=Color.rgb(0xffafbb)
    private var busy:Bool {job != nil}
    private var words:Int {sample ? 47:(current?.words ?? 0)}
    private var headline:String {
        if target{return orbitText("Buraya bırak","Drop here")}
        if busy{return orbitText("Okunuyor","Reading")}
        if let failure{return failure}
        if words>0{return orbitText("\(words) kelime",words==1 ? "1 word":"\(words) words")}
        if current != nil{return orbitText("Metin yok","No text")}
        return orbitText("Görsel veya PDF","Image or PDF")
    }

    var body:some View {
        Group {
            if sample {face}
            else {
                face.dropDestination(for:URL.self,action:{urls,_ in
                    guard urls.count==1,let url=urls.first,url.isFileURL else{return false}
                    scan(url,1);return true
                },isTargeted:{target=$0})
                .onDisappear {clear()}
            }
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
    }
    private var face:some View {
        ZStack {
            InkColor.black
            LensArtwork(moving:live && !reduce && (busy || target || sample))
                .frame(width:112,height:132).position(x:70,y:84)
                .scaleEffect(target && !reduce ? 1.035:1)
                .animation(reduce ? nil:.smooth(duration:0.16),value:target)
                .accessibilityHidden(true).allowsHitTesting(false)
            HStack(spacing:6){
                Text(orbitText("Metin Merceği","Text Lens")).foregroundStyle(rose)
                    .font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength:0)
                if !sample && (source != nil || busy || failure != nil){
                    icon("xmark",orbitText("Temizle","Clear")){clear()}
                }
            }.frame(width:164).position(x:218,y:31)
            Text(headline).font(.system(size:26,weight:.semibold)).tracking(-0.85)
                .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.58)
                .frame(width:164,alignment:.leading).position(x:218,y:67)
            if let p=current,p.count>1 {
                HStack(spacing:8){
                    icon("chevron.left",orbitText("Önceki sayfa","Previous page")){turn(-1)}.disabled(p.page<=1 || busy)
                    Text("\(p.page) / \(p.count)").font(.system(size:13,weight:.medium)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6).frame(width:80)
                    icon("chevron.right",orbitText("Sonraki sayfa","Next page")){turn(1)}.disabled(p.page>=p.count || busy)
                }.foregroundStyle(.white).position(x:214,y:97)
            }
            HStack(spacing:7){
                if words>0 && !busy {
                    chip(copied ? "checkmark":"doc.on.doc",copied ? orbitText("Kopyalandı","Copied"):orbitText("Kopyala","Copy")){copy()}
                    Button {expanded=true} label:{Image(systemName:"eye.fill").frame(width:36,height:36)
                        .background(Color.white.opacity(0.12),in:Circle())}
                        .help(orbitText("Metni incele","Review text"))
                        .accessibilityLabel(orbitText("Metni incele","Review text"))
                        .popover(isPresented:$expanded){
                            VStack(alignment:.leading,spacing:12){
                                HStack {
                                    Text(orbitText("Metin Merceği","Text Lens")).font(.headline)
                                    Spacer()
                                    Button(orbitText("Kapat","Close")){expanded=false}
                                }
                                ScrollView { Text(verbatim:current?.text ?? "").textSelection(.enabled)
                                    .frame(maxWidth:.infinity,alignment:.topLeading).lineSpacing(3) }
                            }.padding(18).frame(width:352,height:294)
                        }
                }else if busy{
                    chip("stop.fill",orbitText("Durdur","Stop")){clear()}
                }else{
                    chip("folder.fill",orbitText("Dosya seç","Choose file")){choose()}
                }
            }.buttonStyle(.plain).foregroundStyle(.white)
             .frame(width:164,alignment:.leading).position(x:218,y:current?.count ?? 1 > 1 ? 132:120)
        }.frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
    }
    private func icon(_ symbol:String,_ label:String,_ run:@escaping ()->Void)->some View {
        Button(action:run){Image(systemName:symbol).font(.system(size:12,weight:.bold))
            .frame(width:26,height:26).background(.white.opacity(0.12),in:Circle())}
        .buttonStyle(.plain).foregroundStyle(.white).help(label).accessibilityLabel(label)
    }
    private func chip(_ symbol:String,_ title:String,_ run:@escaping ()->Void)->some View {
        Button(action:run) {
            HStack(spacing:6){
                Image(systemName:symbol).font(.system(size:13,weight:.bold))
                Text(title).font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.69)
            }.padding(.horizontal,9).frame(width:words>0 ? 119:145,height:36)
            .foregroundStyle(InkColor.black).background(rose,in:Capsule())
        }
    }
    private func clear(){
        job?.cancel();job=nil;source=nil;current=nil;expanded=false;failure=nil
        feedback?.cancel();feedback=nil;copied=false
    }
    private func choose(){
        guard !sample else{return}
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.pdf,.image];panel.canChooseDirectories=false
        panel.allowsMultipleSelection=false
        panel.begin { response in if response == .OK, let url=panel.url {scan(url,1)} }
    }
    private func turn(_ offset:Int){
        guard let url=source,let page=current else{return}
        scan(url,page.page+offset)
    }
    private func scan(_ url:URL,_ page:Int){
        guard !sample else{return}
        clear();source=url
        job=Task { @MainActor in
            let worker=Task.detached(priority:.userInitiated){try LensPage.read(url,page:page)}
            let outcome=await withTaskCancellationHandler(operation:{await worker.result},onCancel:{worker.cancel()})
            guard !Task.isCancelled else{return}
            switch outcome {
            case .success(let result):
                current=result
                #if ORBIT_INK_QA
                Self.finished?(result)
                #endif
            case .failure(LensPage.Problem.tooLarge):failure=orbitText("Dosya çok büyük","File too large")
            case .failure:failure=orbitText("Okunamadı","Cannot read")
            }
            job=nil
        }
    }
    private func copy(){
        guard !sample,let result=current,!result.text.isEmpty else{return}
        let paste=NSPasteboard.general
        paste.clearContents()
        guard paste.setString(result.text,forType:.string) else{return}
        copied=true;feedback?.cancel()
        feedback=Task{@MainActor in
            try? await Task.sleep(for:.milliseconds(1350))
            if !Task.isCancelled {copied=false}
        }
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
                    .shadow(color:.red,radius:2).shadow(color:light,radius:6)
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
