import SwiftUI
import AppKit
import ScreenCaptureKit

// Only the synthetic backdrop and its own child windows are captured.
@main @MainActor enum InkCorners {
    static func capture(_ back:NSWindow, density:Int) async throws -> NSBitmapImageRep {
        let windows=try await SCShareableContent.currentProcess.windows
        guard let own=windows.first(where:{$0.windowID==CGWindowID(back.windowNumber)}) else {throw CocoaError(.fileReadUnknown)}
        let config=SCStreamConfiguration()
        config.showsCursor=false
        config.includeChildWindows=true
        config.ignoreShadowsSingleWindow=true
        config.width=Int(back.frame.width)*density
        config.height=Int(back.frame.height)*density
        let image=try await SCScreenshotManager.captureImage(contentFilter:SCContentFilter(desktopIndependentWindow:own),configuration:config)
        return NSBitmapImageRep(cgImage:image)
    }
    static func check(_ image:NSBitmapImageRep, scale:CGFloat,density:Int)->(Int,Int,Int) {
        let w=image.pixelsWide,h=image.pixelsHigh,f=CGFloat(density)
        let rect=CGRect(x:24,y:24,width:320*scale,height:168*scale)
        let contour=RoundedRectangle(cornerRadius:36*scale,style:.continuous)
        let outside=contour.path(in:rect.insetBy(dx:-1.5,dy:-1.5))
        let inside=contour.path(in:rect.insetBy(dx:3,dy:3))
        let color=image.colorAt(x:1,y:1)!.usingColorSpace(.sRGB)!
        var leaks=0, samples=0, covered=0
        for y in 0..<Int((24+42*scale)*f) {
            for x in 0..<Int((24+42*scale)*f) {
                let point=CGPoint(x:(CGFloat(x)+0.5)/f,y:(CGFloat(y)+0.5)/f)
                let external = !outside.contains(point)
                guard external || inside.contains(point) else{continue}
                for (i,j) in [(x,y),(w-1-x,y),(x,h-1-y),(w-1-x,h-1-y)] {
                    let pixel=image.colorAt(x:i,y:j)!.usingColorSpace(.sRGB)!
                    let delta=max(abs(color.redComponent-pixel.redComponent),
                                  abs(color.greenComponent-pixel.greenComponent),
                                  abs(color.blueComponent-pixel.blueComponent))
                    if external {samples+=1;if delta>0.04 {leaks+=1}}
                    else if delta>0.35 {covered+=1}
                }
            }
        }
        return (leaks,samples,covered)
    }
    static func main() async throws {
        setbuf(stdout,nil)
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],env["TMPDIR"]==root,env["CFFIXED_USER_HOME"]==env["HOME"] else{exit(2)}
        let directory=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let baseline=CommandLine.arguments.contains("--baseline")
        _=NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("Edges.json")))
        let screen=NSScreen.main!.visibleFrame
        var cases=0,bad=0,samples=0
        print("Display scale",screen, NSScreen.main!.backingScaleFactor)
        let extra=InkDesign.allCases.filter{$0 != .study}
        for design in baseline ? [.study] : [.study]+extra {
        for scale:CGFloat in (baseline ? [1]:[0.75,1,1.25]) {
            for finish in (baseline || design != .study ? [Finish.liquid]:Finish.allCases) {
                var record=design.draft(desk).record
                record.scale=scale;record.finish=finish
                record.origin=CGPoint(x:screen.midX.rounded()-160*scale,y:screen.midY.rounded()-84*scale)
                let tile=Tile(record,preview:true)
                let panel=DeskPanel(tile,desk:desk,avoiding:[])
                let back=NSPanel(contentRect:panel.frame.insetBy(dx:-24,dy:-24),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
                back.isReleasedWhenClosed=false;back.hasShadow=false;back.hidesOnDeactivate=false
                back.ignoresMouseEvents=true;back.level = DeskPanel.desktopLevel
                back.backgroundColor=NSColor(srgbRed:0.06,green:0.82,blue:0.67,alpha:1)
                back.orderFrontRegardless()
                let shade=panel.childWindows?.first
                if let shade {panel.removeChildWindow(shade);back.addChildWindow(shade,ordered:.above)}
                back.addChildWindow(panel,ordered:.above)
                defer {
                    back.removeChildWindow(panel)
                    if let shade {back.removeChildWindow(shade);panel.addChildWindow(shade,ordered:.below)}
                    panel.dispose();back.close()
                }
                for selected in (baseline ? [false]:[false,true]) {
                    panel.chrome.highlighted=selected
                    try await Task.sleep(for:.milliseconds(130))
                    for density in [1,2] {
                        let img:NSBitmapImageRep
                        let native=density<=Int(back.backingScaleFactor)
                        if native {
                            img=try await capture(back,density:density)
                        } else {
                            // A larger SCStreamConfiguration would only pad
                            // the source window on a physical 1x display.
                            // Host the real AppKit-backed menus as well. ImageRenderer
                            // substitutes warning rectangles for NSViewRepresentable.
                            let content=DesktopFace(tile:tile,desk:desk,chrome:panel.chrome)
                                .padding(24).background(Color(red:0.06,green:0.82,blue:0.67))
                                .environment(\.displayScale,CGFloat(density))
                            let host=NSHostingView(rootView:content)
                            let rect=CGRect(origin:.zero,size:back.frame.size)
                            let offscreen=NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
                            offscreen.isReleasedWhenClosed=false
                            host.sizingOptions=[]
                            host.frame=rect
                            offscreen.contentView=host
                            host.layoutSubtreeIfNeeded()
                            img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(rect.width)*density,
                                 pixelsHigh:Int(rect.height)*density,bitsPerSample:8,samplesPerPixel:4,
                                 hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                            img.size=rect.size
                            host.cacheDisplay(in:rect,to:img)
                            offscreen.contentView=nil
                            offscreen.close()
                        }
                        let tag="\(native ? "window" : "render")-\(design.rawValue)-\(finish.rawValue)-\(scale)-\(density)x-\(selected)"
                        let (count,total,covered)=check(img,scale:scale,density:density)
                        print(tag,"leaks",count,"samples",total,"inside",covered,"shadow",shade != nil)
                        cases+=1;samples+=total
                        if count>0 || covered<200 || shade != nil || panel.hasShadow || panel.isOpaque {bad+=1}
                        if baseline || scale==1 && finish == .liquid && (!selected || design == .study) || count>0 || covered<200 {
                            try img.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(tag+".png"))
                        }
                    }
                }
            }
        }
        }
        print("Corners",cases,"cases,",samples,"samples,",bad,"failures")
        if !baseline && bad>0 {exit(1)}
    }
}
