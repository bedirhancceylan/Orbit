import SwiftUI
import XCTest
@testable import Desk

/// What the tool cards share: type, controls and the way in which their parts arrive.
final class WorkPartsTests: XCTestCase {
    /// Cards ask for many sizes and weights. Only a title stays semibold, and nothing is heavier.
    func testTheWeightFollowsTheSize() {
        for size: CGFloat in [20, 28, 34, 40, 56] {
            for wanted: Font.Weight in [.medium, .semibold, .bold, .heavy, .black] { XCTAssertEqual(CardLook.weight(wanted, at: size), .medium, "\(size)") }
        }
        for size: CGFloat in [15, 17, 19] { XCTAssertEqual(CardLook.weight(.bold, at: size), .semibold, "\(size)") }
        for size: CGFloat in [11, 12, 13, 14] { XCTAssertEqual(CardLook.weight(.semibold, at: size), .medium, "\(size)") }
        XCTAssertEqual(CardLook.weight(.medium, at: 15), .medium)
        XCTAssertEqual(CardLook.weight(.medium, at: 13), .medium)
        XCTAssertEqual(CardLook.weight(.medium, at: 12), .regular)
        XCTAssertEqual(CardLook.weight(.regular, at: 14), .regular)
    }

    func testACornerFollowsTheHeightOfItsControl() {
        let corners: [(height: CGFloat, radius: CGFloat)] = [(36, 12), (32, 11), (30, 10), (28, 9), (24, 8)]
        for corner in corners { XCTAssertEqual(CardLook.corner(corner.height).cornerSize.width, corner.radius, "\(corner.height)") }
    }

    /// An example never stands half arrived in the catalogue.
    @MainActor func testAPictureShowsTheRowsInTheirPlaces() throws {
        struct Entry: Identifiable { let id: Int }
        let rows = WorkRows(items: (0..<4).map { Entry(id: $0) }, height: 30, visible: 4) { _ in Rectangle().fill(.white).frame(height: 30) }
            .frame(width: 288, height: 120)
        let ink = try CardMotionTests.ink(rows.background(InkColor.hex(CardLook.ground)), CGSize(width: 288, height: 120))
        XCTAssertEqual(ink.minY, 0, accuracy: 0.5)
        XCTAssertEqual(ink.maxY, 120, accuracy: 0.5)
    }
}
