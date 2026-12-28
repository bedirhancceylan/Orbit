import CoreGraphics
import XCTest
@testable import Desk

final class FreePlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 600, height: 400)
    private let size = CGSize(width: 100, height: 50)

    func testShiftByMinimumDistanceOnEitherAxisWithDefaultGap() {
        let icon = CGRect(x: 200, y: 180, width: 64, height: 94)
        let map = FreePlacement(in: screen, size: size, avoiding: [icon])
        XCTAssertEqual(map.nearest(to: .init(x: 122, y: 180)), .init(x: 94, y: 180))
        XCTAssertEqual(map.nearest(to: .init(x: 254, y: 190)), .init(x: 270, y: 190))
        XCTAssertEqual(map.nearest(to: .init(x: 150, y: 130)), .init(x: 150, y: 124))
        XCTAssertEqual(map.nearest(to: .init(x: 150, y: 256)), .init(x: 150, y: 280))
        XCTAssertEqual(map.nearest(to: .init(x: 94, y: 180)), .init(x: 94, y: 180))
        XCTAssertEqual(map.nearest(to: .init(x: 25, y: 35)), .init(x: 25, y: 35))
    }

    func testNearestCanBeAnIntersectionOfDifferentObstacles() {
        let boxes = [CGRect(x: 250, y: 0, width: 10, height: 400),
                     CGRect(x: 0, y: 150, width: 600, height: 10)]
        let target = CGPoint(x: 165, y: 145)
        for order in [boxes, boxes.reversed() + boxes] {
            let map = FreePlacement(in: screen, size: size, avoiding: order, padding: 0)
            XCTAssertEqual(map.nearest(to: target), CGPoint(x: 150, y: 160))
        }
    }

    func testSinglePixelCorridorAndStableTies() {
        let edges = [CGRect(x: 0, y: 0, width: 200, height: 400),
                     CGRect(x: 300, y: 0, width: 300, height: 400)]
        let exact = FreePlacement(in: screen, size: size, avoiding: edges, padding: 0)
        XCTAssertEqual(exact.nearest(to: .init(x: 10, y: 500)), .init(x: 200, y: 350))
        XCTAssertNil(FreePlacement(in: screen, size: size, avoiding: edges).nearest(to: .zero))
        let middle = CGRect(x: 200, y: 0, width: 100, height: 400)
        let tied = FreePlacement(in: screen, size: size, avoiding: [middle], padding: 0)
        XCTAssertEqual(tied.nearest(to: .init(x: 200, y: 50)), .init(x: 100, y: 50))
    }

    func testNegativeRetinaScreenFractionalIconAndVisibleEdges() {
        let usable = CGRect(x: -1100.2, y: -390.6, width: 900, height: 600)
        let icon = CGRect(x: -800.7, y: -275.5, width: 95, height: 95)
        let map = FreePlacement(in: usable, size: size, avoiding: [icon], padding: 0, density: 2)
        XCTAssertEqual(map.nearest(to: .init(x: -1300, y: -500)), .init(x: -1100, y: -390.5))
        XCTAssertEqual(map.nearest(to: .init(x: 0, y: 500)), .init(x: -300.5, y: 159))
        XCTAssertEqual(map.nearest(to: .init(x: -890.5, y: -243.2)), .init(x: -901, y: -243))
        XCTAssertEqual(map.nearest(to: .init(x: -725, y: -243.3)), .init(x: -705.5, y: -243.5))
    }

    func testNoSpaceAndInvalidRequests() {
        XCTAssertNil(FreePlacement(in: screen, size: size, avoiding: [screen]).nearest(to: .zero))
        XCTAssertNil(FreePlacement(in: screen, size: .zero, avoiding: []).nearest(to: .zero))
        XCTAssertNil(FreePlacement(in: screen, size: .init(width: 601, height: 50), avoiding: []).nearest(to: .zero))
        let nonfinite = CGRect(x: CGFloat.nan, y: 50, width: 20, height: 35)
        let fitting = FreePlacement(in: screen, size: screen.size, avoiding: [.null, .zero, nonfinite])
        XCTAssertEqual(fitting.nearest(to: .init(x: 500, y: 40)), .zero)
        XCTAssertNil(fitting.nearest(to: .init(x: CGFloat.nan, y: 0)))
    }

    func testGroupGapsRemainFreeAndOuterExtentStaysOnDisplay() {
        let parts = [CGRect(x: 0, y: 0, width: 100, height: 50),
                     CGRect(x: 200, y: 0, width: 100, height: 50)]
        let extent = CGSize(width: 300, height: 50)
        let icon = CGRect(x: 206, y: 100, width: 88, height: 50)
        let map = FreePlacement(in: screen, size: extent, avoiding: [icon], members: parts)
        // Exactly 6 pt between the icon and both widgets. Both sides of the
        // corridor must lead to the same origin without changing the group.
        for x in [80, 100, 120] {
            XCTAssertEqual(map.nearest(to: .init(x: x, y: 100)), .init(x: 100, y: 100))
        }
        XCTAssertEqual(map.nearest(to: .init(x: 590, y: 390)), .init(x: 300, y: 350))
        XCTAssertNil(FreePlacement(in: screen, size: extent, avoiding: [screen], members: parts).nearest(to: .zero))
        XCTAssertNil(FreePlacement(in: screen, size: size, avoiding: [], members: parts).nearest(to: .zero))
    }

    func testGroupRespectsVerticalOffsetsOnRetinaDisplay() {
        let parts = [CGRect(x: 0, y: 0, width: 75, height: 60),
                     CGRect(x: 100.5, y: 120.5, width: 50, height: 50)]
        let icon = CGRect(x: 205, y: 250, width: 35, height: 70)
        let map = FreePlacement(in: screen, size: CGSize(width: 150.5, height: 170.5),
                                avoiding: [icon], padding: 0, density: 2, members: parts)
        XCTAssertEqual(map.nearest(to: .init(x: 100, y: 85)), .init(x: 100, y: 79.5))
        XCTAssertEqual(map.nearest(to: .init(x: 60, y: 120)), .init(x: 54.5, y: 120))
    }

    /// Exhaustive pixel oracle on small seeded layouts. Compare distance so
    /// that multiple equally good positions are permitted.
    func testNearestAgainstAllPixelsOnOverlappingLayouts() throws {
        var seed: UInt64 = 716
        func random(_ n: Int) -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1
            return CGFloat((seed >> 32) % UInt64(n))
        }
        let area = CGRect(x: -13, y: -4, width: 15, height: 13)
        for index in 0..<160 {
            let scale = index.isMultiple(of: 2) ? 2 : 1
            let d = CGFloat(scale)
            let widget = CGSize(width: 1 + random(10) / 2, height: 1 + random(9) / 2)
            let gap = random(4) / 4
            var blocked = [CGRect]()
            for _ in 0..<(index % 9) {
                blocked.append(CGRect(x: -16 + random(72) / 4, y: -7 + random(68) / 4,
                                      width: 1 + random(14) / 2, height: 1 + random(14) / 2))
            }
            let members: [CGRect] = index < 80 ? [] : [
                CGRect(x: 0, y: 0, width: widget.width / 2, height: widget.height / 2),
                CGRect(x: widget.width / 2, y: widget.height / 2, width: widget.width / 2, height: widget.height / 2)
            ]
            let map = FreePlacement(in: area, size: widget, avoiding: blocked, padding: gap, density: d, members: members)
            let padded = blocked.map { $0.insetBy(dx: -gap, dy: -gap) }
            var allowed = [CGPoint]()
            for x in (-13 * scale)...(2 * scale) {
                for y in (-4 * scale)...(9 * scale) {
                    let point = CGPoint(x: CGFloat(x) / d, y: CGFloat(y) / d)
                    let frame = CGRect(origin: point, size: widget)
                    let parts = members.isEmpty ? [frame] : members.map { $0.offsetBy(dx: point.x, dy: point.y) }
                    if area.contains(frame), !parts.contains(where: { part in
                        padded.contains(where: { !part.intersection($0).isEmpty })
                    }) {
                        allowed.append(point)
                    }
                }
            }
            for _ in 0..<8 {
                let cursor = CGPoint(x: -16 + random(80) / 4, y: -7 + random(76) / 4)
                func cost(_ p: CGPoint) -> CGFloat {
                    let dx = p.x - cursor.x, dy = p.y - cursor.y
                    return dx * dx + dy * dy
                }
                let nearest = map.nearest(to: cursor)
                if allowed.isEmpty {
                    XCTAssertNil(nearest)
                } else {
                    let result = try XCTUnwrap(nearest)
                    XCTAssertTrue(allowed.contains(result))
                    XCTAssertEqual(cost(result), allowed.map(cost).min())
                }
            }
        }
    }
}
