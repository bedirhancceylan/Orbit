import AppKit
import Combine
import XCTest
@testable import Desk

/// A card takes the keys with a click. They never come to it by themselves.
final class DeskKeysTests:XCTestCase {
    func testAClickBringsTheKeysWithNavigationOrWhereAPlaceAsks() {
        for (navigation,asked) in [(true,false),(false,true),(true,true)] {
            XCTAssertTrue(DeskKeys.take(navigation:navigation,asked:asked,key:false,covered:false,arranging:false))
            XCTAssertFalse(DeskKeys.take(navigation:navigation,asked:asked,key:true,covered:false,arranging:false),"A second click keeps the marked control")
            XCTAssertFalse(DeskKeys.take(navigation:navigation,asked:asked,key:false,covered:true,arranging:false))
            XCTAssertFalse(DeskKeys.take(navigation:navigation,asked:asked,key:false,covered:false,arranging:true))
        }
        XCTAssertFalse(DeskKeys.take(navigation:false,asked:false,key:false,covered:false,arranging:false),"Somebody with the mouse types on in the other app")
    }

    func testAHeldKeyPressesOneButtonOnce() {
        for code in [UInt16(49),36,76] {
            XCTAssertTrue(DeskKeys.ignores(repeated:true,code:code,typing:false))
            XCTAssertFalse(DeskKeys.ignores(repeated:false,code:code,typing:false),"A press of its own always works")
            XCTAssertFalse(DeskKeys.ignores(repeated:true,code:code,typing:true),"Spaces and lines in a text")
        }
        // Tab, the arrows and Delete go on for as long as they are held.
        for code in [UInt16(48),51,123,124,125,126] {XCTAssertFalse(DeskKeys.ignores(repeated:true,code:code,typing:false))}
    }
    func testTheKeysGoBackOnlyToAnotherApp() {
        XCTAssertTrue(DeskKeys.returns(front:7,own:8))
        XCTAssertFalse(DeskKeys.returns(front:8,own:8),"The catalog of Orbit is in front")
        XCTAssertFalse(DeskKeys.returns(front:nil,own:8))
    }
    func testTheFormerAppIsForgottenOnceSomebodyWorksInOrbit() {
        for window in [false,true] {XCTAssertEqual(DeskKeys.former(7,front:9,own:8,window:window),9,"The catalog may lie behind it")}
        XCTAssertEqual(DeskKeys.former(7,front:8,own:8,window:false),7,"A question has brought Orbit forward")
        XCTAssertNil(DeskKeys.former(7,front:8,own:8,window:true),"The catalog is in front")
    }
    func testWhatOpensLateLeavesTheKeysToSomebodyWhoTypes() {
        XCTAssertFalse(DeskKeys.late(press:0.1,key:4),"The press on the card came last")
        XCTAssertTrue(DeskKeys.late(press:8,key:0.5),"Somebody types in another app by now")
        XCTAssertTrue(DeskKeys.late(press:.infinity,key:4),"Nobody has pressed this card")
    }
    func testTheKeysAreSpareOnceWhatOpenedHasClosed() {
        func spare(navigation:Bool=false,key:Bool=true,open:Bool=false,focused:Bool=false,dragging:Bool=false)->Bool {
            DeskKeys.spare(navigation:navigation,key:key,open:open,focused:focused,dragging:dragging)
        }
        XCTAssertTrue(spare())
        XCTAssertFalse(spare(navigation:true),"Tab goes on from there")
        XCTAssertFalse(spare(key:false),"Somebody has gone elsewhere")
        XCTAssertFalse(spare(open:true),"One question follows another")
        XCTAssertFalse(spare(focused:true),"Somebody types or uses the arrows")
        XCTAssertFalse(spare(dragging:true),"Esc ends the move")
    }
    func testAQuestionBringsOrbitForwardAndTheFormerAppBack() {
        XCTAssertEqual(DeskKeys.question(away:true,keys:false,windows:false),.comesForward)
        XCTAssertEqual(DeskKeys.question(away:true,keys:false,windows:true),.quiet,"The catalog stays behind the other windows")
        XCTAssertEqual(DeskKeys.question(away:true,keys:true,windows:false),.quiet,"A popover would close")
        for keys in [false,true] {
            for windows in [false,true] {XCTAssertEqual(DeskKeys.question(away:false,keys:keys,windows:windows),.stays)}
            XCTAssertEqual(DeskKeys.answered(front:1,own:1,former:7,keys:keys),.formerApp)
            XCTAssertEqual(DeskKeys.answered(front:9,own:1,former:7,keys:keys),.nothing,"Somebody went to a third app")
            XCTAssertEqual(DeskKeys.answered(front:1,own:1,former:nil,keys:keys),.nothing,"Orbit was in front before")
        }
        XCTAssertEqual(DeskKeys.answered(front:7,own:1,former:7,keys:true),.window)
        XCTAssertEqual(DeskKeys.answered(front:7,own:1,former:7,keys:false),.release)
    }
    func testEscapeTakesOneStepAtATime() {
        for navigation in [false,true] {
            for typing in [false,true] {
                XCTAssertEqual(DeskKeys.escape(open:true,typing:typing,navigation:navigation),.stays,"A popover closes first")
            }
            XCTAssertEqual(DeskKeys.escape(open:false,typing:false,navigation:navigation),.goesBack)
        }
        XCTAssertEqual(DeskKeys.escape(open:false,typing:true,navigation:true),.leavesText,"Tab goes on from the text")
        XCTAssertEqual(DeskKeys.escape(open:false,typing:true,navigation:false),.goesBack)
    }
    func testNoControlIsOfferedBeforeSomebodyComes() {
        XCTAssertTrue(DeskKeys.refuse(navigation:true,visited:false))
        XCTAssertFalse(DeskKeys.refuse(navigation:true,visited:true))
        XCTAssertFalse(DeskKeys.refuse(navigation:false,visited:false))
    }

