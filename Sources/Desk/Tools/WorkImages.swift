import SwiftUI
import UniformTypeIdentifiers
import Vision
import CoreImage
import ImageIO

private enum WorkImageError:LocalizedError {
    case cannotRead,cannotConvert,qr,tooLarge
    var errorDescription:String? {
        switch self {
        case .cannotRead:return orbitText("Bir görsel ya da kilitsiz PDF seç.","Choose an image or unlocked PDF.")
        case .cannotConvert:return orbitText("Dönüştürülemedi. Boyutu veya biçimi değiştir.","Couldn’t convert. Change the size or format.")
        case .qr:return orbitText("QR kodu için daha kısa bir metin dene.","Try a shorter text for the QR code.")
        case .tooLarge:return orbitText("Tam boy sınırı 48 MP. Yeniden boyutlandır.","Full-size limit is 48 MP. Resize the image.")
        }
    }
}

private enum WorkImageAction:CaseIterable {
    case convert,resize,pdf,text,readQR,writeQR
    var title:String {
        switch self {
        case .convert:return orbitText("Görsel dönüştür","Convert image")
        case .resize:return orbitText("Yeniden boyutlandır","Resize")
        case .pdf:return orbitText("PDF sayfası","PDF page")
        case .text:return orbitText("Metni tanı","Recognize text")
        case .readQR:return orbitText("QR oku","Read QR")
        case .writeQR:return orbitText("QR oluştur","Create QR")
        }
    }
}

enum WorkImageEngine {
    static func encode(_ cg:CGImage, type:UTType) throws -> Data {
        let buffer = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(buffer,type.identifier as CFString,1,nil) else { throw WorkImageError.cannotConvert }
        CGImageDestinationAddImage(writer,cg,nil)
        guard CGImageDestinationFinalize(writer) else { throw WorkImageError.cannotConvert }
        return buffer as Data
    }

    static func generate(_ value: String) throws -> Data {
        guard !value.isEmpty, value.utf8.count <= 2300,
              let filter = CIFilter(name:"CIQRCodeGenerator",parameters:["inputMessage":Data(value.utf8),"inputCorrectionLevel":"M"]),
              let input = filter.outputImage else { throw WorkImageError.qr }
        let scaled = input.transformed(by:CGAffineTransform(scaleX:8,y:8))
        let background = CIImage(color:.white).cropped(to:scaled.extent.insetBy(dx:-32,dy:-32))
        guard let cg = CIContext(options:[.useSoftwareRenderer:true])
            .createCGImage(scaled.composited(over:background),from:background.extent) else { throw WorkImageError.qr }
        return try encode(cg,type:.png)
    }

