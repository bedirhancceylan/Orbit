import SwiftUI
import XCTest
@testable import Desk

/// The tool cards keep one distance to their edge, measured to the plates and the letters that are seen.
final class WorkLookTests: XCTestCase {
    /// The darkest plate lies just above the ground, so the limit is lower than the one for letters.
    @MainActor private func check<V: View>(_ face: V, _ name: String, _ size: WidgetSize, file: StaticString = #filePath, line: UInt = #line) throws {
        let room = size.content, whole = size.size
        let card = face.frame(width: room.width, height: room.height).padding(WidgetSize.inset)
            .environment(\.cardExample, true).environment(\.workWide, size == .wide).environment(\.colorScheme, .dark)
        let ink = try CardInk.bounds(card, whole, over: 0.09)
        for (side, value) in [("left", ink.minX), ("top", ink.minY), ("right", whole.width - ink.maxX), ("bottom", whole.height - ink.maxY)] {
            XCTAssertEqual(value, CardLook.inset, accuracy: 1.5, "\(name) \(side)", file: file, line: line)
        }
    }
    @MainActor private func inBothLanguages(_ body: (String) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try body(english ? "in English" : "in Turkish")
        }
    }

    @MainActor func testTheCalculatorKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages { try check(WorkCalculator(example: true), "calculator " + $0, .square) }
    }
    @MainActor func testTheConverterKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages { try check(WorkConverter(tile: Tile(Record(kind: .convert), preview: true)), "converter " + $0, .square) }
    }
    @MainActor func testThePasswordKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages { try check(WorkSecret(example: true), "password " + $0, .wide) }
    }
    @MainActor func testThePhotosKeepTheirDistanceToTheEdge() throws {
        try inBothLanguages { try check(WorkPhotos(tile: Tile(Record(kind: .photos), preview: true, example: true)), "photos " + $0, .square) }
    }
    @MainActor func testTheImageToolsKeepTheirDistanceToTheEdge() throws {
        try inBothLanguages { try check(WorkImages(example: true), "image tools " + $0, .square) }
    }
}
