import XCTest
@testable import Desk

final class ActiveCountTests: XCTestCase {
    private func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    func testNamesDoNotDependOnTheTimeZoneOfTheMac() {
        XCTAssertEqual(ActiveCount.names(date("2026-12-30T22:30:00Z")), ["day-2026-12-30", "week-2026-53", "month-2026-12"])
        XCTAssertEqual(ActiveCount.names(date("2026-12-31T01:30:00+03:00")), ["day-2026-12-30", "week-2026-53", "month-2026-12"])
        // The first days of January still belong to the last week of the old year.
        XCTAssertEqual(ActiveCount.names(date("2027-01-02T12:00:00Z")), ["day-2027-01-02", "week-2026-53", "month-2027-01"])
        XCTAssertEqual(ActiveCount.names(date("1999-01-02T12:00:00Z")), [])
    }

    func testEveryPeriodIsCountedOnceAndKeepsNoDiary() throws {
        let name = "Orbit.Active." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let today = date("2026-12-30T10:00:00Z"), tomorrow = date("2026-12-31T10:00:00Z")
        XCTAssertEqual(ActiveCount.due(today, defaults).count, 3)
        ActiveCount.due(today, defaults).forEach { ActiveCount.finish($0, defaults) }
        XCTAssertEqual(ActiveCount.due(today + 3600, defaults), [])
        XCTAssertEqual(ActiveCount.due(tomorrow, defaults), ["day-2026-12-31"])
        ActiveCount.finish("day-2026-12-31", defaults)
        XCTAssertEqual(Set(defaults.stringArray(forKey: ActiveCount.counted) ?? []), ["day-2026-12-31", "week-2026-53", "month-2026-12"])
        // A clock that ran a day ahead and was set right counts no day twice.
        XCTAssertEqual(ActiveCount.due(today, defaults), [])
        XCTAssertEqual(ActiveCount.due(date("2027-01-01T10:00:00Z"), defaults), ["day-2027-01-01", "month-2027-01"])
        defaults.set(true, forKey: ActiveCount.declined)
        XCTAssertEqual(ActiveCount.due(date("2027-03-01T10:00:00Z"), defaults), [])
    }

    func testHoursOfSleepCountTowardsTheNextCheck() {
        let last = date("2026-12-30T10:00:00Z")
        XCTAssertFalse(ActiveCount.overdue(last, at: last + 3599))
        XCTAssertTrue(ActiveCount.overdue(last, at: last + 3600))
        XCTAssertFalse(ActiveCount.overdue(last, at: last - 7200), "A clock that was set back waits for the timer")
        XCTAssertTrue(ActiveCount.overdue(.distantPast, at: last))
    }

    /// All that leaves the Mac: the name of the period and the word Orbit.
    func testTheRequestNamesOnlyThePeriod() throws {
        let request = try XCTUnwrap(ActiveCount.request("week-2026-53"))
        XCTAssertEqual(request.url?.absoluteString, "https://github.com/bedirhancceylan/Orbit/releases/download/orbit-active-2026/week-2026-53")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertNil(request.httpBody)
        XCTAssertEqual(request.allHTTPHeaderFields, ["User-Agent": "Orbit", "Accept-Language": "*"])
        // The first days of a year can belong to a week of the old one.
        XCTAssertEqual(ActiveCount.address("month-2027-01")?.pathComponents.dropLast().last, "orbit-active-2027")
        for bad in ["day-2026", "day-2026-12-30?x=1", "../day-2026-12-30", "year-2026-12", "day-2026-12-30/a", ""] { XCTAssertNil(ActiveCount.address(bad), bad) }
    }

    func testAnswersDecideWhatIsCounted() async throws {
        let name = "Orbit.Active." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let now = date("2026-12-30T10:00:00Z")
        nonisolated(unsafe) var asked: [String] = []
        func report(_ date: Date, _ answer: @escaping (String) -> Int?) async -> [String] {
            asked = []
            await ActiveCount.report(date, defaults) { request in
                let file = request.url!.lastPathComponent
                asked.append(file)
                return answer(file)
            }
            return asked
        }
        // No network: one attempt, nothing is counted and nothing is lost.
        var files = await report(now) { _ in nil }
        XCTAssertEqual(files, ["day-2026-12-30"])
        // A file that does not exist yet waits, the others are counted.
        files = await report(now) { $0.hasPrefix("week") ? 404 : 302 }
        XCTAssertEqual(files, ["day-2026-12-30", "week-2026-53", "month-2026-12"])
        files = await report(now + 3600) { _ in 200 }
        XCTAssertEqual(files, ["week-2026-53"])
        files = await report(now + 7200) { _ in 302 }
        XCTAssertEqual(files, [], "Every period is counted once")
        files = await report(now + 86400) { _ in 503 }
        XCTAssertEqual(files, ["day-2026-12-31"])
        files = await report(now + 90000) { _ in 302 }
        XCTAssertEqual(files, ["day-2026-12-31"])
        // Leaving the count ends it between two requests.
        files = await report(date("2027-02-01T10:00:00Z")) { _ in
            defaults.set(true, forKey: ActiveCount.declined)
            return 302
        }
        XCTAssertEqual(files, ["day-2027-02-01"])
        files = await report(date("2027-02-02T10:00:00Z")) { _ in 302 }
        XCTAssertEqual(files, [])
    }

    /// Previews, tests and copies outside the folder for applications stay out.
    @MainActor func testOnlyAnInstalledReleaseTakesPart() {
        XCTAssertTrue(Desktop.installed(URL(fileURLWithPath: "/Applications/Orbit.app")))
        for path in ["/Volumes/Orbit/Orbit.app", "/private/var/folders/AppTranslocation/Orbit.app", "/tmp/Applications/Orbit.app", "/Applications/Orbit Beta.app"] {
            XCTAssertFalse(Desktop.installed(URL(fileURLWithPath: path)), path)
        }
        XCTAssertFalse(Desktop.installed(Bundle.main.bundleURL))
    }
}