    static func thumbnail(_ url:URL, side:Int?) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { throw WorkImageError.cannotRead }
        let maximum=try safeSize(width:width,height:height,side:side)
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailWithTransform:true,
                                       kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:min(maximum,side ?? maximum)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else { throw WorkImageError.cannotRead }
        return image
    }

    static func renderPDF(_ url:URL,page:Int) throws -> (CGImage,Int) {
        guard page>0,let pdf = CGPDFDocument(url as CFURL),pdf.isUnlocked,page<=pdf.numberOfPages,let sheet = pdf.page(at:page) else {
            throw WorkImageError.cannotRead
        }
        let rect = sheet.getBoxRect(.cropBox)
        let rotated = sheet.rotationAngle % 180 != 0
        let maxSide = max(rect.width,rect.height)
        guard rect.width.isFinite,rect.height.isFinite,rect.width>0,rect.height>0,maxSide.isFinite,maxSide > 0 else { throw WorkImageError.cannotConvert }
        let scale = min(2,4096/maxSide)
        let bounds = CGRect(x:0,y:0,width:(rotated ? rect.height : rect.width) * scale,
                            height:(rotated ? rect.width : rect.height) * scale).integral
        guard let context = CGContext(data:nil,width:Int(bounds.width),height:Int(bounds.height),bitsPerComponent:8,
                                      bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw WorkImageError.cannotConvert
        }
        context.setFillColor(CGColor(gray:1,alpha:1))
        context.fill(bounds)
        draw(sheet,on:context,filling:bounds)
        guard let image = context.makeImage() else { throw WorkImageError.cannotConvert }
        return (image,pdf.numberOfPages)
    }

    /// The transform of a page makes it smaller where it has to, but never larger. So the page keeps its size in points
    /// and the context grows, or the page would stand small in the middle of a larger picture.
    static func draw(_ page:CGPDFPage,on context:CGContext,filling bounds:CGRect) {
        let rect=page.getBoxRect(.cropBox),rotated=page.rotationAngle%180 != 0
        let box=CGRect(x:0,y:0,width:rotated ? rect.height:rect.width,height:rotated ? rect.width:rect.height)
        context.scaleBy(x:bounds.width/box.width,y:bounds.height/box.height)
        context.concatenate(page.getDrawingTransform(.cropBox,rect:box,rotate:0,preserveAspectRatio:true))
        context.drawPDFPage(page)
    }

    static func scan(_ image:CGImage, qr:Bool) throws -> String {
        let handler = VNImageRequestHandler(cgImage:image)
        if qr {
            let request = VNDetectBarcodesRequest()
            request.symbologies = [.qr]
            try handler.perform([request])
            return (request.results ?? []).compactMap(\.payloadStringValue).joined(separator:"\n")
        } else {
            func read(_ level:VNRequestTextRecognitionLevel) throws -> String {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = level
                request.automaticallyDetectsLanguage = true
                try handler.perform([request])
                return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
            }
            // The accurate reader prepares a model first, which can fail on a
            // Mac without room or hardware for it. The fast one always starts.
            do {return try read(.accurate)} catch {return try read(.fast)}
        }
    }
}

extension WorkImageEngine {
    static func safeSize(width:Int,height:Int,side:Int?)throws->Int {
        guard width>0,height>0 else{throw WorkImageError.cannotRead}
        if let side {
            guard side>0,side<=4096 else{throw WorkImageError.tooLarge}
            return min(max(width,height),side)
        }
        guard width<=48_000_000/height else{throw WorkImageError.tooLarge}
        return max(width,height)
    }
    static func pixels(_ source:URL)throws->String {
        guard let input=CGImageSourceCreateWithURL(source as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary),
              let data=CGImageSourceCopyPropertiesAtIndex(input,0,nil) as? [CFString:Any],
              let width=data[kCGImagePropertyPixelWidth] as? Int,let height=data[kCGImagePropertyPixelHeight] as? Int
        else{throw WorkImageError.cannotRead}
        let rotated=(5...8).contains(data[kCGImagePropertyOrientation] as? Int ?? 1)
        return rotated ? "\(height) × \(width)":"\(width) × \(height)"
    }
    static func save(_ data:Data,to destination:URL,source:URL?,
                     write:(FileHandle,Data)throws->Void={try $0.write(contentsOf:$1)})throws {
        guard destination.isFileURL,source?.standardizedFileURL != destination.standardizedFileURL else{throw WorkImageError.cannotConvert}
        // An ordinary file of the person, readable like any other picture.
        try ShelfPacket.place(data,at:destination,mode:0o666,write:write)
    }
}

private struct WorkImageResult {
    var inputSize=""
    var data:Data?
    var thumbnail:CGImage?
    var pixels=""
    var text=""
    var pages=1

