import Foundation
import XCTest

/// Two pictures of one size, four bytes for each pixel. The loops are plain, because the
/// tests run without an optimizer and compare hundreds of pictures.
struct PictureDifference {
    /// From here on a pixel looks different. The sheets of both languages, saved as JPEG,
    /// stayed below 22 wherever two pictures showed the same.
    static let visible = 24
    /// Strokes of an icon and letters of a word with less than three pixels between them are one thing.
    static let reach = 3
    /// The side of the squares whose average colour is compared.
    static let cell = 16

    private(set) var changed = 0.0, mean = 0.0, painted = 0.0
    /// How many different pixels the largest connected thing has, and where it lies.
    private(set) var region = 0, box = CGRect.zero
    /// The largest change of the average colour of a square, in steps of 255. Finds what is large but faint.
    private(set) var faint = 0.0

    /// Measured on the sheets of all 116 cards in two languages: where both pictures showed the same
    /// moment no pixel looked different, and no square changed by more than 1.3 steps, which is the
    /// rounding of the JPEG. A lost full stop, a button of 32 points, a label that is a little too
    /// dark and a faint plate all lie above these limits.
    var same: Bool { region <= 8 && faint < 2 && changed < 0.0005 && mean < 0.002 }
    var words: String {
        String(format: "changed %.5f mean %.5f region %d at %.0f,%.0f %.0fx%.0f faint %.2f painted %.3f", changed, mean, region,
               box.minX, box.minY, box.width, box.height, faint, painted)
    }

    init(_ first: UnsafePointer<UInt8>, _ second: UnsafePointer<UInt8>, wide: Int, high: Int, firstRow: Int, secondRow: Int) {
        let columns = (wide + Self.cell - 1) / Self.cell, rows = (high + Self.cell - 1) / Self.cell
        var sums = [Int](repeating: 0, count: columns * rows * 4), moved = [Int](), total = 0, ink = 0, y = 0
        while y < high {
            let a = first + y * firstRow, b = second + y * secondRow, same = memcmp(a, b, wide * 4) == 0
            var x = 0
            while x < wide {
                let i = x * 4
                if a[i] > 48 || a[i + 1] > 48 || a[i + 2] > 48 { ink += 1 }
                if !same {
                    let square = (y / Self.cell * columns + x / Self.cell) * 4
                    var top = 0, k = 0
                    while k < 4 {
                        let d = Int(a[i + k]) - Int(b[i + k])
                        sums[square + k] += d
                        if d > top { top = d } else if -d > top { top = -d }
                        k += 1
                    }
                    total += top
                    if top > Self.visible { moved.append(y * wide + x) }
                }
                x += 1
            }
            y += 1
        }
        let count = Double(max(1, wide * high))
        changed = Double(moved.count) / count
        mean = Double(total) / count / 255
        painted = Double(ink) / count
        for row in 0..<rows {
            for column in 0..<columns {
                let area = Double(min(Self.cell, wide - column * Self.cell) * min(Self.cell, high - row * Self.cell))
                for k in 0..<4 { faint = max(faint, abs(Double(sums[(row * columns + column) * 4 + k])) / area) }
            }
        }
        var left = Set(moved)
        while let start = left.popFirst() {
            var open = [start], size = 0, x0 = wide, y0 = high, x1 = 0, y1 = 0
            while let at = open.popLast() {
                let x = at % wide, y = at / wide
                size += 1
                x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y)
                for v in max(0, y - Self.reach)...min(high - 1, y + Self.reach) {
                    for u in max(0, x - Self.reach)...min(wide - 1, x + Self.reach) where left.remove(v * wide + u) != nil { open.append(v * wide + u) }
                }
            }
            if size > region { region = size; box = CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1) }
        }
    }
}

/// The limits against losses a person would see, on a plain dark card.
final class PictureDifferenceTests: XCTestCase {
    private let wide = 320, high = 320
    private func card(_ draw: (inout [UInt8]) -> Void = { _ in }) -> [UInt8] {
        var picture = [UInt8](repeating: 255, count: wide * high * 4)
        for i in 0..<wide * high { picture[i * 4] = 9; picture[i * 4 + 1] = 11; picture[i * 4 + 2] = 16 }
        draw(&picture)
        return picture
    }
    private func disc(_ picture: inout [UInt8], _ x: Int, _ y: Int, _ radius: Double, _ color: (UInt8, UInt8, UInt8)) {
        for v in 0..<high {
            for u in 0..<wide where hypot(Double(u - x), Double(v - y)) <= radius {
                picture[(v * wide + u) * 4] = color.0; picture[(v * wide + u) * 4 + 1] = color.1; picture[(v * wide + u) * 4 + 2] = color.2
            }
        }
    }
    private func compare(_ a: [UInt8], _ b: [UInt8]) -> PictureDifference {
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                PictureDifference(a.baseAddress!, b.baseAddress!, wide: wide, high: high, firstRow: wide * 4, secondRow: wide * 4)
            }
        }
    }

    func testALostButtonIsFoundThatLessThanOnePercentWouldHide() {
        let button = compare(card { disc(&$0, 270, 40, 16, (32, 35, 42)) }, card())
        XCTAssertLessThan(button.changed, 0.01)
        XCTAssertLessThan(button.mean, 0.006)
        XCTAssertGreaterThan(button.region, 600)
        XCTAssertFalse(button.same)
        XCTAssertEqual(button.box, CGRect(x: 254, y: 24, width: 33, height: 33))
    }
    func testAFullStopADimLabelAndAFaintPlateAreFound() {
        XCTAssertFalse(compare(card { disc(&$0, 100, 100, 1.5, (255, 255, 255)) }, card()).same, "A full stop")
        // The label of a field that was a little darker on the desktop than in the catalog.
        XCTAssertFalse(compare(card { disc(&$0, 100, 100, 3, (255, 255, 255)) }, card { disc(&$0, 100, 100, 3, (219, 219, 219)) }).same, "A dim label")
        let plate = compare(card { disc(&$0, 100, 100, 14, (14, 16, 21)) }, card())
        XCTAssertEqual(plate.changed, 0, "No single pixel of it looks different")
        XCTAssertFalse(plate.same, "A faint plate")
    }
    func testTheSamePictureAndSoftNoisePass() {
        let equal = compare(card(), card())
        XCTAssertTrue(equal.same)
        XCTAssertEqual(equal.region, 0)
        let noisy = card { picture in for i in stride(from: 0, to: picture.count, by: 52) { picture[i] &+= i % 104 == 0 ? 12 : 0 } }
        XCTAssertTrue(compare(noisy, card()).same)
    }
}
