import AVFoundation
import AppKit
import SwiftUI
@testable import Desk

// No application delegate, external events or screenshots. The only window is
// in memory. Occlusion and sleep changes are injected for this window alone.
@MainActor final class GapTestHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {true}
}
@MainActor final class GapTestWindow:NSPanel {
    var showing=true
    var location=NSPoint.zero
    override var mouseLocationOutsideOfEventStream:NSPoint {location}
    override var occlusionState: NSWindow.OcclusionState {showing ? [.visible]:[]}
    override var canBecomeKey:Bool {true}
    override var isKeyWindow:Bool {true}
    func cover(_ hidden:Bool) {
        showing = !hidden
        NotificationCenter.default.post(name:NSWindow.didChangeOcclusionStateNotification,object:self)
    }
}

@main @MainActor struct GapMotionReview {
    final class Time {
        let base:Date
        var elapsed:TimeInterval=0
        var now:Date {base+elapsed}
        init(_ base:Date) {self.base=base}
    }
    static func video(_ images:[NSBitmapImageRep],to target:URL) throws {
        guard let first=images.first else {throw CocoaError(.fileReadCorruptFile)}
        let w=first.pixelsWide,h=first.pixelsHigh
        let writer=try AVAssetWriter(outputURL:target,fileType:.mov)
        let track=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:w,AVVideoHeightKey:h,
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:2_000_000]])
        let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:track,
            sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
                                         kCVPixelBufferWidthKey as String:w,kCVPixelBufferHeightKey as String:h])
        writer.add(track)
        guard writer.startWriting() else {throw writer.error ?? CocoaError(.fileWriteUnknown)}
        writer.startSession(atSourceTime:.zero)
        guard let pool=adaptor.pixelBufferPool else {throw CocoaError(.fileWriteUnknown)}
        for (i,bitmap) in images.enumerated() {
            try autoreleasepool {
                let timeout=Date.now+5
                while !track.isReadyForMoreMediaData && Date.now<timeout {RunLoop.main.run(until:.now+0.01)}
                var value:CVPixelBuffer?
                guard track.isReadyForMoreMediaData,
                      CVPixelBufferPoolCreatePixelBuffer(nil,pool,&value)==kCVReturnSuccess,let value,
                      let source=bitmap.cgImage else {throw CocoaError(.fileWriteUnknown)}
                CVPixelBufferLockBaseAddress(value,[])
                let context=CGContext(data:CVPixelBufferGetBaseAddress(value),width:w,height:h,bitsPerComponent:8,
                    bytesPerRow:CVPixelBufferGetBytesPerRow(value),space:CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue|CGImageAlphaInfo.premultipliedFirst.rawValue)!
                context.setFillColor(NSColor.black.cgColor)
                context.fill(CGRect(x:0,y:0,width:w,height:h))
                context.draw(source,in:CGRect(x:0,y:0,width:w,height:h))
                CVPixelBufferUnlockBaseAddress(value,[])
                guard adaptor.append(value,withPresentationTime:CMTime(value:Int64(i),timescale:30)) else {
                    throw writer.error ?? CocoaError(.fileWriteUnknown)
                }
            }
        }
        track.markAsFinished()
        let done=DispatchSemaphore(value:0)
        writer.finishWriting {done.signal()}
        guard done.wait(timeout:.now()+10) == .success,writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
    }

    static func main() throws {
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],root==env["TMPDIR"],
              let home=env["HOME"],home==env["CFFIXED_USER_HOME"],
              CommandLine.arguments.count==2 else {exit(2)}
        setbuf(stdout,nil)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let output=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let english=env["QA_EN"]=="1",dark=env["QA_LIGHT"] != "1"
        let scale=env["QA_SCALE"]=="2" ? 2:1
        OrbitLanguage.english=english
        GapDrawProbe.reduceMotion=env["QA_REDUCE"]=="1"
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("local-test.json")))
        let short=env["QA_CASE"]=="short"
        let afternoon=short || env["QA_CASE"]=="running"
        let clock=Time(Calendar.current.date(from:DateComponents(year:2026,month:12,day:28,
            hour:afternoon ? 14:0,minute:afternoon ? 0:19,second:afternoon ? 0:3))!)
        desk.focus.now={clock.now}
        desk.focus.reading={.init(continuous:clock.elapsed,awake:clock.elapsed)}
        desk.focus.announce={_,_ in preconditionFailure("Unexpected alarm")}
        desk.focus.cancelAlert={_ in preconditionFailure("Unexpected alarm")}
        desk.focus.onChange=nil
        let tile=Tile(PanelID.timer.record(style:.dusk))
        tile.options[InkDesign.key]="1"
        tile.options["orbitGap"]="1"
        tile.options["gapLocalOnly"]="1"
        tile.options["gapMinutes"]=short ? "18":"25"
        tile.options["12h"]=env["QA_TWELVE"] ?? "0"
        tile.setMode("focus")
        tile.configureStudy(work:1500,rest:300)
        tile.timer.tone = .silent
        let busy=clock.base+(afternoon ? 40*60:54*60+57)
        tile.campusAgenda=CampusAgenda(saved:[.init(title:"Test",kind:.meeting,start:busy,end:busy+(afternoon ? 28*60:60))])
        if afternoon {
            tile.campusAgenda.saved.append(.init(title:"",start:clock.base+90*60,end:clock.base+107*60))
        }
        tile.desktop=desk
        desk.items=[tile]
        desk.itemsByID[tile.id]=tile
        desk.board=OrbitBoard([tile.record])
        let initial=tile.size
        precondition(desk.gapPlan(for:tile,at:clock.now).fullMinutes==(afternoon ? 38:52) && !desk.hasStarted && tile.campusAgenda.calendarID==nil)
        if env["QA_RASTER"]=="1" {
            func image<V: View>(_ view:V,_ name:String) throws -> NSBitmapImageRep {
                let renderer=ImageRenderer(content:view.frame(width:320,height:168)
                    .environment(\.displayScale,CGFloat(scale)).environment(\.colorScheme,dark ? .dark:.light))
                renderer.scale=CGFloat(scale)
                guard let bitmap=renderer.cgImage else {throw CocoaError(.fileWriteUnknown)}
                let rep=NSBitmapImageRep(cgImage:bitmap)
                guard rep.pixelsWide==320*scale,rep.pixelsHigh==168*scale else {exit(40)}
                try rep.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name+".png"))
                return rep
            }
            _=try image(GapCatalogArtwork(),"catalog")
            _=try image(InkGap(tile:tile,desk:desk,visible:false),"photo")
            let start=clock.base+160*60
            tile.campusAgenda=CampusAgenda(saved:[.init(title:"",kind:.meeting,start:start,end:start+60)])
            for duration in [5,25,90,120,150] {
                tile.options["gapMinutes"]=String(duration)
                let bitmap=try image(InkGap(tile:tile,desk:desk,visible:false),"width-\(duration)")
                let expected=(20+280*Double(duration)/240)*Double(scale)
                var hits=[Int]()
                for x in Int(expected)-3...Int(expected)+3 {
                    guard let rgb=bitmap.colorAt(x:x,y:55*scale)?.usingColorSpace(.deviceRGB) else {continue}
                    if min(rgb.redComponent,rgb.greenComponent,rgb.blueComponent)>0.66 {hits.append(x)}
                }
                let center=hits.map{Double($0)+0.5}.reduce(0,+)/Double(max(1,hits.count))
                print("width",duration,"px",center-20*Double(scale),"expected",expected-20*Double(scale),"delta",abs(center-expected))
                guard !hits.isEmpty,abs(center-expected)<=1 else {exit(41)}
            }
            return
        }
        let host=GapTestHost(rootView:InkFace(tile:tile,design:.gap)
            .frame(width:320,height:168).environment(\.colorScheme,dark ? .dark:.light)
            .environment(\.displayScale,CGFloat(scale)))
        host.sizingOptions=[]
        host.frame=CGRect(x:0,y:0,width:320,height:168)
        let window=GapTestWindow(contentRect:host.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.appearance=NSAppearance(named:dark ? .darkAqua:.aqua)
        window.contentView=host
        window.alphaValue=0
        window.setFrameOrigin(NSPoint(x:-100000,y:-100000))
        window.orderFront(nil)
        defer {window.contentView=nil;window.close()}
        let uptime={ProcessInfo.processInfo.systemUptime}
        var phase=0.0,edge=0.0,draws=0,moving=false
        GapDrawProbe.render={t,x,on in phase=t;edge=x;draws+=1;moving=on}
        defer {GapDrawProbe.render=nil}
        func wait(_ t:TimeInterval) {
            if t>0 {RunLoop.main.run(until:.now+t)}
            host.layoutSubtreeIfNeeded()
        }
        func bitmap()->NSBitmapImageRep {
            precondition(tile.size==initial && tile.inkDesign == .gap && desk.panels.isEmpty && !desk.hasStarted)
            let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:320*scale,pixelsHigh:168*scale,
                bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            image.size=host.bounds.size
            host.cacheDisplay(in:host.bounds,to:image)
            return image
        }
        var images=[String:NSBitmapImageRep]()
        func frame(_ key:String) {
            images[key]=bitmap()
            print(key,"phase",phase,"x",edge*280,"draws",draws,"moving",moving,"seconds",tile.timer.remaining(at:clock.now))
        }
        func dump() throws {
            for (key,img) in images {
                try img.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(key+".png"))
            }
        }
        func mouse(_ type:NSEvent.EventType,_ x:Double,_ y:Double) {
            let event=NSEvent.mouseEvent(with:type,location:.init(x:x,y:168-y),modifierFlags:[],
                timestamp:uptime(),windowNumber:window.windowNumber,context:nil,eventNumber:1,
                clickCount:1,pressure:type == .leftMouseDown ? 1:0)!
            window.location=event.locationInWindow
            precondition(event.window === window)
            window.sendEvent(event)
        }
        func click(_ x:Double,_ y:Double=131) {
            mouse(.leftMouseDown,x,y)
            mouse(.leftMouseUp,x,y)
            wait(0.08)
        }
        wait(0.25)
        window.makeFirstResponder(host)
        window.acceptsMouseMovedEvents=true
        func key(_ string:String,code:UInt16) {
            for type in [NSEvent.EventType.keyDown,.keyUp] {
                let event=NSEvent.keyEvent(with:type,location:.zero,modifierFlags:[],timestamp:uptime(),
                    windowNumber:window.windowNumber,context:nil,characters:string,
                    charactersIgnoringModifiers:string,isARepeat:false,keyCode:code)!
                precondition(event.window === window)
                window.sendEvent(event)
            }
            wait(0.1)
        }
        if env["QA_END"]=="1" {
            click(235)
            guard let id=tile.timer.runID,tile.timer.running else {exit(30)}
            clock.elapsed=600
            desk.focus.update(tile,at:clock.now)
            wait(0.3)
            click(125)
            frame("01-confirm")
            key("\u{1B}",code:53)
            frame("02-cancel")
            let escape=tile.timer.running
            if !escape {click(53)}
            wait(0.3)
            click(125)
            frame("03-ask")
            key("\r",code:36)
            frame("04-enter")
            let enter=desk.focus.archive.sessions[id]?.completed==true
            if !enter {click(239)}
            frame("05-saved")
            try dump()
            print("end keys",escape,enter,"completed",desk.focus.archive.sessions[id]?.seconds ?? -1)
            guard escape,enter,desk.focus.archive.sessions[id]?.seconds==600 else {exit(31)}
            return
        }
        if env["QA_WATCH"]=="1" {
            frame("01-ready")
            wait(0.18)
            frame("02-active")
            let before=phase
            window.cover(true)
            wait(0.2)
            let stopped=draws
            wait(1.3)
            print("occluded","extra draws",draws-stopped,"phase",phase)
            guard draws==stopped,!moving else {exit(10)}
            window.cover(false)
            wait(0.18)
            frame("03-visible")
            guard phase-before<0.35 else {exit(11)}
            click(235)
            guard tile.timer.running else {exit(12)}
            clock.elapsed=420
            desk.focus.sleep([tile])
            window.cover(true)
            wait(0.2)
            let frozen=draws
            clock.elapsed=1620
            wait(1.2)
            print("sleep","extra draws",draws-frozen,"interrupted",tile.options["interrupted"]=="1")
            guard draws==frozen,tile.timer.paused,tile.timer.remaining(at:clock.now)==1080 else {exit(13)}
            window.cover(false)
            wait(0.25)
            frame("04-wake")
            try dump()
            guard desk.needsGapReview(tile,at:clock.now) && !tile.timer.running else {exit(14)}
            print("PASS occlusion and simulated sleep")
            return
        }
        if env["QA_EDITOR"]=="1" {
            let plans=GapTestHost(rootView:InkGapSettings(tile:tile,close:{})
                .environment(\.colorScheme,dark ? .dark:.light).environment(\.displayScale,CGFloat(scale)))
            plans.sizingOptions=[.intrinsicContentSize]
            window.contentView=plans
            func fit() {
                wait(0.1)
                let size=plans.intrinsicContentSize
                guard size.width>0,size.height>0 else {exit(24)}
                window.setContentSize(size)
                plans.frame=CGRect(origin:.zero,size:size)
                plans.layoutSubtreeIfNeeded()
                wait(0.1)
            }
            func snapshot(_ name:String) {
                fit()
                let size=plans.bounds.size
                let scale=CGFloat(scale)
                let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*scale),pixelsHigh:Int(size.height*scale),
                    bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                image.size=size
                plans.cacheDisplay(in:plans.bounds,to:image)
                images[name]=image
                print(name,Int(size.width),Int(size.height),tile.campusAgenda.saved.count)
            }
            func point(_ x:Double,_ y:Double) {
                click(x,168-plans.bounds.height+y)
                fit()
            }
            tile.campusAgenda=CampusAgenda()
            snapshot("01-home")
            point(80,78)
            snapshot("02-draft")
            key("\u{1B}",code:53)
            snapshot("03-escape")
            guard tile.campusAgenda.saved.isEmpty else {exit(20)}
            point(80,78)
            snapshot("04-manual")
            print("text editor",window.firstResponder is NSTextView)
            if let text=window.firstResponder as? NSTextView {
                text.selectAll(nil)
                text.insertText(english ? "12:45 AM":"00:45",replacementRange:text.selectedRange())
            }
            key("\u{F700}",code:126)
            snapshot("05-input")
            key("\r",code:36)
            snapshot("06-return")
            if tile.campusAgenda.saved.isEmpty {point(162,plans.bounds.height-34)}
            snapshot("07-saved")
            try dump()
            guard let event=tile.campusAgenda.saved.first, tile.campusAgenda.saved.count==1 else {exit(21)}
            print("saved",OrbitFormat.current.time(event.start),OrbitFormat.current.time(event.end))
            return
        }
        if env["QA_RECORD"]=="1" {
            var frames=[NSBitmapImageRep]()
            var trace="index\telapsed\tphase\twidth\tdraws\tmoving\tremaining\n"
            var times=[Double](),ticks=[Double]()
            var maxGap=0.0
            let zero=uptime()
            for i in 0..<360 {
                wait(zero+Double(i)/30-uptime())
                switch i {
                case 24:mouse(.leftMouseDown,144,131)
                case 26:mouse(.leftMouseUp,144,131)
                case 43:mouse(.leftMouseDown,41,131)
                case 45:mouse(.leftMouseUp,41,131)
                case 67:mouse(.leftMouseDown,235,131)
                case 69:mouse(.leftMouseUp,235,131)
                case 157:
                    clock.elapsed=600
                    desk.focus.update(tile,at:clock.now)
                case 225:mouse(.leftMouseDown,235,131)
                case 227:mouse(.leftMouseUp,235,131)
                case 235:
                    clock.elapsed=720
                    desk.focus.objectWillChange.send()
                case 244:mouse(.leftMouseDown,235,131)
                case 246:mouse(.leftMouseUp,235,131)
                case 341:
                    clock.elapsed=1620
                    desk.focus.update(tile,at:clock.now)
                default:break
                }
                let image=bitmap(),t=uptime()-zero
                frames.append(image)
                if let previous=times.last {maxGap=max(maxGap,t-previous)}
                times.append(t)
                ticks.append(phase)
                trace+="\(i)\t\(t)\t\(phase)\t\(edge*280)\t\(draws)\t\(moving ? 1:0)\t\(tile.timer.remaining(at:clock.now))\n"
                switch i {
                case 10:images["01-ready"]=image
                case 39:images["02-26min"]=image
                case 68:images["03-pressed"]=image
                case 72:images["04-start-100"]=image
                case 76:images["05-start-233"]=image
                case 99:images["06-start-1000"]=image
                case 183:images["07-progress"]=image
                case 242:images["08-paused"]=image
                case 277:images["09-resumed"]=image
                case 356:images["10-complete"]=image
                default:break
                }
            }
            window.cover(true)
            try dump()
            try trace.write(to:output.appendingPathComponent("frames.tsv"),atomically:true,encoding:.utf8)
            let target=output.appendingPathComponent("window.mov")
            try video(frames,to:target)
            print("frames",frames.count,"duration",times.last!,"maxGap",maxGap,
                  "phase cycles",(ticks.last!-ticks.first!)/GapWave.period,
                  "saved",desk.focus.archive.completedCount,desk.focus.archive.sessions.values.map(\.seconds))
            guard ticks.last!-ticks.first!>=3*GapWave.period,
                  desk.focus.archive.completedCount==1,
                  desk.focus.archive.sessions.values.first?.seconds==1500 else {exit(6)}
            return
        }
        frame("01-ready")
        mouse(.leftMouseDown,235,131)
        wait(0.05)
        frame("02-pressed")
        mouse(.leftMouseUp,235,131)
        let epoch=uptime()
        wait(epoch+0.10-uptime());frame("03-start-100")
        wait(epoch+0.22-uptime());frame("04-start-220")
        wait(epoch+1-uptime());frame("05-start-1000")
        try dump()
        guard tile.timer.running,let id=tile.timer.runID else {print("START_FAILED");exit(3)}
        clock.elapsed=short ? 420:600
        desk.focus.update(tile,at:clock.now)
        wait(0.14)
        frame("06-progress")
        click(235)
        frame("07-pause")
        clock.elapsed=short ? 480:720
        desk.focus.objectWillChange.send()
        wait(0.25)
        click(235)
        frame("08-resume")
        clock.elapsed=short ? 1140:1620
        desk.focus.update(tile,at:clock.now)
        wait(0.32)
        frame("09-complete")
        try dump()
        guard desk.focus.archive.completedCount==1,desk.focus.archive.sessions[id]?.seconds==(short ? 1080:1500) else {
            print("COMPLETE_FAILED");exit(4)
        }
        print("PASS one window one timer",short ? 1080:1500)
    }
}
