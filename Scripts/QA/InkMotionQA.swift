import SwiftUI
import ScreenCaptureKit
import AVFoundation
import CoreImage
import Darwin

// Measures delivered pixel changes, separately from display-link callbacks.
// Only the process's own test panel may enter this recording.
private final class Frames:NSObject,SCStreamOutput {
    let queue=DispatchQueue(label:"orbit.qa.pixels",qos:.userInitiated)
    let writer:AVAssetWriter
    let input:AVAssetWriterInput
    var previous:CVPixelBuffer?
    var changed=Array(repeating:[Double](),count:8)
    var timestamps=[Double]()
    var dropped=0
    var still:CVPixelBuffer?
    init(_ output:URL) throws {
        writer=try AVAssetWriter(url:output,fileType:.mp4)
        input=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:1360,AVVideoHeightKey:384,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:12_000_000]])
        input.expectsMediaDataInRealTime=true
        writer.add(input)
        guard writer.startWriting() else{throw writer.error ?? CocoaError(.fileWriteUnknown)}
    }
    func stream(_ stream:SCStream,didOutputSampleBuffer buffer:CMSampleBuffer,of type:SCStreamOutputType){
        guard let frame=buffer.imageBuffer,buffer.isValid,
              CVPixelBufferGetWidth(frame)==1360,CVPixelBufferGetHeight(frame)==384 else{return}
        let pts=buffer.presentationTimeStamp
        if timestamps.isEmpty {writer.startSession(atSourceTime:pts)}
        timestamps.append(pts.seconds)
        if timestamps.count==10 {still=frame}
        if input.isReadyForMoreMediaData {if !input.append(buffer) {dropped+=1}}
        else {dropped+=1}
        defer {previous=frame}
        guard let last=previous else{return}
        CVPixelBufferLockBaseAddress(last,.readOnly)
        CVPixelBufferLockBaseAddress(frame,.readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(frame,.readOnly)
            CVPixelBufferUnlockBaseAddress(last,.readOnly)
        }
        guard let a=CVPixelBufferGetBaseAddress(last),let b=CVPixelBufferGetBaseAddress(frame) else{return}
        let lastStride=CVPixelBufferGetBytesPerRow(last)
        let frameStride=CVPixelBufferGetBytesPerRow(frame)
        for i in 0..<8 {
            let x=16+i%4*336,y=16+i/4*184
            for row in y..<(y+168) {
                let p=a.advanced(by:row*lastStride+x*4)
                let q=b.advanced(by:row*frameStride+x*4)
                if memcmp(p,q,320*4) != 0 {changed[i].append(pts.seconds);break}
            }
        }
    }
}

@main @MainActor enum InkMotionQA {
    static let cards:[InkDesign]=[.study,.timer,.network,.music,.battery,.rain,.shuttle,.limits]
    static func cpu()->Double {
        var usage=rusage()
        precondition(getrusage(RUSAGE_SELF,&usage)==0)
        func sec(_ t:timeval)->Double {Double(t.tv_sec)+Double(t.tv_usec)/1e6}
        return sec(usage.ru_utime)+sec(usage.ru_stime)
    }
    static func main() async throws {
        setbuf(stdout,nil)
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],env["TMPDIR"]==root,env["CFFIXED_USER_HOME"]==env["HOME"] else{exit(2)}
        _=NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let screen=NSScreen.main!,hz=screen.maximumFramesPerSecond
        let panel=NSPanel(contentRect:CGRect(x:screen.visibleFrame.minX+8,y:screen.visibleFrame.minY+8,width:1360,height:384),
                          styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false;panel.hidesOnDeactivate=false;panel.hasShadow=false
        panel.ignoresMouseEvents=true;panel.level = .floating
        let grid=VStack(spacing:16) {
            ForEach(0..<2,id:\.self){i in
                HStack(spacing:16) {
                    ForEach(0..<4,id:\.self){j in
                        let design=cards[i*4+j]
                        InkMotion(state:design == .study ? .timer(left:1287,total:1500,running:true,caption:"Fizik",study:true,rest:false,canSet:false):design.sample,visible:true,preview:true)
                            .frame(width:320,height:168)
                            .clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
                    }
                }
            }
        }.padding(16).background(Color(red:0.88,green:0.92,blue:0.91))
        panel.contentView=NSHostingView(rootView:grid)
        panel.orderFrontRegardless()
        defer {panel.orderOut(nil);panel.close()}
        try await Task.sleep(for:.seconds(1))
        let cost=cpu(),start=CACurrentMediaTime()
        try await Task.sleep(for:.seconds(3))
        print(hz,"Hz",screen.backingScaleFactor,"x · 8 cards · CPU before capture",String(format:"%.2f%%",100*(cpu()-cost)/(CACurrentMediaTime()-start)))
        let windows=try await SCShareableContent.currentProcess.windows
        guard let own=windows.first(where:{$0.windowID==CGWindowID(panel.windowNumber)}) else{throw CocoaError(.fileReadUnknown)}
        let cfg=SCStreamConfiguration()
        cfg.width=1360;cfg.height=384;cfg.showsCursor=false;cfg.ignoreShadowsSingleWindow=true
        cfg.minimumFrameInterval=CMTime(value:1,timescale:CMTimeScale(hz))
        cfg.pixelFormat=kCVPixelFormatType_32BGRA
        cfg.queueDepth=6
        let stream=SCStream(filter:SCContentFilter(desktopIndependentWindow:own),configuration:cfg,delegate:nil)
        let frames=try Frames(directory.appendingPathComponent("Motion.mp4"))
        try stream.addStreamOutput(frames,type:.screen,sampleHandlerQueue:frames.queue)
        try await stream.startCapture()
        try await Task.sleep(for:.seconds(4))
        try await stream.stopCapture()
        frames.queue.sync{frames.input.markAsFinished()}
        await frames.writer.finishWriting()
        if let error=frames.writer.error {throw error}
        guard let first=frames.timestamps.first,let last=frames.timestamps.last,last-first>2,let still=frames.still else{throw CocoaError(.fileReadUnknown)}
        try CIContext().writePNGRepresentation(of:CIImage(cvPixelBuffer:still),to:directory.appendingPathComponent("Motion.png"),format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB)!)
        print("Captured",frames.timestamps.count,"frames",String(format:"%.2f fps, dropped %d in video encoder",Double(frames.timestamps.count-1)/(last-first),frames.dropped))
        for (card,times) in zip(cards,frames.changed){
            let gaps=zip(times.dropFirst(),times).map{($0-$1)*1000}.sorted()
            guard !gaps.isEmpty else{print(card,"no movement");continue}
            print(card,String(format:"%.2f changes/s · median %.2f ms · p95 %.2f ms",Double(times.count)/(last-first),gaps[gaps.count/2],gaps[95*gaps.count/100]))
        }
        // These fixtures contain one traffic history and one battery reading.
        // New measurements can change their pixels. A display tick alone cannot.
        for (card,times) in zip(cards,frames.changed) {
            switch card {
            case .network, .battery:
                precondition(times.isEmpty, "\(card) changed without a new reading")
            case .study, .timer:
                // Slow motions keep their own pace on every display.
                precondition(Double(times.count)/(last-first)>min(20,Double(hz)/3), "\(card) animation stalled")
            default:
                precondition(times.count>frames.timestamps.count/2, "\(card) animation stalled")
            }
        }
    }
}