    static func execute(source:URL?,mode:WorkImageAction,side:Int,selected:Int,code:String,type:UTType)throws->Self {
        var result=Self()
        let data:Data
        if mode == .writeQR {data=try WorkImageEngine.generate(code)}
        else {
            guard let source,source.isFileURL,
                  try source.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile==true else{throw WorkImageError.cannotRead}
            if mode == .pdf {
                let (image,count)=try WorkImageEngine.renderPDF(source,page:selected)
                data=try WorkImageEngine.encode(image,type:type)
                result.pages=count
            } else {
                if mode == .readQR || mode == .text {
                    let image=try WorkImageEngine.thumbnail(source,side:4096)
                    result.text=try WorkImageEngine.scan(image,qr:mode == .readQR)
                    return result
                }
                let cg=try WorkImageEngine.thumbnail(source,side:mode == .resize ? side:nil)
                data=try WorkImageEngine.encode(cg,type:type)
                result.inputSize=try WorkImageEngine.pixels(source)
            }
        }
        guard let output=CGImageSourceCreateWithData(data as CFData,nil),
              let info=CGImageSourceCopyPropertiesAtIndex(output,0,nil) as? [CFString:Any],
              let width=info[kCGImagePropertyPixelWidth] as? Int,let height=info[kCGImagePropertyPixelHeight] as? Int,
              let preview=CGImageSourceCreateThumbnailAtIndex(output,0,
                [kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceCreateThumbnailFromImageAlways:true,
                 kCGImageSourceThumbnailMaxPixelSize:640] as CFDictionary) else{throw WorkImageError.cannotConvert}
        result.thumbnail=preview
        result.data=data
        result.pixels="\(width) × \(height)"
        return result
    }
}

/// How large the picture was and how large it will be. The picture itself stands once above it.
struct WorkImageSizes:View {
    let from:String
    let to:String
    var body:some View {
        HStack(spacing:8) {
            if !from.isEmpty {
                Text(verbatim:from).cardText(.label,WorkInk.gray)
                Image(systemName:"arrow.right").font(.system(size:11,weight:.semibold)).foregroundStyle(WorkInk.gray).accessibilityHidden(true)
            }
            Text(verbatim:to+" px").cardText(.label,from.isEmpty ? WorkInk.gray:WorkInk.white).workReading(to)
        }.monospacedDigit().accessibilityElement(children:.combine)
    }
}

