import XCTest
import SwiftUI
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
        let request=Task {await FileIcons.draw(key,on:.init()) {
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
        let image=await FileIcons.draw(key,on:.init()) {nil}
        XCTAssertNil(image)
        XCTAssertNil(FileIcons.cached(key))
    }

    func testExamplesShareAnIconByType() {
        XCTAssertEqual(FileIcons.key("/a/Taslak.PDF",byType:true),FileIcons.key("/b/Fatura.pdf",byType:true))
        XCTAssertNotEqual(FileIcons.key("/a/x.pdf",byType:false),FileIcons.key("/b/x.pdf",byType:false))
    }

    /// Without this one silent answer kept every later icon waiting for good.
    func testASilentIconDoesNotHoldTheNextOnes() async {
        let line=FileIcons.Line(patience:0.1),gate=DispatchSemaphore(value:0),key="test."+UUID().uuidString
        let silent=Task {await FileIcons.draw(key,on:line) {gate.wait();return Self.dot()}}
        try? await Task.sleep(for:.milliseconds(20))
        for n in 0..<3 {
            let image=await FileIcons.draw("\(key).\(n)",on:line) {Self.dot()}
            XCTAssertNotNil(image)
        }
        XCTAssertNil(FileIcons.cached(key))
        gate.signal()
        let late=await silent.value
        XCTAssertNotNil(late,"A late answer still counts")
    }

    func testALineIsBusyUntilTheLastAnswer() async {
        let line=FileIcons.Line(patience:0.03),gate=DispatchSemaphore(value:0),key="test."+UUID().uuidString
        XCTAssertFalse(line.busy)
        let slow=Task {await FileIcons.draw(key,on:line) {gate.wait();return Self.dot()}}
        try? await Task.sleep(for:.milliseconds(100))
        // A busy Mac can tell the line late that its patience is over.
        for _ in 0..<1000 where line.moving {try? await Task.sleep(for:.milliseconds(5))}
        XCTAssertTrue(line.busy,"It has stepped aside and is still on its way")
        XCTAssertFalse(line.moving,"Nothing else is due")
        XCTAssertEqual(line.overdue.count,1)
        gate.signal()
        _=await slow.value
        // The line is told right after the answer.
        for _ in 0..<50 where line.busy {try? await Task.sleep(for:.milliseconds(5))}
        XCTAssertFalse(line.busy)
    }

    /// On one Mac a single dead request held up every later picture for five seconds.
    @MainActor func testADeadIconHoldsUpOnePictureOnly() throws {
        let gate=DispatchSemaphore(value:0),size=CGSize(width:20,height:20)
        defer {gate.signal()}
        FileIcons.line.add {gate.wait()}
        _=try CardSheetTests.image(Color.red,size)
        XCTAssertFalse(FileIcons.line.overdue.isEmpty)
        let start=ContinuousClock.now
        for _ in 0..<4 {_=try CardSheetTests.image(Color.red,size)}
        XCTAssertLessThan(ContinuousClock.now-start,.seconds(4))
    }

    /// A dead service costs four threads and not one for every icon.
    func testTheLineRestsWhenNothingAnswers() async {
        let line=FileIcons.Line(patience:0.03),gate=DispatchSemaphore(value:0),lock=NSLock(),key="test."+UUID().uuidString
        nonisolated(unsafe) var asked=0
        let all=(0..<8).map {n in Task {await FileIcons.draw("\(key).\(n)",on:line) {
            lock.withLock {asked += 1}
            gate.wait()
            return Self.dot()
        }}}
        for _ in 0..<500 where lock.withLock({asked})<4 {try? await Task.sleep(for:.milliseconds(10))}
        // Long enough for a fifth one, which must not come.
        try? await Task.sleep(for:.milliseconds(200))
        XCTAssertEqual(lock.withLock {asked},4)
        for _ in all {gate.signal()}
        for one in all {let image=await one.value;XCTAssertNotNil(image)}
        XCTAssertEqual(lock.withLock {asked},8)
    }
}
