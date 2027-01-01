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
        context.concatenate(sheet.getDrawingTransform(.cropBox,rect:bounds,rotate:0,preserveAspectRatio:true))
        context.drawPDFPage(sheet)
        guard let image = context.makeImage() else { throw WorkImageError.cannotConvert }
        return (image,pdf.numberOfPages)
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
    var input:CGImage?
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
                result.input=try WorkImageEngine.thumbnail(source,side:384)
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

struct WorkImagePair:View {
    let source:CGImage
    let inputSize:String
    let destination:CGImage
    let outputSize:String
    var body:some View {
        HStack(spacing:9) {
            thumb(source,inputSize,WorkInk.gray)
            Image(systemName:"arrow.right").foregroundStyle(WorkInk.ice)
            thumb(destination,outputSize,WorkInk.ice).workArrival()
        }
    }
    private func thumb(_ image:CGImage,_ pixels:String,_ tint:Color)->some View {
        VStack(spacing:5) {
            Image(decorative:image,scale:1).resizable().interpolation(.high).scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius:7)).frame(maxWidth:.infinity,maxHeight:.infinity)
            Text(pixels).workType(13,tint).monospacedDigit()
        }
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
    init(example:Bool=false) {
        guard example,let photo=CardSamples.photo else{return}
        _result=State(initialValue:WorkImageResult(input:photo,inputSize:"2400 × 1800",data:Data(),
                                                   thumbnail:photo,pixels:"1200 × 900"))
    }
    private var fileType:UTType {mode == .writeQR ? .png:UTType(filenameExtension:format) ?? .png}
    private var reading:Bool {mode == .readQR || mode == .text}
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:6) {
                Text(orbitText("Dosya araçları","File tools")).workType(16,WorkInk.white,.bold)
                Spacer(minLength:1)
                Picker(orbitText("İşlem","Action"),selection:$mode){
                    ForEach(WorkImageAction.allCases,id:\.self){action in Text(action.title).tag(action)}
                }.labelsHidden().fixedSize().widgetInput()
            }
            if mode == .writeQR {
                HStack {
                    TextField(orbitText("Metin veya adres","Text or address"),text:$qrInput)
                        .textFieldStyle(.roundedBorder).onSubmit{process()}.widgetInput()
                    WorkButton(orbitText("Oluştur","Create"),WorkInk.ice){process()}.disabled(qrInput.isEmpty)
                }
            } else {controls}
            if mode == .pdf,pages>1 {
                Stepper(orbitText("Sayfa","Page")+" \(page) / \(pages)",value:$page,in:1...pages).widgetInput()
            }
            if job != nil {
                ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if let result {preview(result)}
            else {
                Spacer()
                if mode == .writeQR {
                    Image(systemName:"qrcode").font(.system(size:55,weight:.medium))
                        .foregroundStyle(WorkInk.ice).frame(maxWidth:.infinity).accessibilityHidden(true)
                } else {
                    WorkInputDrawing(kind:.dropTools,active:targeted,height:83).frame(maxWidth:.infinity)
                }
                Text(prompt).font(.system(size:16,weight:.medium)).foregroundStyle(WorkInk.white)
                    .fixedSize(horizontal:false,vertical:true)
                    .multilineTextAlignment(.center).frame(maxWidth:.infinity,alignment:.center)
                Spacer()
            }
            if let message=problem?.errorDescription {
                Text(message).workType(13,WorkInk.ember)
            } else if let saved {
                Text(saved ? orbitText("Kaydedildi.","Saved."):orbitText("Yeni, yazılabilir bir ad seç.","Choose a new, writable name."))
                    .workType(13,saved ? WorkInk.mint:WorkInk.ember)
            }
            if let text=result?.text,!text.isEmpty {
                WorkButton(orbitText("Metni kopyala","Copy text"),symbol:"doc.on.doc"){workCopy(text)}
            }
            if result?.data != nil {
                WorkButton(orbitText("Yeni kaydet…","Save as new…"),WorkInk.ice,symbol:"square.and.arrow.down"){save()}
            }
        }
        .disabled(job != nil)
        .overlay(RoundedRectangle(cornerRadius:14).stroke(WorkInk.ice.opacity(targeted && mode != .writeQR ? 1:0),lineWidth:2)
            .allowsHitTesting(false))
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
            }
            job=nil
        }
    }
    private var controls:some View {
        HStack(spacing:6) {
            WorkButton(orbitText("Dosya seç","Choose file"),symbol:"folder") {
                if let url=workChoose(mode == .pdf ? [.pdf]:[.image]).first {load(url)}
            }
            Spacer(minLength:0)
            if mode == .resize {
                Picker(orbitText("Kenar","Edge"),selection:$length) {
                    ForEach([800,1200,1600,2400,3200],id:\.self){Text(String($0)+" px").tag($0)}
                }.labelsHidden().fixedSize().widgetInput()
            }
            if !reading {
                Picker(orbitText("Biçim","Format"),selection:$format) {
                    ForEach(["png","jpg","heic"],id:\.self){Text($0.uppercased()).tag($0)}
                }.labelsHidden().fixedSize().widgetInput()
            }
        }
    }
    private var prompt:String {
        if mode == .writeQR {return orbitText("Kodu çevrimdışı PNG olarak oluştur.","Create an offline PNG code.")}
        return mode == .pdf ? orbitText("PDF bırak veya seç.","Drop or choose a PDF."):
            orbitText("Görsel bırak veya seç.","Drop or choose an image.")
    }
    @ViewBuilder private func preview(_ value:WorkImageResult)->some View {
        if let thumb=value.thumbnail {
            if let input=value.input {
                WorkImagePair(source:input,inputSize:value.inputSize,destination:thumb,outputSize:value.pixels)
            } else {
                Image(decorative:thumb,scale:1).resizable().interpolation(mode == .writeQR ? .none:.high)
                    .scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)
                Text(value.pixels+" px").workType(13,WorkInk.gray)
            }
        } else if !value.text.isEmpty {
            ScrollView {
                Text(value.text).textSelection(.enabled).widgetInput().frame(maxWidth:.infinity,alignment:.leading)
            }.widgetInput(scrollOnly:true)
        } else {
            Text(orbitText("Okunabilir veri bulunamadı.","No readable content found."))
                .workType(15,WorkInk.gray).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    private func clear(){result=nil;problem=nil;saved=nil;job=nil}
    private func load(_ url:URL){
        guard job==nil else{return}
        source=url
        page=1
        pages=1
        process()
    }
    private func process(){
        guard job==nil else{return}
        clear()
        guard mode == .writeQR ? !qrInput.isEmpty:source != nil else{return}
        job=UUID()
    }
    private func save() {
        guard let image=result?.data else{return}
        let panel=NSSavePanel()
        panel.allowedContentTypes=[fileType]
        let name=mode == .pdf ? orbitText("sayfa","page")+"-\(page)":orbitText("görsel","image")
        panel.nameFieldStringValue="Orbit-"+name+"."+(fileType.preferredFilenameExtension ?? "png")
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {try WorkImageEngine.save(image,to:url,source:source);saved=true}
        catch {saved=false}
    }
}
