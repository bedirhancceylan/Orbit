import XCTest
import AppKit
@testable import Desk

final class SourceAttributionTests:XCTestCase {
    func testLinksAreFixedAndExcludedFromExamples() throws {
        let football=try XCTUnwrap(SourceCredit(.football,preview:false))
        let radar=try XCTUnwrap(SourceCredit(.radar,preview:false))
        XCTAssertEqual(football.destinations.map(\.url.absoluteString),
                       ["https://www.openligadb.de/","https://opendatacommons.org/licenses/odbl/1-0/"])
        XCTAssertEqual(radar.destinations.map(\.url.absoluteString),["https://www.rainviewer.com/"])
        XCTAssertEqual(football.destinations.map(\.name),["OpenLigaDB","ODbL 1.0"])
        XCTAssertEqual(radar.destinations.map(\.name),["RainViewer"])
        for kind:Kind in [.football,.radar,.air,.stocks] {
            XCTAssertNil(SourceCredit(kind,preview:true))
        }
        XCTAssertNil(SourceCredit(.weather,preview:false))
        XCTAssertNil(SourceCredit(.stocks,preview:false))
        XCTAssertEqual(football.caption(english:false),"Maç verileri")
        XCTAssertEqual(radar.caption(english:false),"Radar verileri")
        XCTAssertEqual(football.caption(english:true),"Match data from")
        XCTAssertEqual(radar.caption(english:true),"Radar data by")
        XCTAssertEqual(SourceCredit.failure(english:false),"Bağlantı açılamadı.")
        XCTAssertEqual(SourceCredit.failure(english:true),"Couldn’t open the link.")
    }

    @MainActor func testNarrowCreditPreservesOrderedLinksAndOptionalClose() throws {
        for credit:SourceCredit in [.football,.radar] {
            let bar=SourceCreditBar(credit)
            for english in [false,true] {
                for result in [false,true] {
                    var opened=[SourceDestination]()
                    var closed=0
                    bar.update(english:english,hasResult:result,activate:{opened.append($0)},close:{closed+=1})
                    for width:CGFloat in [WidgetSize.square.content.width,224,168] {
                        bar.frame=CGRect(x:0,y:0,width:width,height:bar.height(for:width))
                        bar.layoutSubtreeIfNeeded()
                        let elements=bar.subviews.filter{!$0.isHidden}
                        for (index,element) in elements.enumerated() {
                            XCTAssertTrue(bar.bounds.contains(element.frame))
                            XCTAssertFalse(element.frame.isEmpty)
                            for other in elements.dropFirst(index+1) {
                                XCTAssertFalse(element.frame.intersects(other.frame))
                            }
                        }
                    }
                    let controls=bar.subviews.compactMap{$0 as? SourceCreditControl}.filter{!$0.isHidden}
                    XCTAssertEqual(controls.count,credit.destinations.count+(result ? 1:0))
                    XCTAssertTrue(opened.isEmpty)
                    for (button,destination) in zip(controls,credit.destinations) {
                        XCTAssertEqual(button.accessibilityRole(),.link)
                        XCTAssertEqual(button.accessibilityLabel(),destination.name)
                        XCTAssertEqual(button.accessibilityURL(),destination.url)
                        XCTAssertTrue(button.accessibilityPerformPress())
                    }
                    XCTAssertEqual(opened,credit.destinations)
                    XCTAssertEqual(closed,0)
                    if result {
                        let close=try XCTUnwrap(controls.last)
                        XCTAssertEqual(close.accessibilityRole(),.button)
                        XCTAssertEqual(close.accessibilityLabel(),english ? "Close":"Kapat")
                        XCTAssertTrue(close.accessibilityPerformPress())
                        XCTAssertEqual(closed,1)
                    }
                }
            }
        }
    }

