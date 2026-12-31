import Foundation

/// Counts running installations without knowing any of them. Once a day, a
/// week and a month Orbit asks GitHub for a tiny file that has the name of
/// that period, and GitHub counts the request. Nothing is sent: no name, no
/// number of this Mac, no settings. The file only exists to be counted.
enum ActiveCount {
    static let counted = "Orbit.Active.Counted", declined = "Orbit.Active.Declined"

    /// The same names in every time zone, so one day has one file.
    static func names(_ date: Date) -> [String] {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let week = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        guard let year = day.year, let month = day.month, let number = day.day, let weekYear = week.yearForWeekOfYear, let weekNumber = week.weekOfYear,
              (2026...2100).contains(year) else { return [] }
        return [String(format: "day-%04d-%02d-%02d", year, month, number), String(format: "week-%04d-%02d", weekYear, weekNumber),
                String(format: "month-%04d-%02d", year, month)]
    }
    private static func kind(_ name: String) -> Substring { name.prefix { $0 != "-" } }
    /// Names that this installation has not asked for yet. Only the last name
    /// of each kind is kept, so no diary of use exists either. An earlier one was
    /// already asked for, or the clock of this Mac ran ahead for a while.
    static func due(_ date: Date, _ defaults: UserDefaults = .standard) -> [String] {
        guard !defaults.bool(forKey: declined) else { return [] }
        let done = defaults.stringArray(forKey: counted) ?? []
        return names(date).filter { name in !done.contains { kind($0) == kind(name) && $0 >= name } }
    }
    static func finish(_ name: String, _ defaults: UserDefaults = .standard) {
        let kept = (defaults.stringArray(forKey: counted) ?? []).filter { kind($0) != kind(name) }
        defaults.set(kept + [name], forKey: counted)
    }
    /// The tag has the year of the name. A week can belong to the year before its day.
    static func address(_ name: String) -> URL? {
        guard let match = name.wholeMatch(of: #/(?:day|week|month)-(\d{4})(?:-\d{2}){1,2}/#) else { return nil }
        return URL(string: "https://github.com/bedirhancceylan/Orbit/releases/download/orbit-active-\(match.1)/\(name)")
    }
    /// Everything that leaves this Mac. The system would add its languages.
    static func request(_ name: String) -> URLRequest? {
        guard let url = address(name) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
        request.setValue("Orbit", forHTTPHeaderField: "User-Agent")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")
        return request
    }

    /// GitHub answers an existing file with its place (302) and has counted the
    /// request by then. That second address is never opened.
    private final class Guide: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
    /// The status of the answer, or nothing without a network.
    static func ask(_ request: URLRequest) async -> Int? {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config, delegate: Guide(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return ((try? await session.data(for: request))?.1 as? HTTPURLResponse)?.statusCode
    }
    /// Hours of sleep count too. A Mac that is opened for a few minutes at a
    /// time would otherwise never see the end of an hour.
    static func overdue(_ last: Date, at now: Date) -> Bool { now.timeIntervalSince(last) >= 3600 }
    /// A missing file or no network is simply tried again an hour later.
    static func report(_ date: Date = .now, _ defaults: UserDefaults = .standard, ask: (URLRequest) async -> Int? = Self.ask) async {
        for name in due(date, defaults) {
            // The setting can change while an answer is on its way.
            guard !defaults.bool(forKey: declined), let request = request(name), let status = await ask(request) else { return }
            if status == 302 || status == 200 { finish(name, defaults) }
        }
    }
}

extension Desktop {
    /// Only an installed release with an update channel takes part.
    @MainActor func countActive() {
        guard hasStarted, !quitting, let releaseState, Self.installed(Bundle.main.bundleURL) else { return }
        if case .unavailable = releaseState { return }
        Task.detached(priority: .background) { await ActiveCount.report() }
    }
}
