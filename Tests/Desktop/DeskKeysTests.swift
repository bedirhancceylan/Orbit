import XCTest
@testable import Desk

final class DeskKeysTests:XCTestCase {
    func testAHeldKeyPressesOneButtonOnce() {
        for code in [UInt16(49),36,76] {
            XCTAssertTrue(DeskKeys.ignores(repeated:true,code:code,typing:false))
            XCTAssertFalse(DeskKeys.ignores(repeated:false,code:code,typing:false),"A press of its own always works")
            XCTAssertFalse(DeskKeys.ignores(repeated:true,code:code,typing:true),"Spaces and lines in a text")
        }
        // Tab, the arrows and Delete go on for as long as they are held.
        for code in [UInt16(48),51,123,124,125,126] {XCTAssertFalse(DeskKeys.ignores(repeated:true,code:code,typing:false))}
    }
}
