import AppKit
import SwiftUI
import XCTest
@testable import Desk

final class CurrencyPreviewTests:XCTestCase {
    @MainActor func testPlacementPreviewHasNoEditableAmount() throws {
        _=NSApplication.shared
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish,
                                                region:Locale(identifier:english ? "en_US":"tr_TR"))
            let tile=Tile(Record(kind:.currencies,locked:false,finish:english ? .pearl:.dusk,scale:1),preview:true)
            let options=tile.options
            let frame=CGRect(origin:.zero,size:tile.size)
            let window=NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            window.isReleasedWhenClosed=false
            window.alphaValue=0
            window.ignoresMouseEvents=true
            defer {window.contentView=nil;window.close()}
            let view=LegacyFace(tile:tile,demo:true).inside
                .frame(width:frame.width-28,height:frame.height-28).padding(14)
                .environment(\.locale,OrbitFormat.current.locale)
            let host=NSHostingView(rootView:view)
            host.sizingOptions=[]
            host.frame=frame
            window.contentView=host
            host.layoutSubtreeIfNeeded()
            func hasInput(_ view:NSView)->Bool {
                if let field=view as? NSTextField,field.isEditable {return true}
                return view.subviews.contains{hasInput($0)}
            }
            XCTAssertFalse(hasInput(host))
            XCTAssertFalse(window.isVisible)
            XCTAssertEqual(tile.options,options)
            let sample=try XCTUnwrap(SourceExamples.reading(.currencies))
            let result=try XCTUnwrap(sample.converted(FinanceExamples.amount,from:"EUR",to:"USD"))
            XCTAssertEqual(OrbitFormat.current.number(FinanceExamples.amount,digits:2),english ? "2.50":"2,50")
            XCTAssertEqual(OrbitFormat.current.number(result,digits:2),english ? "2.85":"2,85")
        }
    }
}
