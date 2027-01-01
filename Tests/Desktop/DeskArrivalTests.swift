import AppKit
import QuartzCore
import XCTest
@testable import Desk

final class DeskArrivalTests: XCTestCase {
    func testTheWaveBeginsAtTheTopLeftOfEveryDisplay() {
        let first = CGRect(x: 0, y: 0, width: 1600, height: 1000), second = CGRect(x: -1200, y: 200, width: 1200, height: 800)
        func card(_ x: CGFloat, _ top: CGFloat, on display: CGRect) -> (frame: CGRect, display: CGRect) {
            (CGRect(x: display.minX + x, y: display.maxY - top - 168, width: 320, height: 168), display)
        }
        let cards = [card(344, 192, on: first), card(12, 12, on: first), card(12, 192, on: first), card(344, 12, on: first), card(20, 20, on: second)]
        XCTAssertEqual(DeskArrival.order(cards), [1, 4, 2, 3, 0])
        XCTAssertEqual(DeskArrival.order([]), [])
        // The places of two cards that are equally far do not change from start to start.
        XCTAssertEqual(DeskArrival.order([cards[1], cards[1]]), [0, 1])
    }

    /// Whatever ends the motion, the card that stays is opaque and has its full size.
    @MainActor func testACardIsNeverTransparentItself() throws {
        let size = CGSize(width: 320, height: 168), small = DeskArrival.scale(size)
        for anchor in [CGPoint.zero, CGPoint(x: 0.5, y: 0.5)] {
            for place in 0..<10 {
                let layer = CALayer()
                layer.anchorPoint = anchor
                layer.bounds = CGRect(origin: .zero, size: size)
                DeskArrival.rise(layer, size, from: small, after: CardLook.wave(place, of: 10))
                XCTAssertEqual(layer.opacity, 1)
                XCTAssertTrue(CATransform3DIsIdentity(layer.transform))
                let motion = try XCTUnwrap(layer.animation(forKey: DeskArrival.key) as? CAAnimationGroup)
                XCTAssertTrue(motion.isRemovedOnCompletion)
                XCTAssertEqual(motion.repeatCount, 0)
                XCTAssertLessThan(motion.duration, 0.45, "The whole wave")
                let parts = try XCTUnwrap(motion.animations as? [CABasicAnimation])
                XCTAssertEqual(parts.map(\.keyPath), ["opacity", "transform"])
                for part in parts {
                    XCTAssertEqual(part.fillMode, .backwards)
                    XCTAssertEqual(part.beginTime + part.duration, motion.duration, accuracy: 1e-9)
                }
                // It grows by six points on its long sides and keeps its middle.
                let start = try XCTUnwrap(parts[1].fromValue as? NSValue).caTransform3DValue, flat = CATransform3DGetAffineTransform(start)
                func seen(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - anchor.x) * size.width, y: (y - anchor.y) * size.height).applying(flat) }
                XCTAssertEqual(seen(0.5, 0.5).x, (0.5 - anchor.x) * size.width, accuracy: 1e-6)
                XCTAssertEqual(seen(0.5, 0.5).y, (0.5 - anchor.y) * size.height, accuracy: 1e-6)
                XCTAssertEqual(seen(0, 0).x, -anchor.x * size.width + DeskArrival.way, accuracy: 1e-6)
            }
        }
        XCTAssertEqual(DeskArrival.scale(CGSize(width: 40, height: 40)), 0.9)
    }

    /// Less motion, a hidden desktop and cards that are not there get none.
    @MainActor func testOnlyCardsInSightArrive() {
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let panel = DeskPanel(Tile(Record(kind: .stopwatch)), desk: desk, show: false)
        defer { panel.dispose() }
        for reduced in [false, true] {
            DeskArrival.play([panel], reduced: reduced)
            XCTAssertTrue(panel.arriving.allSatisfy { $0.layer?.animation(forKey: DeskArrival.key) == nil })
        }
        XCTAssertEqual(panel.alphaValue, 1)
    }
}
