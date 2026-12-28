import Foundation

// Wall-clock integration check. No external session, credential or request.
@main
struct QuotaClock {
    final class Counter:@unchecked Sendable {
        private let lock=NSLock()
        private var events=[Double]()
        func note() {lock.withLock {events.append(ProcessInfo.processInfo.systemUptime)}}
        var times:[Double] {lock.withLock {events}}
    }
    @MainActor static func main() async throws {
        let key="Orbit.qa."+UUID().uuidString
        let defaults=UserDefaults(suiteName:key)!
        defer {defaults.removePersistentDomain(forName:key)}
        let counter=Counter()
        let session=LimitSession(defaults:defaults) { action,_ in
            counter.note()
            return .init(authenticated:true)
        }
        let first=UUID(),second=UUID()
        session.setVisible(first,true)
        session.setVisible(second,true)
        session.perform(.connect)
        let deadline=ProcessInfo.processInfo.systemUptime+70
        while counter.times.count<2 && ProcessInfo.processInfo.systemUptime<deadline {
            try await Task.sleep(for:.milliseconds(100))
        }
        try await Task.sleep(for:.milliseconds(300))
        let events=counter.times
        guard events.count==2 && !session.busy && session.refreshScheduled else {exit(1)}
        let delay=events[1]-events[0]
        guard (59.98..<70).contains(delay) else {exit(1)}
        session.setVisible(first,false)
        guard session.refreshScheduled else {exit(1)}
        session.setVisible(second,false)
        guard !session.refreshScheduled else {exit(1)}
        print(String(format:"✓ İki Codex kartı · tek yenileme · %.3f sn · son kart kapanınca zamanlayıcı durdu",delay))
    }
}
