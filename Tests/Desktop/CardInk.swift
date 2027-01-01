import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// Where the ink of a card begins and ends. Letters and shapes are measured and not their frames.
enum CardInk {
    /// Twice the pixels, so an edge is known to half a point.
    @MainActor static func bounds<V: View>(_ view: V, _ size: CGSize = WidgetSize.wide.size, over limit: CGFloat = 0.22) throws -> CGRect {
        let picture = try CardSheetTests.image(view.background(InkColor.hex(CardLook.ground)), size, scale: 2, settle: 0.3)
        var box = CGRect.null
        for y in 0..<picture.pixelsHigh {
            for x in 0..<picture.pixelsWide {
                guard let pixel = picture.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      max(pixel.redComponent, pixel.greenComponent, pixel.blueComponent) > limit else { continue }
                box = box.union(CGRect(x: Double(x) / 2, y: Double(y) / 2, width: 0.5, height: 0.5))
            }
        }
        return box
    }
    /// All four sides keep the inset of every card. A letter or a round shape may miss it by a point.
    @MainActor static func check<V: View>(_ view: V, _ name: String, _ size: CGSize = WidgetSize.wide.size, within reach: CGFloat = 1.5,
                                          file: StaticString = #filePath, line: UInt = #line) throws {
        let ink = try bounds(view, size), inset = CardLook.inset
        for (side, value) in [("left", ink.minX), ("top", ink.minY), ("right", size.width - ink.maxX), ("bottom", size.height - ink.maxY)] {
            XCTAssertEqual(value, inset, accuracy: reach, "\(name) \(side)", file: file, line: line)
        }
    }
}
