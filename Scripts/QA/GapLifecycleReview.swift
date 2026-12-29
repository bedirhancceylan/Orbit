import AppKit
import SwiftUI
@testable import Desk

// A real InkFace, one synthetic local calendar and an inert Desktop model.
// Do not launch the app delegate, invoke desktop refresh, or install any panel.
@main @MainActor
enum GapLifecycleReview {
    final class SampleClock {
        var active:TimeInterval=0
        var now=Date.now
        func attach(_ store:FocusStore) {
            store.now={self.now}
            store.reading={ClockReading(continuous:self.active,awake:self.active)}
            store.onChange=nil
            store.announce={_,_ in preconditionFailure("Unexpected alert")}
            store.cancelAlert={_ in preconditionFailure("Unexpected alert")}
        }
    }

    static func main() throws {
        let env=ProcessInfo.processInfo.environment
        guard let root=env["ORBIT_TEST_ROOT"],root==env["TMPDIR"],
              let home=env["HOME"],home==env["CFFIXED_USER_HOME"],
              CommandLine.arguments.count==2 else {exit(2)}
        setbuf(stdout,nil)
        _=NSApplication.shared
        OrbitLanguage.english=false
        let output=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        let desk=Desktop(file:LayoutFile(url:URL(fileURLWithPath:root).appendingPathComponent("gap-test.json")))
        let clock=SampleClock()
        let base=clock.now
        clock.attach(desk.focus)
        let tile=Tile(PanelID.timer.record(style:.dusk))
        tile.options[InkDesign.key]="1"
        tile.options["orbitGap"]="1"
        tile.options["gapLocalOnly"]="1"
        tile.options["gapMinutes"]="18"
        tile.setMode("focus")
        tile.configureStudy(work:1500,rest:300)
        tile.timer.tone = .silent
        let start=Date.now+20*60+45
        tile.campusAgenda=CampusAgenda(saved:[CampusEvent(title:"Test",kind:.meeting,start:start,end:start+1800)])
        tile.desktop=desk
        desk.items=[tile]
        desk.itemsByID[tile.id]=tile
        desk.board=OrbitBoard([tile.record])
        precondition(!desk.hasStarted && tile.campusAgenda.calendarID==nil)
        let host=NSHostingView(rootView:InkFace(tile:tile,design:.gap)
            .frame(width:320,height:168)
            .padding(16).environment(\.colorScheme,.dark)
            .environment(\.displayScale,2)
            .background(Color.rgb(0x17191e)))
        host.sizingOptions=[]
        host.frame=CGRect(x:0,y:0,width:352,height:200)
        let window=NSWindow(contentRect:host.frame,styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.appearance=NSAppearance(named:.darkAqua)
        window.contentView=host
        defer {window.contentView=nil;window.close()}
        func render(_ phase:String) throws {
            precondition(tile.inkDesign == .gap && tile.isStudyMode)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:.now+0.24)
            host.layoutSubtreeIfNeeded()
            let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:704,pixelsHigh:400,
                 bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            bitmap.size=host.bounds.size
            host.cacheDisplay(in:host.bounds,to:bitmap)
            guard let data=bitmap.representation(using:.png,properties:[:]) else {throw CocoaError(.fileWriteUnknown)}
            try data.write(to:output.appendingPathComponent(phase+".png"),options:.atomic)
            print(phase,"design=gap","seconds",Int(tile.timer.remaining(at:clock.now)),"sessions",desk.focus.archive.sessions.count)
        }
        try render("01-ready")
        clock.now=base+clock.active
        let plan=desk.gapPlan(for:tile,at:clock.now)
        let minutes=plan.minutes(18)
        precondition(minutes==18 && plan.canStart(minutes))
        // Use the exact timer entry point called by Desktop.startGap. Desktop.tick
        // would initialize unrelated account services and is deliberately omitted.
        desk.focus.start(tile:tile,label:InkDesign.gap.name,minutes:minutes)
        guard let run=tile.timer.runID,tile.timer.running else {throw CocoaError(.fileReadCorruptFile)}
        try render("02-running")
        clock.active=420
        clock.now=base+clock.active
        desk.focus.toggle(tile)
        precondition(tile.timer.paused && tile.timer.remaining(at:clock.now)==660)
        try render("03-paused")
        let encoded=try JSONEncoder().encode(tile.record)
        let restored=Tile(try JSONDecoder().decode(Record.self,from:encoded))
        let archive=try JSONDecoder().decode(FocusArchive.self,from:JSONEncoder().encode(desk.focus.archive))
        let replacement=FocusStore()
        clock.attach(replacement)
        replacement.restore(archive)
        replacement.update(restored,at:clock.now,restoring:true)
        precondition(restored.inkDesign == .gap && restored.timer.runID==run && restored.timer.paused)
        precondition(restored.timer.remaining(at:clock.now)==660 && replacement.archive.sessions[run]?.seconds==420)
        print("restore design=gap same run 660 seconds left and 420 recorded")
        clock.active+=60
        clock.now=base+clock.active
        desk.focus.toggle(tile)
        precondition(tile.timer.running && tile.timer.runID==run)
        try render("04-resumed")
        clock.active+=660
        clock.now=base+clock.active
        desk.focus.update(tile,at:clock.now)
        precondition(tile.timer.ringing && tile.timer.runID==run)
        try render("05-ringing")
        tile.acknowledge()
        try render("06-finished")
        precondition(desk.focus.archive.completedCount==1 && desk.focus.archive.sessions[run]?.seconds==1080)
        precondition(desk.panels.isEmpty && !desk.hasStarted && tile.options["timerNotify"]==nil)
        print("PASS one session 1080 work seconds 60 paused seconds excluded")
    }
}
