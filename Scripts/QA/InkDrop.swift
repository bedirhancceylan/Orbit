import AppKit
import SwiftUI
import UniformTypeIdentifiers

// A synthetic Finder-like file drag. Use a unique private pasteboard and never
// post a mouse event to another process or touch the general clipboard.
private final class Drop:NSObject,NSDraggingInfo {
    var draggingDestinationWindow:NSWindow?
    let draggingPasteboard=NSPasteboard.withUniqueName()
    var draggingSourceOperationMask:NSDragOperation {[.copy,.generic]}
    let draggingLocation:NSPoint
    var draggedImageLocation:NSPoint {draggingLocation}
    var draggedImage:NSImage? {nil}
    var draggingSource:Any? {nil}
    let draggingSequenceNumber:Int
    var draggingFormation:NSDraggingFormation = .default
    var animatesToDestination=false
    var numberOfValidItemsForDrop=1
    var springLoadingHighlight:NSSpringLoadingHighlight {.none}
    func resetSpringLoading(){}
    func slideDraggedImage(to screenPoint:NSPoint){}
    override func namesOfPromisedFilesDropped(atDestination dropDestination:URL)->[String]? {nil}
    func enumerateDraggingItems(options enumOpts:NSDraggingItemEnumerationOptions = [],for view:NSView?,classes classArray:[AnyClass],searchOptions:[NSPasteboard.ReadingOptionKey:Any] = [:],using block:(NSDraggingItem,Int,UnsafeMutablePointer<ObjCBool>)->Void){
        var stop:ObjCBool=false
        let items=draggingPasteboard.readObjects(forClasses:classArray,options:searchOptions) ?? []
        for (i,item) in items.enumerated(){
            if let writer=item as? NSPasteboardWriting {block(NSDraggingItem(pasteboardWriter:writer),i,&stop)}
            if stop.boolValue {break}
        }
    }
    init(_ file:URL,_ window:NSWindow,_ sequence:Int) {
        draggingDestinationWindow=window
        draggingLocation=CGPoint(x:window.frame.width/2,y:window.frame.height/2)
        draggingSequenceNumber=sequence
        super.init()
        precondition(draggingPasteboard.writeObjects([file as NSURL]))
    }
}

@main @MainActor enum InkDrop {
    static func settle(_ panel:DeskPanel){
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        RunLoop.main.run(until:.now+0.25)
    }
    static func main()throws{
        setbuf(stdout,nil)
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],env["TMPDIR"]==root,env["CFFIXED_USER_HOME"]==env["HOME"] else{exit(2)}
        _=NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        NSApp.finishLaunching()
        let directory=URL(fileURLWithPath:root,isDirectory:true)
        let desk=Desktop(file:LayoutFile(url:directory.appendingPathComponent("Drop.json")))
        desk.restore()
        let file=directory.appendingPathComponent("Orbit.pdf")
        let note=NSAttributedString(string:"Orbit sample",attributes:[.font:NSFont.systemFont(ofSize:32)])
        var bounds=CGRect(x:0,y:0,width:480,height:200)
        let context=CGContext(file as CFURL,mediaBox:&bounds,nil)!
        context.beginPDFPage(nil)
        context.textPosition=CGPoint(x:20,y:90)
        CTLineDraw(CTLineCreateWithAttributedString(note),context)
        context.endPDFPage();context.closePDF()
        let original=try Data(contentsOf:file)
        var recognized:LensPage?
        InkLens.finished={recognized=$0}
        defer {InkLens.finished=nil}
        for (i,entry) in [CatalogEntry.ink(.lens),.ink(.shelf),.panel(.files)].enumerated(){
            let tile=Tile(entry.draft(in:desk).record)
            desk.track(tile,restoring:false)
            let panel=DeskPanel(tile,desk:desk,show:false)
            defer {panel.dispose()}
            panel.setFrameOrigin(CGPoint(x:(NSScreen.screens.map{$0.frame.minX}.min() ?? 0)-4096,y:0))
            panel.orderFrontRegardless()
            settle(panel)
            let drop=Drop(file,panel,i+1)
            defer {drop.draggingPasteboard.releaseGlobally()}
            let root=panel.contentView!
            var node=root.hitTest(drop.draggingLocation)
            while let current=node,current !== root,current.registeredDraggedTypes.isEmpty {node=current.superview}
            func find(_ parent:NSView)->NSView? {
                guard parent.bounds.contains(parent.convert(drop.draggingLocation,from:nil)) else{return nil}
                for child in parent.subviews.reversed(){if let found=find(child){return found}}
                return parent.registeredDraggedTypes.isEmpty ? nil:parent
            }
            let view=node?.registeredDraggedTypes.isEmpty==false ? node! : (find(root) ?? root)
            let operation=view.draggingEntered(drop)
            print(entry.name,"registered",view.registeredDraggedTypes.count,"operation",operation.rawValue)
            let prepared=view.prepareForDragOperation(drop)
            let accepted=prepared && view.performDragOperation(drop)
            view.concludeDragOperation(drop)
            settle(panel)
            print("accepted",accepted,"parked",tile.personalPaths.count)
            precondition(accepted && !operation.isEmpty)
            if entry == .ink(.lens) {
                for _ in 0..<8 where recognized==nil {settle(panel)}
                precondition(recognized?.text=="Orbit sample")
            }
            if entry == .ink(.lens) {precondition(tile.personalPaths.isEmpty && tile.options["orbitLens"]=="1")}
            else {precondition(tile.personalPaths==[file.path])}
            precondition(desk.window==nil)
        }
        let result=try Data(contentsOf:file)
        precondition(result==original)
        print("PASS · local drag into Lens, Shelf and Files · original data unchanged")
    }
}