struct WorkImages:View {
    @State private var mode=WorkImageAction.resize
    @State private var format="png"
    @State private var length=1200
    @State private var page=1
    @State private var pages=1
    @State private var source:URL?
    @State private var result:WorkImageResult?
    @State private var qrInput=""
    @State private var problem:WorkImageError?
    @State private var saved:Bool?
    @State private var job:UUID?
    @State private var targeted=false
    private enum Control:Hashable {case other,next}
    @FocusState private var focused:Control?
    @Environment(\.workStill) private var still
    /// Every control rests by itself meanwhile, so the one under the keyboard keeps it.
    private var busy:Bool {job != nil}
    init(example:Bool=false) {
        guard example,let photo=CardSamples.photo else{return}
        _result=State(initialValue:WorkImageResult(inputSize:"2400 × 1800",data:Data(),thumbnail:photo,pixels:"1200 × 900"))
    }
    private var fileType:UTType {mode == .writeQR ? .png:UTType(filenameExtension:format) ?? .png}
    private var reading:Bool {mode == .readQR || mode == .text}
    /// The name says what happens, the picture is the result, and the next step is always the
    /// button at the lower right: choose a file, then save or copy what came out of it.
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                WorkTitleMenu(title:mode.title,label:orbitText("İşlem","Action"),commands:WorkImageAction.allCases.map {action in
                    WorkCommand(action.title,checked:action == mode) {if !busy {mode=action}}
                }).keyboardRest(busy,dim:1)
                if result != nil || focused == .other,mode != .writeQR {
                    WorkButton(orbitText("Başka dosya seç","Choose another file"),symbol:"folder",iconOnly:true,size:.regular,action:pick)
                        .keyboardRest(busy).focused($focused,equals:.other)
                }
            }.frame(height:32)
            if mode == .writeQR {
                HStack(spacing:8) {
                    TextField(orbitText("Metin veya adres","Text or address"),text:$qrInput)
                        .textFieldStyle(.roundedBorder).onSubmit{process()}.widgetInput().keyboardRest(busy,dim:1)
                    WorkButton(orbitText("Oluştur","Create"),result == nil ? WorkInk.ice:nil,size:.regular){process()}.keyboardRest(busy || qrInput.isEmpty)
                }.frame(height:32).padding(.top,8)
            }
            ZStack {
                if let result {preview(result).id(result.pixels).transition(.opacity)}
                else if job != nil {ProgressView()}
                else {empty}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
                // Only what comes fades in. What is hidden or forgotten goes at once.
                .animation(result == nil ? nil:CardLook.motion(.arrive,reduced:still),value:result?.pixels)
                .padding(.top,8)
            line.frame(height:24)
            HStack(spacing:6) {
                if mode == .resize {
                    MoneyChoice(orbitText("Uzun kenar","Longer side"),code:String(length)+" px",width:90,
                                [800,1200,1600,2400,3200].map {side in WorkCommand(String(side)+" px",checked:side == length) {if !busy {length=side}}}).keyboardRest(busy,dim:1)
                }
                if !reading,mode != .writeQR {
                    MoneyChoice(orbitText("Biçim","Format"),code:format.uppercased(),width:72,
                                ["png","jpg","heic"].map {type in WorkCommand(type.uppercased(),checked:type == format) {if !busy {format=type}}}).keyboardRest(busy,dim:1)
                }
                Spacer(minLength:0)
                next.keyboardRest(busy).focused($focused,equals:.next)
            }.frame(height:32).padding(.top,6)
        }
        .padding(CardLook.inset-WidgetSize.inset)
        // The next step is another button when a result comes, in the same place.
        .keyboardPass($focused,when:[result?.text.isEmpty == false,result?.data != nil]) {$0}
        .workDropRim(targeted && mode != .writeQR,radius:WidgetSize.radius)
        .onDrop(of:[.fileURL],isTargeted:$targeted){providers in
            guard job==nil,mode != .writeQR,let provider=providers.first else{return false}
            let expected=mode
            _=provider.loadObject(ofClass:URL.self){url,_ in
                guard let url,url.isFileURL else{return}
                DispatchQueue.main.async {if mode==expected {load(url)}}
            }
            return true
        }
        .onChange(of:mode){_,_ in clear();source=nil;pages=1;page=1}
        .onChange(of:format){_,_ in process()}
        .onChange(of:length){_,_ in process()}
        .onChange(of:page){_,_ in if mode == .pdf {process()}}
        .onChange(of:qrInput){_,_ in clear()}
        .onDisappear{clear()}
        .workHideSensitive{clear();qrInput="";source=nil;pages=1;page=1}
        .task(id:job){
            guard let id=job else{return}
            let input=source,action=mode,side=length,index=page,code=qrInput,type=fileType
            do {
                let value=try await Task.detached(priority:.userInitiated){
                    try WorkImageResult.execute(source:input,mode:action,side:side,selected:index,code:code,type:type)
                }.value
                guard !Task.isCancelled,job==id else{return}
                result=value
                pages=value.pages
            } catch {
                guard !Task.isCancelled,job==id else{return}
                problem=error as? WorkImageError ?? .cannotConvert
                result=nil
            }
            job=nil
        }
    }
    private var empty:some View {
        VStack(spacing:12) {
            if mode == .writeQR {
                Image(systemName:"qrcode").font(.system(size:55,weight:.medium)).foregroundStyle(WorkInk.gray).accessibilityHidden(true)
            } else {
                WorkInputDrawing(kind:.dropTools,active:targeted,height:83)
            }
            Text(prompt).font(CardLook.Role.title.font).foregroundStyle(WorkInk.white)
                .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.center)
        }
    }
    /// One line for what the result is, or for why there is none.
    private var line:some View {
        HStack(spacing:6) {
            if let message=problem?.errorDescription {Text(message).cardText(.label,WorkInk.ember)}
            else if saved == false {Text(orbitText("Yeni, yazılabilir bir ad seç.","Choose a new, writable name.")).cardText(.label,WorkInk.ember)}
            else if let result,result.thumbnail != nil {WorkImageSizes(from:result.inputSize,to:result.pixels)}
            Spacer(minLength:0)
            if job != nil,result != nil {ProgressView().controlSize(.mini)}
            if mode == .pdf,pages>1 {pager}
        }
    }
    private var pager:some View {
        HStack(spacing:2) {
            turn("chevron.left",orbitText("Önceki sayfa","Previous page"),page-1)
            Text(verbatim:"\(page) / \(pages)").cardText(.label,WorkInk.white).fixedSize()
                .accessibilityLabel(orbitText("Sayfa \(page) / \(pages)","Page \(page) of \(pages)"))
            turn("chevron.right",orbitText("Sonraki sayfa","Next page"),page+1)
        }
    }
    private func turn(_ symbol:String,_ title:String,_ target:Int)->some View {
        let possible=(1...max(1,pages)).contains(target)
        return Button {if possible,!busy {page=target}} label:{
            Image(systemName:symbol).font(.system(size:12,weight:.semibold)).foregroundStyle(WorkInk.white).frame(width:26,height:24).contentShape(Rectangle())
        }.buttonStyle(CardPress(dims: true)).keyboardRest(busy || !possible).accessibilityLabel(title).help(title)
    }
    @ViewBuilder private var next:some View {
        if let text=result?.text,!text.isEmpty {
            WorkButton(orbitText("Metni kopyala","Copy text"),WorkInk.ice,symbol:"doc.on.doc",size:.regular){if !busy {workCopy(text)}}
        } else if result?.data != nil {
            WorkButton(saved == true ? orbitText("Kaydedildi","Saved"):orbitText("Kaydet…","Save…"),saved == true ? WorkInk.mint:WorkInk.ice,
                       symbol:saved == true ? "checkmark":"square.and.arrow.down",size:.regular,
                       hint:orbitText("Yeni bir dosyaya kaydeder. Kaynak değişmez.","Saves a new file. The original stays as it is."),action:save)
        } else if mode != .writeQR {
            WorkButton(orbitText("Dosya seç","Choose file"),WorkInk.ice,symbol:"folder",size:.regular,action:pick)
        }
    }
    private func pick() {
        guard !busy else{return}
        if let url=workChoose(mode == .pdf ? [.pdf]:[.image]).first {load(url)}
    }
    private var prompt:String {
        if mode == .writeQR {return orbitText("Kodu çevrimdışı PNG olarak oluştur","Create an offline PNG code")}
        return mode == .pdf ? orbitText("PDF bırak veya seç","Drop or choose a PDF"):
            orbitText("Görsel bırak veya seç","Drop or choose an image")
    }
    @ViewBuilder private func preview(_ value:WorkImageResult)->some View {
        if let thumb=value.thumbnail {
            Image(decorative:thumb,scale:1).resizable().interpolation(mode == .writeQR ? .none:.high)
                .scaledToFit().clipShape(RoundedRectangle(cornerRadius:10,style:.continuous))
        } else if !value.text.isEmpty {
            ScrollView {
                Text(value.text).font(.system(size:14,weight:.medium)).foregroundStyle(WorkInk.white)
                    .textSelection(.enabled).widgetInput().takesKeys().frame(maxWidth:.infinity,alignment:.leading)
            }.widgetInput(scrollOnly:true)
        } else {
            Text(orbitText("Okunabilir veri bulunamadı.","No readable content found."))
                .cardText(.label,WorkInk.gray).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    private func clear(){result=nil;problem=nil;saved=nil;job=nil}
    private func load(_ url:URL){
        guard job==nil else{return}
        clear()
        source=url
        page=1
        pages=1
        process()
    }
    /// The last picture stays until the new one is there, so a change of size does not blink.
    private func process(){
        guard job==nil else{return}
        problem=nil
        saved=nil
        guard mode == .writeQR ? !qrInput.isEmpty:source != nil else{result=nil;return}
        job=UUID()
    }
    private func save() {
        guard !busy,let image=result?.data else{return}
        let panel=NSSavePanel()
        panel.allowedContentTypes=[fileType]
        let name=mode == .pdf ? orbitText("sayfa","page")+"-\(page)":orbitText("görsel","image")
        panel.nameFieldStringValue="Orbit-"+name+"."+(fileType.preferredFilenameExtension ?? "png")
        guard panel.runInFront() == .OK,let url=panel.url else{return}
        do {try WorkImageEngine.save(image,to:url,source:source);saved=true}
        catch {saved=false}
    }
}
