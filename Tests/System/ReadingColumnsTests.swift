import XCTest
@testable import Desk

final class ReadingColumnsTests: XCTestCase {
    /// One width, one gap and no edge inside of a pixel, for every Mac, display and size of a card.
    func testColumnsStandOnWholePixels() {
        for count in 2...32 {
            for density in [1.0, 2] {
                for zoom in Metrics.scales + [0.68] {
                    for (width, left) in [(152.0, 149.0), (148, 158), (221, 0)] {
                        let scale = density * zoom, name = "\(count) cores in \(width) at \(density) and \(zoom)"
                        let near = CGPoint(x: left * scale, y: 20 * scale), far = CGPoint(x: (left + width) * scale, y: 68 * scale)
                        // The same room in a window that counts from its foot.
                        for (near, far) in [(near, far), (CGPoint(x: near.x, y: far.y), CGPoint(x: far.x, y: near.y))] {
                            let columns = ReadingColumns(count, in: CGSize(width: width, height: 48), from: near, to: far)
                            func whole(_ points: CGFloat, from start: CGFloat = 0) -> Int {
                                let pixels = start + points * scale
                                XCTAssertEqual(pixels, pixels.rounded(), accuracy: 0.001, name)
                                return Int(pixels.rounded())
                            }
                            let first = whole(columns.first, from: near.x), column = whole(columns.width), step = whole(columns.step), gap = step - column
                            XCTAssertGreaterThanOrEqual(column, gap, name)
                            XCTAssertGreaterThanOrEqual(gap, 1, name)
                            XCTAssertLessThan(Double(first) - near.x, 1, name)
                            let end = Double(first + count * step - gap)
                            XCTAssertLessThanOrEqual(end, far.x + 0.02, name)
                            // Less than one pixel for each column stays free, next to the gap that was always there.
                            XCTAssertGreaterThan(end, far.x - Double(count + gap + 2), name)
                            let up = near.y > far.y, top = whole(up ? -columns.top : columns.top, from: near.y), height = whole(columns.height)
                            XCTAssertGreaterThanOrEqual(Double(height), 48 * scale - 2, name)
                            XCTAssertLessThan(abs(Double(top) - near.y), 1, name)
                            for share in [0, 0.013, 0.5, 1] { XCTAssertLessThanOrEqual(whole(columns.length(share)), height, name) }
                            XCTAssertEqual(columns.length(1), columns.height, accuracy: 1e-9, name)
                        }
                    }
                }
            }
        }
    }

    func testEightCoresKeepTheirPlaces() {
        // The card of a Retina Mac. A step was 19 points there and a column 14.82.
        let columns = ReadingColumns(8, in: CGSize(width: 152, height: 72), from: .zero, to: CGPoint(x: 304, y: 144))
        XCTAssertEqual([columns.first, columns.width, columns.step, columns.height], [0, 15, 19, 72])
        XCTAssertEqual(columns.length(0.43), 31, accuracy: 1e-9)
    }
}
