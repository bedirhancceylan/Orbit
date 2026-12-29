import XCTest
@testable import Desk

@MainActor final class LimitPresentationTests:XCTestCase {
    private let now=Date(timeIntervalSince1970:1_800_000_000)
    private let utc=TimeZone(secondsFromGMT:0)!

    func testExhaustedComesFirstWithoutMovingItsResetToAnotherWindow() {
        let primary=LimitWindow(minutes:nil,remaining:75,reset:now+60)
        let secondary=LimitWindow(minutes:nil,remaining:0,reset:now+120)
        let reading=LimitReading(windows:[primary,secondary],date:now)
        let rows=reading.presentation(at:now,zone:utc)
        XCTAssertEqual(rows.map(\.id),[1,0])
        XCTAssertEqual(rows.map(\.remaining),[0,75])
        XCTAssertEqual(rows.map(\.label),[secondary.title(1),primary.title(0)])
        XCTAssertNotEqual(rows.first?.renewal,rows.last?.renewal)
        XCTAssertEqual(reading.windows,[primary,secondary])
        XCTAssertEqual(reading.displayDates(from:now),[now,now+60,now+120,now+900])
        let expired=reading.presentation(at:now+60)
        XCTAssertEqual(expired.map(\.remaining),[0,nil])
        XCTAssertTrue(expired[1].refreshing)
        XCTAssertEqual(expired[1].renewal,orbitText("Yenileniyor","Refreshing"))
        XCTAssertEqual(expired[1].percentage,"—")
        XCTAssertTrue(reading.presentation(at:now+120).allSatisfy{$0.refreshing && $0.remaining==nil})
    }

    func testNoInventedSecondWindowAndNoUnknownPercentageBecomesZero() throws {
        let single=try LimitReading.parse(["rateLimits":["secondary":["usedPercent":0]]],now:now)
        XCTAssertEqual(single.presentation(at:now).map(\.remaining),[100])
        XCTAssertEqual(single.presentation(at:now).first?.id,1)
        let missing=try LimitReading.parse(["rateLimits":[
            "primary":["windowDurationMins":300],
            "secondary":["windowDurationMins":10080,"usedPercent":100]
        ]],now:now)
        XCTAssertEqual(missing.windows.map(\.remaining),[0])
        let rows=missing.presentation(at:now)
        XCTAssertEqual(rows.map(\.remaining),[0,nil])
        XCTAssertEqual(rows.last?.percentage,"—")
        XCTAssertFalse(rows[1].refreshing)
        XCTAssertNil(rows[1].renewal)
        let both=LimitReading(windows:[
            .init(minutes:300,remaining:0,reset:now+200),
            .init(minutes:10080,remaining:0,reset:now+80)
        ],date:now)
        XCTAssertEqual(both.presentation(at:now).map(\.id),[0,1])
        XCTAssertEqual(both.presentation(at:now).map(\.remaining),[0,0])
    }

    func testLanguageChangesOnlyAffectPresentation() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let reading=LimitReading(windows:[.init(minutes:60,remaining:72.5,reset:now+3600)],date:now)
        let addresses=LimitProvider.allCases.map(\.dashboard)
        for round in 0..<10 {
            let english=round.isMultiple(of:2)
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish,region:Locale(identifier:"tr_TR"))
            let window=reading.presentation(at:now,zone:utc)[0]
            XCTAssertEqual(window.label,english ? "1 hour":"1 saatlik")
            XCTAssertEqual(window.percentage,english ? "72.5%":"%72,5")
            XCTAssertEqual(window.remaining,72.5)
            XCTAssertEqual(LimitWindowDisplay.percentage(75),english ? "75%":"%75")
            XCTAssertEqual(LimitWindowDisplay.percentage(0),english ? "0%":"%0")
            XCTAssertEqual(LimitWindowDisplay.percentage(100),english ? "100%":"%100")
            XCTAssertNotEqual(LimitWindowDisplay.percentage(0.01),LimitWindowDisplay.percentage(0))
            XCTAssertNotEqual(LimitWindowDisplay.percentage(99.99),LimitWindowDisplay.percentage(100))
            XCTAssertEqual(LimitProvider.usageAction,english ? "View usage":"Kullanımı aç")
            XCTAssertEqual(LimitProvider.allCases.map(\.dashboard),addresses)
        }
    }

    func testReplacingSessionDropsPreviousNumbersBeforeRunnerCompletes() async throws {
        let name="Orbit.Limits.Fixture."+UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:name))
        defer {defaults.removePersistentDomain(forName:name)}
        let reading=LimitReading(windows:[.init(minutes:300,remaining:35,reset:now+120)],date:now)
        let session=LimitSession(defaults:defaults) {action,_ in
            switch action {
            case .connect:return .init(authenticated:true,reading:reading)
            case .refresh:return .init(failure:.keychain)
            case .logout:return .init()
            }
        }
        func wait() async throws {
            for _ in 0..<200 {
                if !session.busy {return}
                try await Task.sleep(for:.milliseconds(10))
            }
            XCTFail("Fixture did not finish")
        }
        session.perform(.connect)
        try await wait()
        XCTAssertEqual(session.reading,reading)
        session.perform(.refresh)
        try await wait()
        XCTAssertNil(session.reading)
        session.perform(.connect)
        XCTAssertNil(session.reading)
        try await wait()
        XCTAssertEqual(session.reading,reading)
        session.perform(.logout)
        XCTAssertNil(session.reading)
        try await wait()
        XCTAssertFalse(session.connected)
    }
}
