import XCTest
@testable import Desk

/// Geometry only. No window is moved.
final class CardAlignmentTests: XCTestCase {
    private let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    private let wide = CGSize(width: 320, height: 168), square = CGSize(width: 320, height: 320)
    private func card(_ x: CGFloat, _ y: CGFloat, _ size: CGSize? = nil) -> CGRect { .init(origin: .init(x: x, y: y), size: size ?? wide) }
    private func align(_ frame: CGRect, _ cards: [CGRect]) -> CardAlignment.Result { CardAlignment(cards: cards, area: area).align(frame) }

    func testACardTakesTheEdgeAndTheUsualDistanceOfItsNeighbour() {
        let fixed = card(400, 500)
        // Below it, a few points off to the side.
        let below = align(card(406, 500 - 12 - 168 - 7), [fixed])
        XCTAssertEqual(below.origin, CGPoint(x: 400, y: 320))
        XCTAssertEqual(below.guides.map(\.kind).sorted { "\($0)" < "\($1)" }, [.distance, .edge])
        // Beside it, on the same line.
        let beside = align(card(400 + 320 + 12 + 5, 494), [fixed])
        XCTAssertEqual(beside.origin, CGPoint(x: 732, y: 500))
        let left = align(card(400 - 320 - 12 - 8, 507), [fixed])
        XCTAssertEqual(left.origin, CGPoint(x: 68, y: 500))
    }

    /// Limits and Nova, processor and network, battery and programs, sound and speed: two
    /// columns of four, each dropped a few points beside its place.
    @MainActor func testTwoColumnsOfEightDifferentCardsHaveStraightEdges() {
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let entries: [CatalogEntry] = [.ink(.limits), .ink(.gap), .panel(.cpu), .ink(.network), .tool(.battery), .tool(.activity), .tool(.audio), .tool(.speedTest)]
        let slips: [CGPoint] = [.zero, .init(x: 5, y: -4), .init(x: -6, y: 3), .init(x: 4, y: 7), .init(x: 8, y: -5), .init(x: -3, y: 6), .init(x: -8, y: 8), .init(x: 7, y: -7)]
        for scale in Metrics.scales where scale <= 1 {
            var placed: [CGRect] = []
            for (n, entry) in entries.enumerated() {
                let tile = entry.draft(in: desk)
                tile.scale = scale
                XCTAssertEqual(tile.size, WidgetSize.wide.size, entry.dragKey)
                let size = tile.scaled, goal = CGPoint(x: 200 + CGFloat(n % 2) * (size.width + 12), y: 800 - CGFloat(n / 2) * (size.height + 12))
                placed.append(CGRect(origin: align(CGRect(origin: .init(x: goal.x + slips[n].x, y: goal.y + slips[n].y), size: size), placed).origin, size: size))
                XCTAssertEqual(placed[n].minX, goal.x, accuracy: 0.001, "\(entry.dragKey) \(scale)")
                XCTAssertEqual(placed[n].minY, goal.y, accuracy: 0.001, "\(entry.dragKey) \(scale)")
            }
            XCTAssertEqual(Set(placed.map(\.minX)).count, 2)
            XCTAssertEqual(Set(placed.map(\.maxX)).count, 2)
        }
    }

    func testAnythingFartherAwayStaysExactlyWhereItIs() {
        let fixed = card(400, 500)
        for origin in [CGPoint(x: 410, y: 200), .init(x: 390, y: 200), .init(x: 900, y: 700)] {
            let result = align(CGRect(origin: origin, size: wide), [fixed])
            XCTAssertEqual(result.origin, origin)
            XCTAssertTrue(result.guides.isEmpty)
        }
        XCTAssertEqual(align(card(300, 300), []).origin, CGPoint(x: 300, y: 300))
        XCTAssertEqual(CardAlignment(cards: [fixed], area: .zero).align(card(403, 500)).origin, CGPoint(x: 403, y: 500))
    }

    func testASquareCardMeetsTheTopOrTheBottomOfWideOnes() {
        let top = card(100, 700), bottom = card(100, 700 - 12 - 168)
        let upper = align(card(100 + 320 + 14, 700 + 168 - 320 + 6, square), [top, bottom])
        XCTAssertEqual(upper.origin, CGPoint(x: 432, y: 548))
        let lower = align(card(100 + 320 + 14, bottom.minY - 5, square), [top, bottom])
        XCTAssertEqual(lower.origin, CGPoint(x: 432, y: bottom.minY))
    }

