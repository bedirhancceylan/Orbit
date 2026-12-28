// Preview the production intro with a synthetic gallery as its backdrop.
// swiftc -parse-as-library Scripts/QA/LaunchPreview.swift Sources/Desk/UI/OrbitOpening.swift -o .build/intro && .build/intro
import SwiftUI
import AVFoundation

extension Color {
    static func rgb(_ value:Int)->Color {
        Color(red:Double(value>>16 & 255)/255,green:Double(value>>8 & 255)/255,blue:Double(value & 255)/255)
    }
}

@main struct IntroPreview {
    enum Failure:Error {case input,render,timeout,output}
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let folder=URL(fileURLWithPath:"Docs/Previews")
        let output=folder.appendingPathComponent("Orbit-Opening.mp4")
        let temporary=URL(fileURLWithPath:".build/intro-\(UUID()).mp4")
        guard let gallery=NSImage(contentsOf:folder.appendingPathComponent("Window-Gallery.png")) else{throw Failure.input}
        let writer=try AVAssetWriter(outputURL:temporary,fileType:.mp4)
        let width=1160,height=794
        let stream=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey: AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:4_500_000]])
        let frames=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:stream,sourcePixelBufferAttributes:[
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
        writer.add(stream)
        guard writer.startWriting() else{throw Failure.output}
        writer.startSession(atSourceTime:.zero)
        guard let pool=frames.pixelBufferPool else{throw Failure.output}
        let limit=Date().addingTimeInterval(45)
        for n in 0..<78 {
            while !stream.isReadyForMoreMediaData {
                guard Date()<limit,writer.status == .writing else{throw Failure.timeout}
                try await Task.sleep(for:.milliseconds(5))
            }
            try autoreleasepool {
                let scene=ZStack {
                    Image(nsImage:gallery).resizable()
                    OrbitLaunchFrame(elapsed:Double(n)/30)
                }.frame(width:CGFloat(width),height:CGFloat(height))
                var ref:CVPixelBuffer?
                guard let image=ImageRenderer(content:scene).cgImage,
                      CVPixelBufferPoolCreatePixelBuffer(nil,pool,&ref)==kCVReturnSuccess,
                      let ref else{throw Failure.render}
                CVPixelBufferLockBaseAddress(ref,[])
                do {
                    defer {CVPixelBufferUnlockBaseAddress(ref,[])}
                    let flags=CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
                    guard let cg=CGContext(data:CVPixelBufferGetBaseAddress(ref),width:width,height:height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(ref),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:flags) else{throw Failure.render}
                    cg.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
                }
                guard frames.append(ref,withPresentationTime:CMTime(value:Int64(n),timescale:30)) else{throw Failure.output}
            }
        }
        stream.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else{throw Failure.output}
        if FileManager.default.fileExists(atPath:output.path) {
            _ = try FileManager.default.replaceItemAt(output,withItemAt:temporary)
        } else {try FileManager.default.moveItem(at:temporary,to:output)}
    }
}
