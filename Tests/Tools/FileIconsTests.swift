import XCTest
import AppKit
@testable import Desk

final class FileIconsTests:XCTestCase {
    private static func dot()->CGImage? {
        CGContext(data:nil,width:4,height:4,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }

    /// The icon service of a Mac can stall. The main thread must stay free.
    @MainActor func testAStalledIconNeverHoldsTheMainThread() async throws {
        let gate=DispatchSemaphore(value:0),key="test."+UUID().uuidString
        let request=Task {await FileIcons.draw(key) {
            XCTAssertFalse(Thread.isMainThread)
            gate.wait()
            return Self.dot()
        }}
        for _ in 0..<20 {await Task.yield()}
        try await Task.sleep(for:.milliseconds(30))
        XCTAssertNil(FileIcons.cached(key))
        gate.signal()
        let image=await request.value
        XCTAssertNotNil(image)
        XCTAssertNotNil(FileIcons.cached(key))
    }

    func testAMissingIconIsNotCached() async {
        let key="test."+UUID().uuidString
        let image=await FileIcons.draw(key) {nil}
        XCTAssertNil(image)
        XCTAssertNil(FileIcons.cached(key))
    }

    func testExamplesShareAnIconByType() {
        XCTAssertEqual(FileIcons.key("/a/Taslak.PDF",byType:true),FileIcons.key("/b/Fatura.pdf",byType:true))
        XCTAssertNotEqual(FileIcons.key("/a/x.pdf",byType:false),FileIcons.key("/b/x.pdf",byType:false))
    }
}