    func testAThirdCardKeepsTheDistanceOfTheOtherTwo() {
        let first = card(100, 400), second = card(100 + 320 + 30, 400)
        let third = align(card(second.maxX + 30 + 6, 403), [first, second])
        XCTAssertEqual(third.origin, CGPoint(x: second.maxX + 30, y: 400))
        XCTAssertTrue(third.guides.contains { $0.kind == .distance && $0.to.x - $0.from.x == 30 })
        // The usual distance is still there when it is closer.
        XCTAssertEqual(align(card(second.maxX + 14, 403), [first, second]).origin.x, second.maxX + 12)
    }

    func testTheEdgeOfTheScreenKeepsTheSameDistance() {
        XCTAssertEqual(align(card(7, 500), []).origin, CGPoint(x: 12, y: 500))
        XCTAssertEqual(align(card(1600 - 320 - 5, 1000 - 168 - 20), []).origin, CGPoint(x: 1268, y: 820))
        let shifted = CardAlignment(cards: [], area: CGRect(x: -1600, y: 40, width: 1600, height: 900)).align(card(-1593, 45))
        XCTAssertEqual(shifted.origin, CGPoint(x: -1588, y: 52))
    }

    /// A line that follows the card is not a new one, so it is drawn once and the trackpad ticks once.
    func testALineStaysTheSameWhileTheCardSlidesAlongIt() throws {
        let fixed = card(400, 500)
        func edge(_ y: CGFloat) throws -> CardAlignment.Guide { try XCTUnwrap(align(card(404, y), [fixed]).guides.first { $0.kind == .edge }) }
        let first = try edge(260), later = try edge(200)
        XCTAssertNotEqual(first, later)
        XCTAssertTrue(later.continues(first))
        XCTAssertFalse(try XCTUnwrap(align(card(404 - 40, 200, square), [card(364, 600)]).guides.first).continues(first))
        func space(_ y: CGFloat) throws -> CardAlignment.Guide { try XCTUnwrap(align(card(735, y), [fixed]).guides.first { $0.kind == .distance }) }
        let near = try space(440), nearer = try space(460)
        XCTAssertNotEqual(near, nearer)
        XCTAssertTrue(nearer.continues(near))
        XCTAssertFalse(nearer.continues(first))
    }

    func testAligningTwiceChangesNothing() {
        struct Fixed: RandomNumberGenerator {
            var state: UInt64 = 42
            mutating func next() -> UInt64 {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return state
            }
        }
        var generator = Fixed()
        for _ in 0..<2000 {
            let cards = (0..<5).map { _ in card(CGFloat(Int.random(in: 0...1280, using: &generator)), CGFloat(Int.random(in: 0...680, using: &generator)), Bool.random(using: &generator) ? wide : square) }
            let start = card(CGFloat(Int.random(in: 0...1280, using: &generator)), CGFloat(Int.random(in: 0...680, using: &generator)))
            let once = align(start, cards)
            XCTAssertLessThanOrEqual(abs(once.origin.x - start.minX), CardAlignment.reach)
            XCTAssertLessThanOrEqual(abs(once.origin.y - start.minY), CardAlignment.reach)
            let twice = align(CGRect(origin: once.origin, size: wide), cards)
            XCTAssertLessThanOrEqual(hypot(twice.origin.x - once.origin.x, twice.origin.y - once.origin.y), 0.001, "\(start) \(cards)")
        }
    }

    func testAlignmentNeverPushesACardOntoAnother() throws {
        let display = PlacementDisplay(frame: area, usable: area, density: 2)
        let cards = [card(400, 500), card(732, 500), card(400, 320), card(20, 20, square)]
        var map = PlacementMap(size: wide, obstacles: cards, displays: [display])
        let grab = CGPoint(x: 160, y: 84)
        for x in stride(from: CGFloat(170), to: 1440, by: 37) {
            for y in stride(from: CGFloat(90), to: 910, by: 29) {
                let (origin, _, _) = map.destination(cursor: .init(x: x, y: y), grab: grab, beside: cards, free: false)
                let frame = CGRect(origin: try XCTUnwrap(origin), size: wide)
                XCTAssertTrue(area.contains(frame))
                XCTAssertFalse(cards.contains { !$0.insetBy(dx: -5.9, dy: -5.9).intersection(frame).isEmpty }, "\(frame)")
            }
        }
        let loose = map.destination(cursor: .init(x: 400 + 320 + 6 + 160, y: 320 + 84 + 4), grab: grab, beside: cards, free: true)
        XCTAssertEqual(loose.origin, CGPoint(x: 726, y: 324))
        XCTAssertTrue(loose.guides.isEmpty)
        let close = map.destination(cursor: .init(x: 400 + 320 + 6 + 160, y: 320 + 84 + 4), grab: grab, beside: cards, free: false)
        XCTAssertEqual(close.origin, CGPoint(x: 732, y: 320))
    }
}