    @MainActor func testReturnMouseAndResponderOrderNeverOpenOnDragOrFocus() throws {
        _=NSApplication.shared
        let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:324,height:22),
                          styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        defer {panel.close()}
        let bar=SourceCreditBar(.football)
        var opened=[SourceDestination]()
        var closed=0
        bar.update(english:true,hasResult:true,activate:{opened.append($0)},close:{closed+=1})
        panel.contentView=bar
        bar.layoutSubtreeIfNeeded()
        let controls=bar.subviews.compactMap{$0 as? SourceCreditControl}
        guard controls.count==3 else {return XCTFail("Two targets and Close expected")}
        let first=controls[0],license=controls[1],close=controls[2]
        func key(_ code:UInt16,_ flags:NSEvent.ModifierFlags=[],repeated:Bool=false)throws->NSEvent {
            let text=code==48 ? "\t":code==53 ? "\u{1b}":"\r"
            return try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,
                timestamp:0,windowNumber:panel.windowNumber,context:nil,characters:text,
                charactersIgnoringModifiers:text,isARepeat:repeated,keyCode:code))
        }
        XCTAssertTrue(panel.makeFirstResponder(first))
        first.keyDown(with:try key(48))
        XCTAssertTrue(panel.firstResponder === license)
        license.keyDown(with:try key(48))
        XCTAssertTrue(panel.firstResponder === close)
        close.keyDown(with:try key(48,.shift))
        XCTAssertTrue(panel.firstResponder === license)
        license.keyDown(with:try key(53))
        XCTAssertTrue(opened.isEmpty)
        license.keyDown(with:try key(36))
        license.keyDown(with:try key(36,repeated:true))
        XCTAssertEqual(opened,[.license])
        let start=first.convert(CGPoint(x:first.bounds.midX,y:first.bounds.midY),to:nil)
        func mouse(_ type:NSEvent.EventType,offset:CGFloat=0)throws->NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with:type,location:CGPoint(x:start.x+offset,y:start.y),
                modifierFlags:[],timestamp:0,windowNumber:panel.windowNumber,context:nil,
                eventNumber:1,clickCount:1,pressure:1))
        }
        first.mouseDown(with:try mouse(.leftMouseDown))
        first.mouseDragged(with:try mouse(.leftMouseDragged,offset:9))
        first.mouseUp(with:try mouse(.leftMouseUp))
        XCTAssertEqual(opened,[.license])
        first.mouseDown(with:try mouse(.leftMouseDown))
        first.mouseUp(with:try mouse(.leftMouseUp))
        XCTAssertEqual(opened,[.license,.league])
        XCTAssertTrue(panel.firstResponder === first)
        XCTAssertEqual(closed,0)
    }

    @MainActor func testWrappedCreditAllowsEntryAndExitFromLeagueField() throws {
        _=NSApplication.shared
        for width:CGFloat in [168,196,324] {
            let panel=NSPanel(contentRect:NSRect(x:0,y:0,width:width,height:90),
                              styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.isReleasedWhenClosed=false
            defer {panel.close()}
            let host=try XCTUnwrap(panel.contentView)
            let field=NSTextField(string:"bl1")
            field.frame=NSRect(x:0,y:60,width:width,height:22)
            host.addSubview(field)
            let bar=SourceCreditBar(.football)
            bar.update(english:true,hasResult:true,activate:{_ in XCTFail("Opened on focus")},close:{XCTFail("Closed on focus")})
            bar.frame=NSRect(x:0,y:0,width:width,height:bar.height(for:width))
            host.addSubview(bar)
            bar.layoutSubtreeIfNeeded()
            panel.recalculateKeyViewLoop()
            let controls=bar.subviews.compactMap{$0 as? SourceCreditControl}
            guard controls.count==3 else {return XCTFail("Missing controls")}
            XCTAssertTrue(field.nextValidKeyView === controls[0])
            XCTAssertTrue(field.previousValidKeyView === controls[2])
            XCTAssertTrue(controls[0].nextValidKeyView === controls[1])
            XCTAssertTrue(controls[1].nextValidKeyView === controls[2])
            XCTAssertTrue(panel.makeFirstResponder(controls[2]))
            bar.update(english:true,hasResult:false,activate:{_ in XCTFail()},close:{XCTFail()})
            XCTAssertTrue(panel.firstResponder === controls[1])
            XCTAssertTrue(controls[2].isHidden)
            XCTAssertFalse(controls[2].accessibilityPerformPress())
        }
    }
}