    private final class Control:NSView {
        var keys=[UInt16]()
        override var acceptsFirstResponder:Bool {true}
        override func keyDown(with event:NSEvent) {keys.append(event.keyCode)}
    }
    private final class Page:NSTextView {
        var keys=[UInt16]()
        override func keyDown(with event:NSEvent) {keys.append(event.keyCode)}
    }
    /// How often the other app got its keys back.
    private var returned=0
    /// The apps that came forward again.
    private var forward=[Int32]()
    @MainActor private func card(navigation:Bool=true,front other:Int32 = -1,_ run:(DeskPanel,DeskPanel)throws->Void) throws {
        _=NSApplication.shared
        let before=(DeskPanel.navigation,DeskPanel.front,DeskPanel.release,DeskPanel.sinceKey,DeskPanel.back)
        defer {(DeskPanel.navigation,DeskPanel.front,DeskPanel.release,DeskPanel.sinceKey,DeskPanel.back)=before}
        DeskPanel.sinceKey={.infinity}
        DeskPanel.navigation={navigation}
        returned=0
        forward=[]
        DeskPanel.back={self.forward.append($0)}
        DeskPanel.front={other}
        DeskPanel.release={self.returned += 1}
        guard let area=NSScreen.main?.visibleFrame,area.width>=700,area.height>=400 else{throw XCTSkip("A screen is needed")}
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:file))
        desk.restore()
        let panels=[0,1].map {place in
            // A card that cannot be moved gets its clicks at once, the other one only after the button was released.
            let tile=Tile(Record(kind:.stopwatch,locked:place==0))
            tile.origin=CGPoint(x:area.minX+10+CGFloat(place)*340,y:area.minY+20)
            return desk.install(tile)
        }
        defer {
            desk.panels.values.forEach{$0.dispose()}
            desk.flush()
            try? FileManager.default.removeItem(at:file)
        }
        try run(panels[0],panels[1])
    }
    @MainActor private func click(_ panel:NSPanel) throws {
        for type in [NSEvent.EventType.leftMouseDown,.leftMouseUp] {
            panel.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with:type,location:CGPoint(x:6,y:160),modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:0,
                clickCount:1,pressure:type == .leftMouseUp ? 0:1)))
        }
    }

    @MainActor private func move(_ panel:NSPanel) throws {
        for (type,x) in [(NSEvent.EventType.leftMouseDown,CGFloat(6)),(.leftMouseDragged,30),(.leftMouseUp,40)] {
            panel.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with:type,location:CGPoint(x:x,y:160),modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,context:nil,eventNumber:0,
                clickCount:1,pressure:type == .leftMouseUp ? 0:1)))
        }
    }
    @MainActor func testAMoveGivesTheKeysBack() throws {
        for navigation in [false,true] {
            try card(navigation:navigation) {_,panel in
                try move(panel)
                guard panel.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
                XCTAssertEqual(returned,1,"The app in front")
                // The card has the keys now, so the next move takes them from nobody.
                try move(panel)
                XCTAssertEqual(returned,1)
            }
            try card(navigation:navigation,front:ProcessInfo.processInfo.processIdentifier) {_,panel in
                try move(panel)
                XCTAssertEqual(returned,0,"Orbit itself is in front")
            }
        }
    }
    @MainActor func testAMoveLeavesTheKeysToTheCardThatHadThem() throws {
        try card {first,second in
            try click(first)
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
            try move(second)
            XCTAssertTrue(first.isKeyWindow)
            XCTAssertEqual(returned,0)
        }
    }
    @MainActor func testEscapeLeavesTheTextAndThenTheCard() throws {
        for navigation in [false,true] {
            try card(navigation:navigation) {panel,_ in
                let text=NSTextView(frame:CGRect(x:0,y:20,width:60,height:20))
                panel.contentView?.addSubview(text)
                try click(panel)
                XCTAssertTrue(panel.makeFirstResponder(text))
                panel.cancelOperation(nil)
                XCTAssertTrue(panel.firstResponder === panel)
                XCTAssertEqual(returned,navigation ? 0:1)
                panel.cancelOperation(nil)
                XCTAssertEqual(returned,navigation ? 1:2)
            }
        }
    }

    @MainActor func testOnlyTheFirstPressOfAHeldKeyReachesAControl() throws {
        _=NSApplication.shared
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:file)}
        let desk=Desktop(file:LayoutFile(url:file)),panel=DeskPanel(Tile(Record(kind:.stopwatch)),desk:desk,show:false)
        defer {panel.close()}
        let control=Control(frame:CGRect(x:0,y:0,width:10,height:10)),text=Page(frame:CGRect(x:0,y:20,width:60,height:20))
        panel.contentView?.addSubview(control)
        panel.contentView?.addSubview(text)
        func press(_ code:UInt16,_ letter:String,again:Bool) throws {
            panel.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,
                context:nil,characters:letter,charactersIgnoringModifiers:letter,isARepeat:again,keyCode:code)))
        }
        XCTAssertTrue(panel.makeFirstResponder(control))
        for again in [false,true,true,false] {try press(49," ",again:again)}
        try press(36,"\r",again:true)
        try press(0,"a",again:true)
        XCTAssertEqual(control.keys,[49,49,0])
        XCTAssertTrue(panel.makeFirstResponder(text))
        for again in [false,true,true] {try press(49," ",again:again)}
        XCTAssertEqual(text.keys,[49,49,49])
    }
    @MainActor func testAClickOnAQuietPlaceInARealWindow() throws {
        try card {first,second in
            XCTAssertFalse(first.isKeyWindow || second.isKeyWindow,"Nobody has clicked a card")
            try click(first)
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
            XCTAssertTrue(first.firstResponder === first,"No control is marked before Tab")
            try click(second)
            XCTAssertTrue(second.isKeyWindow)
            XCTAssertTrue(second.firstResponder === second)
        }
    }
    @MainActor func testWithoutNavigationAQuietPlaceLeavesTheKeysAlone() throws {
        try card(navigation:false) {first,second in
            for panel in [first,second] {
                try click(panel)
                XCTAssertFalse(panel.isKeyWindow,"The letters go on into the app in front")
            }
            // Somebody turns the navigation of macOS on.
            DeskPanel.navigation={true}
            try click(first)
            XCTAssertFalse(first.becomesKeyOnlyIfNeeded)
        }
    }
    @MainActor func testWhatAPressOpensGetsTheKeys() throws {
        try card(navigation:false) {first,second in
            try click(first)
            DeskPanel.askForKeys()
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
            let popover=NSPopover(),page=NSViewController()
            page.view=NSView(frame:CGRect(x:0,y:0,width:80,height:40))
            popover.contentViewController=page
            popover.animates=false
            popover.show(relativeTo:CGRect(x:0,y:0,width:20,height:20),of:try XCTUnwrap(second.contentView),preferredEdge:.maxY)
            defer {popover.close()}
            RunLoop.main.run(until:Date()+0.3)
            XCTAssertTrue(second.isKeyWindow || page.view.window?.isKeyWindow==true,"Esc closes the popover")
        }
    }
    @MainActor func testTheQuickMenuGivesTheKeysBack() throws {
        try card(navigation:false) {first,_ in
            let desk=try XCTUnwrap(first.desk)
            desk.toggleHub()
            guard desk.hub?.isKeyWindow==true else{desk.closeHub();throw XCTSkip("No window of this process gets the keys here")}
            desk.closeHub(restore:true)
            XCTAssertEqual(returned,1,"The app in front")
            try click(first)
            DeskPanel.askForKeys()
            desk.toggleHub()
            desk.closeHub(restore:true)
            XCTAssertTrue(first.isKeyWindow,"Somebody was typing on the card")
            XCTAssertEqual(returned,1)
        }
    }
    @MainActor func testEscOnTheSettingsOfACardGivesTheKeysBack() throws {
        try card(navigation:false) {first,_ in
            let desk=try XCTUnwrap(first.desk)
            desk.showCardPanel(first.tile)
            let panel=try XCTUnwrap(desk.cardPanel)
            guard panel.isKeyWindow else{desk.closeCardPanel();throw XCTSkip("No window of this process gets the keys here")}
            panel.cancelOperation(nil)
            RunLoop.main.run(until:Date()+0.1)
            XCTAssertNil(desk.cardPanel)
            XCTAssertEqual(returned,1)
        }
    }
    @MainActor func testAPopoverGivesTheKeysBackWhenItCloses() throws {
        try card(navigation:false) {first,_ in
            try click(first)
            let popover=NSPopover(),page=NSViewController()
            page.view=NSView(frame:CGRect(x:0,y:0,width:80,height:40))
            popover.contentViewController=page
            popover.animates=false
            popover.show(relativeTo:CGRect(x:0,y:0,width:20,height:20),of:try XCTUnwrap(first.contentView),preferredEdge:.maxY)
            RunLoop.main.run(until:Date()+0.4)
            guard first.isKeyWindow || page.view.window?.isKeyWindow==true else{popover.close();throw XCTSkip("No window of this process gets the keys here")}
            XCTAssertEqual(returned,0,"It is still open")
            popover.close()
            RunLoop.main.run(until:Date()+0.4)
            XCTAssertEqual(returned,1)
        }
    }
    /// A popover of the card that has come with a press, and nothing in it takes the keys from the card.
    @MainActor private func popover(on card:DeskPanel) throws->NSPopover {
        try click(card)
        let popover=NSPopover(),page=NSViewController()
        page.view=NSView(frame:CGRect(x:0,y:0,width:80,height:40))
        popover.contentViewController=page
        popover.animates=false
        popover.show(relativeTo:CGRect(x:0,y:0,width:20,height:20),of:try XCTUnwrap(card.contentView),preferredEdge:.maxY)
        RunLoop.main.run(until:Date()+0.4)
        guard card.isKeyWindow || page.view.window?.isKeyWindow==true else{popover.close();throw XCTSkip("No window of this process gets the keys here")}
        return popover
    }
    /// The chart of the study card had the focus after its goal was closed, and the keys stayed there.
    @MainActor func testAChartThatGotTheFocusByItselfDoesNotKeepTheKeys() throws {
        try card(navigation:false) {first,_ in
            let chart=Control(frame:CGRect(x:0,y:0,width:10,height:10))
            first.contentView?.addSubview(chart)
            let opened=try popover(on:first)
            XCTAssertTrue(first.makeFirstResponder(chart),"SwiftUI does this some time after the card got the keys")
            opened.close()
            RunLoop.main.run(until:Date()+0.5)
            XCTAssertEqual(returned,1,"The app in front")
        }
    }
    /// A list with arrows or a line to type in has asked for the keys itself.
    @MainActor func testAListThatAskedForTheKeysKeepsThem() throws {
        try card(navigation:false) {first,_ in
            let list=Control(frame:CGRect(x:0,y:0,width:10,height:10))
            first.contentView?.addSubview(list)
            let opened=try popover(on:first)
            first.makeKey()
            DeskPanel.askForKeys()
            XCTAssertTrue(first.makeFirstResponder(list))
            opened.close()
            RunLoop.main.run(until:Date()+0.5)
            XCTAssertEqual(returned,0)
        }
    }
    /// A window leaves with an animation, and AppKit does not tell when it has gone.
    @MainActor func testTheKeysGoBackOnceWhatClosesHasLeft() throws {
        try card(navigation:false) {first,_ in
            let opened=try popover(on:first)
            let rest=NSPanel(contentRect:CGRect(x:first.frame.minX,y:first.frame.minY,width:60,height:40),styleMask:[.titled,.nonactivatingPanel],backing:.buffered,defer:false)
            rest.isReleasedWhenClosed=false
            first.addChildWindow(rest,ordered:.above)
            defer {rest.close()}
            XCTAssertTrue(rest.isVisible && rest.canBecomeKey)
            opened.close()
            RunLoop.main.run(until:Date()+0.4)
            XCTAssertEqual(returned,0,"Something is still there")
            first.removeChildWindow(rest)
            rest.orderOut(nil)
            RunLoop.main.run(until:Date()+0.4)
            XCTAssertEqual(returned,1)
        }
    }
    /// The window of a question is an ordinary one, so Orbit itself can be in front when it closes.
    @MainActor func testTheAppThatWasInFrontComesBackAfterAQuestionBroughtOrbitForward() throws {
        try card(navigation:false,front:-7) {first,_ in
            try click(first)
            NotificationCenter.default.post(name:NSWindow.willBeginSheetNotification,object:first)
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
            DeskPanel.front={ProcessInfo.processInfo.processIdentifier}
            NotificationCenter.default.post(name:NSWindow.didEndSheetNotification,object:first)
            RunLoop.main.run(until:Date()+0.4)
            XCTAssertEqual(forward,[-7])
            XCTAssertEqual(returned,0,"No other app is in front that could take them")
        }
    }
    /// Somebody works in the catalog and presses a card. The app from an earlier press came in front of the catalog then.
    @MainActor func testNoAppFromAnEarlierPressComesInFrontOfTheCatalog() throws {
        let own=ProcessInfo.processInfo.processIdentifier
        try card(navigation:false,front:-7) {first,_ in
            try click(first)
            let catalog=NSWindow(contentRect:CGRect(x:40,y:40,width:200,height:120),styleMask:[.titled],backing:.buffered,defer:false)
            catalog.isReleasedWhenClosed=false
            catalog.orderFront(nil)
            defer {catalog.close()}
            XCTAssertTrue(DeskQuestion.windowsOpen)
            DeskPanel.front={own}
            try popover(on:first).close()
            RunLoop.main.run(until:Date()+0.5)
            XCTAssertEqual(forward,[])
        }
        try card(navigation:false,front:-7) {first,_ in
            try click(first)
            DeskPanel.front={-9}
            DeskPanel.anotherAppCame()
            DeskPanel.front={own}
            try popover(on:first).close()
            RunLoop.main.run(until:Date()+0.5)
            XCTAssertEqual(forward,[],"Somebody has used a third app since")
        }
    }
    @MainActor func testAQuestionFromOrbitDoesNotRestoreAnAppFromAnEarlierPress() throws {
        try card(navigation:false,front:-7) {first,second in
            try click(first)
            DeskPanel.front={ProcessInfo.processInfo.processIdentifier}
            for panel in [second,first] {
                try click(panel)
                NotificationCenter.default.post(name:NSWindow.willBeginSheetNotification,object:panel)
                guard panel.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
                NotificationCenter.default.post(name:NSWindow.didEndSheetNotification,object:panel)
                RunLoop.main.run(until:Date()+0.3)
                XCTAssertTrue(forward.isEmpty,"Orbit was already in front on this press")
                XCTAssertEqual(returned,0)
            }
        }
    }
    @MainActor func testAQuestionLeavesTheKeysToAnEditorOrANewChoice() throws {
        enum Next {case editor, arrow, request, otherApp}
        for next in [Next.editor,.arrow,.request,.otherApp] {
            try card(navigation:false,front:-7) {panel,_ in
                try click(panel)
                let host=try XCTUnwrap(panel.contentView),center=NotificationCenter.default
                let text=Page(frame:CGRect(x:0,y:20,width:60,height:20))
                if next == .editor {
                    host.addSubview(text)
                    XCTAssertTrue(panel.makeFirstResponder(text))
                }
                center.post(name:NSWindow.willBeginSheetNotification,object:panel)
                guard panel.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
                switch next {
                case .editor:XCTAssertTrue(panel.firstResponder===text)
                case .request:DeskPanel.askForKeys() // The new field has not appeared yet.
                case .otherApp:DeskPanel.front={-8}
                case .arrow:break
                }
                center.post(name:NSWindow.didEndSheetNotification,object:panel)
                if next == .arrow {
                    let chart=Control(frame:CGRect(x:0,y:20,width:60,height:20))
                    host.addSubview(chart)
                    XCTAssertTrue(panel.makeFirstResponder(chart))
                    panel.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                        windowNumber:panel.windowNumber,context:nil,characters:"\u{F703}",charactersIgnoringModifiers:"\u{F703}",isARepeat:false,keyCode:124)))
                    XCTAssertEqual(chart.keys,[124])
                }
                RunLoop.main.run(until:Date()+0.3)
                XCTAssertEqual(returned,0,"After \(next)")
                XCTAssertTrue(forward.isEmpty)
            }
        }
    }
    /// Somebody quits with two versions of the desk and goes back to choose one: the catalog has to be in front.
    @MainActor func testWhatAnAnswerOpensComesBeforeTheFormerApp() throws {
        _=NSApplication.shared
        let own=ProcessInfo.processInfo.processIdentifier
        guard let other=NSWorkspace.shared.runningApplications.first(where:{$0.processIdentifier != own}),NSApp.keyWindow==nil,
              !NSApp.windows.contains(where:{$0.isVisible && $0.canBecomeMain}) else{throw XCTSkip("Another app and no window of this one are needed")}
        let before=(DeskQuestion.front,DeskQuestion.forward,DeskQuestion.back)
        defer {(DeskQuestion.front,DeskQuestion.forward,DeskQuestion.back)=before}
        var steps=[String](),here=false
        DeskQuestion.front={here ? NSRunningApplication.current:other}
        DeskQuestion.forward={here=true;steps.append("forward")}
        DeskQuestion.back={app in here=false;steps.append(app===other ? "back":"wrong")}
        DeskQuestion(NSPanel()).end()
        XCTAssertEqual(steps,["forward"],"The answer has its turn first")
        // Another question follows at once.
        DeskQuestion(NSPanel()).end()
        for _ in 0..<100 where steps.count<2 {RunLoop.main.run(until:Date()+0.05)}
        XCTAssertEqual(steps,["forward","back"])
        steps=[]
        DeskQuestion(NSPanel()).end()
        DeskQuestion.stays()
        RunLoop.main.run(until:Date()+0.05)
        XCTAssertEqual(steps,["forward"],"The catalog is open now")
    }
    /// The letters after a question went nowhere: the former app was asked once, and Orbit still had the keys afterwards.
    @MainActor func testAQuestionLooksWhetherTheFormerAppHasTheKeysAgain() throws {
        _=NSApplication.shared
        let own=ProcessInfo.processInfo.processIdentifier
        guard let other=NSWorkspace.shared.runningApplications.first(where:{$0.processIdentifier>0 && $0.processIdentifier != own}),
              NSApp.keyWindow==nil,!DeskQuestion.windowsOpen else{throw XCTSkip("Another app and no window of this one are needed")}
        let before=(DeskQuestion.front,DeskQuestion.forward,DeskQuestion.back,DeskQuestion.active,DeskQuestion.sinceClick,DeskPanel.release,DeskPanel.sinceKey)
        defer {(DeskQuestion.front,DeskQuestion.forward,DeskQuestion.back,DeskQuestion.active,DeskQuestion.sinceClick,DeskPanel.release,DeskPanel.sinceKey)=before}
        var here=false,keys=false,steps=[String]()
        DeskQuestion.front={here ? NSRunningApplication.current:other}
        DeskQuestion.active={here || keys}
        DeskQuestion.sinceClick={.infinity}
        DeskPanel.sinceKey={.infinity}
        DeskQuestion.forward={here=true}
        DeskPanel.release={keys=false;steps.append("release")}
        @MainActor func ask(onCard:Bool=false) {
            steps=[]
            here=onCard
            if onCard {DeskQuestion.giveBack(to:other.processIdentifier)} else {DeskQuestion(NSPanel()).end()}
            RunLoop.main.run(until:Date()+0.9)
        }
        // macOS turns the first try down.
        DeskQuestion.back={_ in steps.append("back");here=steps.count<2}
        for onCard in [false,true] {
            ask(onCard:onCard)
            XCTAssertEqual(steps,["back","back"])
            XCTAssertFalse(here)
        }
        // The other app is in front, but a card has become the key window after the question.
        DeskQuestion.back={_ in steps.append("back");here=false;keys=true}
        ask()
        XCTAssertEqual(steps,["back","release"])
        // Everything arrived at once, so nobody is asked again.
        DeskQuestion.back={_ in steps.append("back");here=false}
        ask()
        XCTAssertEqual(steps,["back"])
        // Somebody has pressed something in Orbit since.
        DeskQuestion.sinceClick={0}
        DeskQuestion.back={_ in steps.append("back")}
        ask()
        XCTAssertEqual(steps,["back"])
        DeskQuestion.sinceClick={.infinity}
        DeskPanel.sinceKey={0}
        ask()
        XCTAssertEqual(steps,["back"],"Keyboard input cancels retries too")
        // A field opens on the card in the same turn as the answer.
        steps=[]
        DeskQuestion.giveBack(to:other.processIdentifier)
        DeskQuestion.lookAway()
        RunLoop.main.run(until:Date()+0.2)
        XCTAssertTrue(steps.isEmpty,"The first handover was still queued")
    }
    /// The catalog is open behind another app. A question leaves it there, as long as it gets the keys.
    @MainActor func testAQuietQuestionWithoutTheKeysBringsOrbitForward() throws {
        _=NSApplication.shared
        let own=ProcessInfo.processInfo.processIdentifier
        guard let other=NSWorkspace.shared.runningApplications.first(where:{$0.processIdentifier != own}) else{throw XCTSkip("Another app is needed")}
        let before=(DeskQuestion.front,DeskQuestion.forward,DeskQuestion.back,DeskQuestion.active)
        defer {(DeskQuestion.front,DeskQuestion.forward,DeskQuestion.back,DeskQuestion.active)=before}
        let catalog=NSWindow(contentRect:CGRect(x:40,y:40,width:200,height:120),styleMask:[.titled],backing:.buffered,defer:false)
        catalog.isReleasedWhenClosed=false
        catalog.orderFront(nil)
        defer {catalog.close()}
        for keys in [true,false] {
            var came=0
            DeskQuestion.front={other}
            DeskQuestion.back={_ in}
            DeskQuestion.active={keys}
            DeskQuestion.forward={came += 1}
            let window=NSPanel(contentRect:CGRect(x:60,y:60,width:100,height:60),styleMask:[.titled],backing:.buffered,defer:false)
            window.isReleasedWhenClosed=false
            let question=DeskQuestion(window)
            XCTAssertEqual(came,0)
            window.orderFront(nil)
            RunLoop.main.run(until:Date()+0.4)
            window.close()
            question.end()
            XCTAssertEqual(came,keys ? 0:1)
            RunLoop.main.run(until:Date()+0.05)
        }
    }
    @MainActor func testAFieldThatAPressOpenedKeepsTheCursorWhileTheCardChanges() throws {
        for navigation in [false,true] {
            try card(navigation:navigation) {first,_ in
                try click(first)
                DeskPanel.askForKeys()
                guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
                let host=try XCTUnwrap(first.contentView),field=NSTextField(string:""),opener=FieldOpener(frame:CGRect(x:10,y:20,width:80,height:20))
                field.frame=opener.frame
                host.addSubview(opener)
                host.addSubview(field)
                XCTAssertTrue(FieldOpener.field(in:host,at:field.convert(CGPoint(x:40,y:10),to:nil))===field)
                XCTAssertNil(FieldOpener.field(in:host,at:field.convert(CGPoint(x:400,y:10),to:nil)))
                RunLoop.main.run(until:Date()+0.1)
                XCTAssertTrue(FieldOpener.writes(first.firstResponder,in:field))
                // Something else on the card takes the focus away while it changes.
                first.makeFirstResponder(nil)
                RunLoop.main.run(until:Date()+0.15)
                XCTAssertTrue(FieldOpener.writes(first.firstResponder,in:field))
                RunLoop.main.run(until:Date()+0.7)
                first.makeFirstResponder(nil)
                RunLoop.main.run(until:Date()+0.15)
                XCTAssertFalse(FieldOpener.writes(first.firstResponder,in:field),"Later somebody has left the field on purpose")
            }
        }
    }
    @MainActor func testEscClosesAPopoverWithoutKeyboardNavigation() throws {
        for field in [nil,NSTextField(string:"")] {
            try card(navigation:false) {first,_ in
                try click(first)
                let popover=NSPopover(),page=NSViewController()
                page.view=NSView(frame:CGRect(x:0,y:0,width:80,height:40))
                if let field {page.view.addSubview(field)}
                popover.contentViewController=page
                popover.animates=false
                popover.show(relativeTo:CGRect(x:0,y:0,width:20,height:20),of:try XCTUnwrap(first.contentView),preferredEdge:.maxY)
                defer {popover.close()}
                RunLoop.main.run(until:Date()+0.4)
                let window=try XCTUnwrap(page.view.window)
                guard first.isKeyWindow || window.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
                if field != nil {XCTAssertTrue(window.isKeyWindow,"There is something to type in")}
                // Who has the keys without a text is up to AppKit.
                else {
                    first.cancelOperation(nil)
                    // A normal letter in the dismissal turn must not cancel the pending handoff.
                    first.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                        windowNumber:first.windowNumber,context:nil,characters:"d",charactersIgnoringModifiers:"d",isARepeat:false,keyCode:2)))
                    RunLoop.main.run(until:Date()+0.4)
                    XCTAssertFalse(popover.isShown)
                    XCTAssertEqual(returned,1,"The app in front")
                }
            }
        }
    }
    @MainActor func testWhatOpensLateTakesNoKeysButAQuestionDoes() throws {
        try card(navigation:false) {first,_ in
            try click(first)
            DeskPanel.sinceKey={0}
            RunLoop.main.run(until:Date()+0.05)
            DeskPanel.askForKeys()
            XCTAssertFalse(first.isKeyWindow,"The letters go on into the app in front")
            // Return in the app in front could do anything there.
            NotificationCenter.default.post(name:NSWindow.willBeginSheetNotification,object:first)
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
        }
    }
    @MainActor func testTheFirstClickAfterAnotherAppReadsTheCardsAgain() {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:file))
        var visits=0
        let watch=NotificationCenter.default.publisher(for:.orbitVisited,object:desk).sink {_ in visits += 1}
        defer {watch.cancel()}
        desk.arrive(active:false)
        XCTAssertEqual(visits,0,"Nobody was in another app")
        desk.anotherAppCame()
        for _ in 0..<2 {desk.arrive(active:false)}
        XCTAssertEqual(visits,1)
        desk.anotherAppCame()
        desk.arrive(active:true)
        desk.arrive(active:false)
        XCTAssertEqual(visits,1,"macOS has told that Orbit is active")
    }
    @MainActor func testAPlaceWithKeysOfItsOwnAsksForThem() throws {
        try card(navigation:false) {first,second in
            for panel in [first,second] {
                let host=try XCTUnwrap(panel.contentView),area=WidgetKeyArea(frame:host.bounds)
                host.addSubview(area)
                try click(panel)
                guard panel.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
                XCTAssertTrue(panel.keyAreas.contains(area))
                area.removeFromSuperview()
                XCTAssertFalse(panel.keyAreas.contains(area))
            }
        }
    }
    @MainActor func testAControlIsMarkedOnlyWhereTheKeysAre() throws {
        try card {first,second in
            let control=Control(frame:CGRect(x:0,y:0,width:10,height:10)),text=NSTextView(frame:CGRect(x:0,y:20,width:10,height:10))
            first.contentView?.addSubview(control)
            first.contentView?.addSubview(text)
            XCTAssertTrue(first.firstResponder === first && second.firstResponder === second)
            XCTAssertFalse(first.makeFirstResponder(control),"Nobody has come to the card yet")
            try click(first)
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
            @MainActor func leave(_ responder:NSView) throws {
                try click(first)
                XCTAssertTrue(first.makeFirstResponder(responder))
                try click(second)
                RunLoop.main.run(until:Date()+0.1)
            }
            try leave(control)
            XCTAssertTrue(first.firstResponder === first,"The keys are on the other card")
            try leave(text)
            XCTAssertTrue(first.firstResponder === text,"A text that is half written stays open")
        }
    }
}
