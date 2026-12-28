import SwiftUI
import UniformTypeIdentifiers
import Vision
import CoreImage
import ImageIO

private enum WorkImageError: String, LocalizedError {
    case cannotRead = "Dosya açılamadı. Desteklenen bir görsel ya da kilitsiz PDF seç."
    case cannotConvert = "Dönüşüm yapılamadı. Boyutu veya biçimi değiştir."
    case qr = "QR üretilemedi. Daha kısa bir metin dene."
    case tooLarge = "Dosya çok büyük. Daha küçük bir dosya seç."
    var errorDescription: String? { rawValue }
}

private enum WorkImageAction: String, CaseIterable {
    case convert = "Görsel dönüştür"
    case resize = "Yeniden boyutlandır"
    case pdf = "PDF sayfası"
    case text = "Metni tanı"
    case readQR = "QR oku"
    case writeQR = "QR oluştur"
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
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0 else { throw WorkImageError.cannotRead }
        let maximum = max(width,height)
        if side == nil && Double(width) * Double(height) > 48e6 { throw WorkImageError.tooLarge }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailWithTransform:true,
                                       kCGImageSourceCreateThumbnailFromImageAlways:true,
                                       kCGImageSourceThumbnailMaxPixelSize:min(maximum,side ?? maximum)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else { throw WorkImageError.cannotRead }
        return image
    }

    static func renderPDF(_ url:URL,page:Int) throws -> (CGImage,Int) {
        guard let pdf = CGPDFDocument(url as CFURL),pdf.isUnlocked,let sheet = pdf.page(at:page) else {
            throw WorkImageError.cannotRead
        }
        let rect = sheet.getBoxRect(.cropBox)
        let rotated = sheet.rotationAngle % 180 != 0
        let maxSide = max(rect.width,rect.height)
        guard maxSide.isFinite,maxSide > 0 else { throw WorkImageError.cannotConvert }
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
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try handler.perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
        }
    }
}

struct WorkImages: View {
    @State private var mode = WorkImageAction.resize
    @State private var format = "png"
    @State private var length = 1200
    @State private var page = 1
    @State private var pages = 1
    @State private var source: URL?
    @State private var image: Data?
    @State private var text = ""
    @State private var qrInput = ""
    @State private var message = ""
    @State private var busy = false
    @State private var targeted = false
    var fileType: UTType { mode == .writeQR ? .png : UTType(filenameExtension:format) ?? .png }
    var reading: Bool { mode == .readQR || mode == .text }
    var body: some View {
        VStack(spacing:8) {
            HStack {
                WorkHeading("Dosya","wand.and.stars")
                Spacer()
                Picker("",selection:$mode) {
                    ForEach(WorkImageAction.allCases,id:\.self) { action in Text(action.rawValue).tag(action) }
                }.labelsHidden().fixedSize()
            }
            if mode == .writeQR {
                HStack {
                    TextField("Metin veya adres",text:$qrInput).onSubmit { execute() }.widgetInput()
                    Button("Oluştur") { execute() }.disabled(qrInput.isEmpty)
                }
            } else {
                HStack {
                    Button("Dosya seç") {
                        if let url = workChoose(mode == .pdf ? [.pdf] : [.image]).first { load(url) }
                    }
                    Spacer()
                    if mode == .resize {
                        Picker("Kenar",selection:$length) {
                            ForEach([800,1200,1600,2400,3200],id:\.self) { Text("\($0) px").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    if !reading {
                        Picker("Biçim",selection:$format) {
                            ForEach(["png","jpg","heic"],id:\.self) { Text($0.uppercased()) }
                        }.labelsHidden().fixedSize()
                    }
                }
            }
            if mode == .pdf && pages > 1 {
                Stepper("Sayfa \(page) / \(pages)",value:$page,in:1...pages)
            }
            if busy {
                ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if let image,let nsImage = NSImage(data:image) {
                Image(nsImage:nsImage).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)
            } else if !text.isEmpty {
                ScrollView {
                    Text(text).textSelection(.enabled).widgetInput().frame(maxWidth:.infinity,alignment:.leading)
                }
            } else if mode == .writeQR {
                WorkGuide("qrcode","Kodu çevrimdışı olarak PNG biçiminde oluştur.")
            } else {
                WorkGuide("arrow.down.doc","Buraya bir \(mode == .pdf ? "PDF" : "görsel") bırak. Kaynak dosya değiştirilmez.")
            }
            if !message.isEmpty { Text(message).lineLimit(2).font(.caption).foregroundStyle(.secondary) }
            if !text.isEmpty { Button("Metni kopyala") { workCopy(text) } }
            if image != nil { Button("Farklı kaydet…") { save() }.buttonStyle(.borderedProminent) }
        }
        .disabled(busy)
        .overlay(RoundedRectangle(cornerRadius:14).stroke(Color.accentColor.opacity(targeted ? 1 : 0)))
        .onDrop(of:[.fileURL],isTargeted:$targeted) { providers in
            guard !busy, mode != .writeQR, let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass:URL.self) { url,_ in
                guard let url, url.isFileURL else { return }
                DispatchQueue.main.async { load(url) }
            }
            return true
        }
        .onChange(of:mode) { _,_ in reset(); source = nil; pages = 1; page = 1 }
        .onChange(of:format) { _,_ in execute() }
        .onChange(of:length) { _,_ in execute() }
        .onChange(of:page) { _,_ in execute() }
        .onChange(of:qrInput) { _,_ in reset() }
    }

    func reset() { message = ""; text = ""; image = nil }
    func load(_ url:URL) {
        guard !busy else { return }
        source = url
        page = 1
        pages = 1
        execute()
    }
    func execute() {
        guard !busy else { return }
        reset()
        let url = source, action = mode, side = length, selected = page, code = qrInput, target = fileType
        guard action == .writeQR || url != nil else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await Task.detached(priority:.userInitiated) { () throws -> (Data?,String,Int) in
                    if action == .writeQR { return (try WorkImageEngine.generate(code),"",1) }
                    guard let url else { throw WorkImageError.cannotRead }
                    if action == .pdf {
                        let (image,count) = try WorkImageEngine.renderPDF(url,page:selected)
                        return (try WorkImageEngine.encode(image,type:target),"",count)
                    }
                    let cg = try WorkImageEngine.thumbnail(url,side:action == .resize ? side : (action == .convert ? nil : 4096))
                    if action == .text || action == .readQR {
                        return (nil,try WorkImageEngine.scan(cg,qr:action == .readQR),1)
                    }
                    return (try WorkImageEngine.encode(cg,type:target),"",1)
                }.value
                image = result.0
                text = result.1
                pages = result.2
                if reading && text.isEmpty { message = "Okunabilir veri bulunamadı." }
            } catch { message = error.localizedDescription }
        }
    }

    func save() {
        guard let image else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [fileType]
        panel.nameFieldStringValue = "Orbit-\(mode == .pdf ? "s\(page)" : "gorsel").\(fileType.preferredFilenameExtension ?? "png")"
        guard panel.runModal() == .OK,let url = panel.url else { return }
        do {
            try image.write(to:url,options:.withoutOverwriting)
            message = "Kaydedildi."
        } catch { message = "Yeni, yazılabilir bir dosya adı seç. Var olan dosya korunur." }
    }
}
