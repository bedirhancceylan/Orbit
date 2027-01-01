import SwiftUI
import XCTest
@testable import Desk

final class SiteChecksTests: XCTestCase {
    private let stamp = Date(timeIntervalSince1970: 1_798_106_400)
    private func sample(_ code: Int?, _ latency: Int? = nil, _ failure: OrbitNetworkError? = nil, minute: Double = 0) -> DevSiteHistory.Sample {
        .init(date: stamp + minute * 60, code: code, latency: latency, failure: failure)
    }
    private func checks(_ samples: [DevSiteHistory.Sample], period: Int = 1) -> SiteChecks {
        var history = DevSiteHistory()
        for sample in samples { history.record(sample, period: period) }
        return SiteChecks(history)
    }

    func testEveryAnswerHasAPlainWord() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        let table: [(DevSiteHistory.Sample, String, String, SiteAnswer.Tone)] = [
            (sample(200, 120), "Yanıt veriyor", "Responding", .good), (sample(204, 9), "Yanıt veriyor", "Responding", .good),
            (sample(301), "Yönlendiriyor", "Redirects", .caution), (sample(401), "İzin istiyor", "Needs access", .caution),
            (sample(403), "İzin istiyor", "Needs access", .caution), (sample(404), "Sayfa bulunamadı", "Page not found", .bad),
            (sample(410), "Sayfa bulunamadı", "Page not found", .bad), (sample(405), "Kontrol edilemiyor", "Can’t be checked", .caution),
            (sample(429), "Çok sık soruldu", "Asked too often", .caution), (sample(418), "İsteği reddetti", "Request refused", .caution),
            (sample(503), "Sunucu hatası", "Server error", .bad), (sample(nil, nil, .timeout), "Zamanında yanıt yok", "No answer in time", .bad),
            (sample(nil, nil, .offline), "Mac çevrimdışı", "Mac is offline", .unchecked), (sample(nil, nil, .connection), "Yanıt yok", "No answer", .bad)
        ]
        for (sample, tr, en, tone) in table {
            OrbitLanguage.english = false
            XCTAssertEqual(SiteAnswer(sample).word, tr)
            XCTAssertFalse(SiteAnswer(sample).detail(good: nil).isEmpty)
            OrbitLanguage.english = true
            XCTAssertEqual(SiteAnswer(sample).word, en)
            XCTAssertEqual(SiteAnswer(sample).tone, tone)
        }
        XCTAssertEqual(SiteAnswer(sample(200, 120)).detail(good: nil), "Answered in 120 ms")
        XCTAssertEqual(SiteAnswer(sample(301)).detail(good: nil), "Sends visitors elsewhere · code 301")
        XCTAssertEqual(SiteAnswer(sample(503)).detail(good: nil), "Code 503")
        XCTAssertTrue(SiteAnswer(sample(503)).detail(good: stamp, now: stamp).hasPrefix("Code 503 · last OK "))
        XCTAssertEqual(SiteAnswer(sample(nil, nil, .offline)).detail(good: stamp), "The site was not checked")
    }

    func testScaleSurvivesOneSlowAnswer() {
        XCTAssertNil(SiteChecks.median([]))
        XCTAssertEqual(SiteChecks.median([7]), 7)
        XCTAssertEqual(SiteChecks.median([10, 20]), 15)
        XCTAssertEqual(SiteChecks.median([30, 10, 20]), 20)
        XCTAssertEqual(SiteChecks.ceiling([]), 50)
        XCTAssertEqual(SiteChecks.ceiling([10]), 50)
        XCTAssertEqual(SiteChecks.ceiling([100, 120]), 132, accuracy: 0.001)
        XCTAssertEqual(SiteChecks.ceiling(Array(repeating: 120, count: 23) + [8000]), 528, accuracy: 0.001)
        let slow = checks((0..<24).map { sample(200, $0 == 12 ? 8000 : 120, minute: Double($0)) })
        XCTAssertEqual(slow.usual, 120)
        XCTAssertEqual(slow.height(8000), 98)
        XCTAssertGreaterThan(slow.height(120), 25)
        XCTAssertNil(checks([sample(200, 120), sample(200, 130, minute: 1)]).usual)
    }

    func testAnOfflineMacIsNoFailureOfTheSite() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = false
        let list = checks([sample(200, 100), sample(nil, nil, .offline, minute: 1), sample(503, nil, minute: 2), sample(200, 90, minute: 5)])
        XCTAssertEqual(list.count, 3)
        XCTAssertEqual(list.failed, 1)
        XCTAssertEqual(list.lastGood, stamp + 300)
        XCTAssertEqual(list.summary, "3 kontrol, 1 hata")
        XCTAssertEqual(checks([sample(200, 100)]).summary, "1 kontrol, hata yok")
        XCTAssertEqual(checks([]).summary, "")
        OrbitLanguage.english = true
        XCTAssertEqual(list.summary, "3 checks, 1 failed")
        XCTAssertEqual(checks([sample(200, 100)]).summary, "1 check, none failed")
    }

    func testTheLastGoodAnswerOutlivesTheChart() {
        let late = (1...30).map { sample(nil, nil, .timeout, minute: Double($0)) }
        let list = checks([sample(200, 90)] + late)
        XCTAssertEqual(list.failed, 24)
        XCTAssertEqual(list.lastGood, stamp)
        XCTAssertNil(checks(late).lastGood)
    }

    func testAxisAndArrowKeys() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = false
        XCTAssertEqual(SiteChecks.periods.map(SiteChecks.start), ["23 dk önce", "1 sa 55 dk önce", "5 sa 45 dk önce"])
        XCTAssertEqual(SiteChecks.every(1), "1 dk’da bir")
        OrbitLanguage.english = true
        XCTAssertEqual(SiteChecks.periods.map(SiteChecks.start), ["23 min earlier", "1 h 55 min earlier", "5 h 45 min earlier"])
        XCTAssertEqual(SiteChecks.periods.map(SiteChecks.every), ["Every minute", "Every 5 min", "Every 15 min"])
        // Slots 19, 20 and 23. Two intervals were missed.
        let list = checks([sample(200, 90), sample(200, 90, minute: 1), sample(200, 90, minute: 4)])
        XCTAssertEqual(list.step(from: nil, by: -1), 23)
        XCTAssertEqual(list.step(from: 23, by: -1), 20)
        XCTAssertEqual(list.step(from: 19, by: -1), 19)
        XCTAssertEqual(list.step(from: 20, by: 1), 23)
        XCTAssertEqual(SiteChecks.slot(at: -4), 0)
        XCTAssertEqual(SiteChecks.slot(at: 287), 23)
    }

    /// Every bar keeps its name while the chart moves on, so it travels and the newest one grows.
    func testAnotherCheckMovesEveryBarOnePlace() {
        var history = DevSiteHistory()
        for minute in [0.0, 1, 4] { history.record(sample(200, 90, minute: minute), period: 1) }
        let old = SiteChecks(history).places
        history.record(sample(200, 110, minute: 5), period: 1)
        let new = SiteChecks(history).places
        XCTAssertEqual(old.count, SiteChecks.slots)
        XCTAssertEqual(Set(new.map(\.id)).count, SiteChecks.slots)
        XCTAssertEqual(new.map(\.slot), Array(0..<SiteChecks.slots))
        XCTAssertEqual(new.dropLast().map(\.id), old.dropFirst().map(\.id))
        XCTAssertEqual(new.last?.id, .check(stamp + 300))
        XCTAssertEqual(SiteChecks(DevSiteHistory()).places.first?.id, .before(SiteChecks.slots))
    }

    func testOnlyASiteThatFailedBeforeComesBack() {
        let bad = sample(503), good = sample(200, 90, minute: 1), offline = sample(nil, nil, .offline, minute: 1)
        XCTAssertTrue(checks([bad, good]).recovered)
        XCTAssertTrue(checks([bad, offline, sample(200, 90, minute: 2)]).recovered, "A check that this Mac could not send says nothing")
        XCTAssertFalse(checks([bad, good, sample(200, 90, minute: 2)]).recovered)
        XCTAssertFalse(checks([bad, offline]).recovered)
        XCTAssertFalse(checks([good]).recovered)
        XCTAssertFalse(checks([]).recovered)
    }

    func testTheLargestTextIsTheTimeWithItsUnit() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = true
        for (time, value, digits, unit) in [(120, 120.0, 0, "ms"), (999, 999, 0, "ms"), (1000, 1, 0, "s"), (1240, 1.2, 1, "s")] {
            let figure = SiteAnswer.figure(time)
            XCTAssertEqual(figure.value, value)
            XCTAssertEqual(figure.digits, digits)
            XCTAssertEqual(figure.unit, unit)
        }
    }

    @MainActor func testTheCardKeepsItsDistanceToTheEdge() throws {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        for english in [false, true] {
            OrbitLanguage.english = english
            let face = SiteFace(address: "https://example.org/", history: CardSamples.source(.uptime, now: stamp).history, period: 5, example: true, now: stamp, refresh: {}, stop: {})
            let size = WidgetSize.square.size
            let card = face.frame(width: WidgetSize.square.content.width, height: WidgetSize.square.content.height).padding(WidgetSize.inset)
                .background(InkColor.hex(CardLook.ground)).environment(\.colorScheme, .dark)
            let ink = try CardMotionTests.ink(card, size), inset = CardLook.inset
            XCTAssertEqual(ink.minX, inset, accuracy: 2, "left \(english)")
            XCTAssertEqual(size.width - ink.maxX, inset, accuracy: 2, "right \(english)")
            XCTAssertEqual(size.height - ink.maxY, inset, accuracy: 3, "bottom \(english)")
            // The plates of the buttons are the highest part. They are nearly as dark as the ground.
            XCTAssertGreaterThanOrEqual(ink.minY, inset - 1, "top \(english)")
        }
    }

    func testTheExampleShowsWhatItsSpeechSays() throws {
        let session = CardSamples.source(.uptime, now: stamp), list = SiteChecks(session.history)
        XCTAssertEqual(session.history.latest?.latency, 120)
        XCTAssertEqual(list.count, 22)
        XCTAssertEqual(list.failed, 1)
    }
}
