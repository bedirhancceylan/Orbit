import AppKit
import XCTest
@testable import Desk

/// A card takes the keys with a click and gives them back with Esc. They never come to it by themselves.
final class DeskKeysTests:XCTestCase {
    func testOnlyAClickWithKeyboardNavigationBringsTheKeys() {
        XCTAssertTrue(DeskKeys.take(navigation:true,key:false,covered:false,arranging:false))
        XCTAssertFalse(DeskKeys.take(navigation:false,key:false,covered:false,arranging:false),"Somebody with the mouse types on in the other app")
        XCTAssertFalse(DeskKeys.take(navigation:true,key:true,covered:false,arranging:false),"A second click keeps the marked control")
        XCTAssertFalse(DeskKeys.take(navigation:true,key:false,covered:true,arranging:false))
        XCTAssertFalse(DeskKeys.take(navigation:true,key:false,covered:false,arranging:true))
    }
    func testEscGivesThemToTheAppInFront() {
        XCTAssertTrue(DeskKeys.giveBack(navigation:true,key:true,active:false))
        XCTAssertFalse(DeskKeys.giveBack(navigation:true,key:true,active:true),"Orbit itself is in front")
        XCTAssertFalse(DeskKeys.giveBack(navigation:true,key:false,active:false))
        XCTAssertFalse(DeskKeys.giveBack(navigation:false,key:true,active:false),"A field keeps them as before")
    }

    func testAMovedCardGivesThemBackWithoutEsc() {
        XCTAssertTrue(DeskKeys.giveBack(borrowed:true,key:true,active:false))
        XCTAssertFalse(DeskKeys.giveBack(borrowed:false,key:true,active:false),"Somebody had come to this card before")
        XCTAssertFalse(DeskKeys.giveBack(borrowed:true,key:true,active:true))
        XCTAssertFalse(DeskKeys.giveBack(borrowed:true,key:false,active:false))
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
    @MainActor private func card(_ run:(DeskPanel,DeskPanel)throws->Void) throws {
        _=NSApplication.shared
        let before=DeskPanel.navigation
        defer {DeskPanel.navigation=before}
        DeskPanel.navigation={true}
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
    @MainActor private func escape(_ panel:NSPanel) throws {
        panel.sendEvent(try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,
            context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53)))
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
    @MainActor func testAClickOnAQuietPlaceAndEscInARealWindow() throws {
        try card {first,second in
            XCTAssertFalse(first.isKeyWindow || second.isKeyWindow,"Nobody has clicked a card")
            try click(first)
            guard first.isKeyWindow else{throw XCTSkip("No window of this process gets the keys here")}
            XCTAssertTrue(first.firstResponder === first,"No control is marked before Tab")
            try click(second)
            XCTAssertTrue(second.isKeyWindow)
            guard !NSApp.isActive else{throw XCTSkip("The process is in front")}
            try escape(second)
            XCTAssertFalse(first.isKeyWindow || second.isKeyWindow,"No other card steps in")
            XCTAssertTrue(second.canBecomeKey)
            XCTAssertTrue(second.isVisible)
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
            func leave(_ responder:NSView) throws {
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
