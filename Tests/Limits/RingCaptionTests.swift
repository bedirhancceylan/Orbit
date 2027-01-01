import AppKit
import XCTest
@testable import Desk

/// What stands under a ring. The shorter period had to share its line with a name and was cut.
final class RingCaptionTests: XCTestCase {
    @MainActor func testTheShorterPeriodFitsItsOwnLineInBothLanguages() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        let now = Date(timeIntervalSince1970: 1_798_609_140), font = NSFont.systemFont(ofSize: 12, weight: .medium)
        for english in [false, true] {
            OrbitLanguage.english = english
            for scope in [nil, LimitWindow.Scope.session] {
                for left in [0, 0.5, 41, 88, 100] {
                    let reading = LimitReading(windows: [.init(minutes: 300, remaining: left, reset: now + 9000, scope: scope),
                                                         .init(minutes: 10_080, remaining: 42, reset: now + 260_000)], date: now)
                    let text = PairedLimits.brief(reading.session(at: now))
                    let width = ((text ?? "") as NSString).size(withAttributes: [.font: font]).width
                    XCTAssertNotNil(text)
                    XCTAssertLessThanOrEqual(width, PairedLimits.captionWidth, text ?? "")
                }
            }
        }
        XCTAssertNil(PairedLimits.brief(nil))
    }
}
