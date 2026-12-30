import XCTest
@testable import Desk

final class CircleOrderTests: XCTestCase {
    private func peer(_ code: String, _ status: FriendState, _ relation: StudyPeer.Relation = .friend) -> StudyPeer {
        StudyPeer(code: code, name: "Ada", relation: relation, state: status, seconds: nil)
    }

    func testPrivateFriendsKeepIdentityAndPositionOnStatusChange() {
        let initial = [peer("a", .study), peer("b", .rest)]
        let updates = [peer("b", .study), peer("a", .away)]
        let shown = CircleOrder.rows(updates, after: initial.map(\.id))
        XCTAssertEqual(shown.map(\.id), ["a", "b"])
        XCTAssertEqual(shown.map(\.state), [.away, .study])
    }

    func testRemovedAndPendingPeersAreNotCarriedIntoTheNextFrame() {
        let next = [peer("c", .idle), peer("a", .study, .sent),
                    peer("d", .study, .received), peer("b", .rest)]
        let shown = CircleOrder.rows(next, after: ["gone", "a", "b"])
        XCTAssertEqual(shown.map(\.id), ["b", "c"])
        XCTAssertTrue(CircleOrder.rows([], after: shown.map(\.id)).isEmpty)
    }
}
