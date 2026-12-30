import Foundation

/// How a card stands with its player. One missed answer is not a lost player,
/// and a song that is still loading is not an error.
enum PlaybackLink: Equatable {
    case off, connecting, playing, paused
    /// The last song has ended and the player has not named the next one yet.
    case changing
    /// The last reading stays on the card. Its position no longer moves on.
    case reconnecting
    case closed
    case permission(denied: Bool)
    case lost

    /// Nothing else on the card may pretend to be live.
    var moving: Bool { self == .playing }
    var note: String? {
        switch self {
        case .changing: return orbitText("Sıradaki parça…", "Next track…")
        case .reconnecting: return orbitText("Yeniden bağlanıyor…", "Reconnecting…")
        default: return nil
        }
    }
}

/// Every music card of one player shares its answers. Two cards that ask at
/// the same time wait for one reading, and a reading serves for a moment.
final class PlaybackReader: @unchecked Sendable {
    typealias Response = PersonalMusicEvents.Response
    typealias Instant = ContinuousClock.Instant
    static let shared = PlaybackReader()
    static let reuse: Duration = .milliseconds(900)

    private struct Desk {
        var turn = 0
        var began: Instant
        var answer: Response?
        var last: PersonalMusicTrack?
    }
    private let gate = NSCondition()
    private var desks: [PersonalMusicSource: Desk] = [:]

    /// Runs on a background thread, because an Apple Event waits for its
    /// reply. A reading that began before `since` does not count. Without
    /// `since` the call is a command and always reaches the player itself.
    func read(_ source: PersonalMusicSource, since: Instant?, live: (PersonalMusicTrack?) -> Response) -> Response {
        gate.lock()
        if let since {
            while let desk = desks[source], desk.began >= since {
                if let answer = desk.answer {
                    guard case .success = answer else { break }
                    gate.unlock()
                    return answer
                }
                guard gate.wait(until: Date(timeIntervalSinceNow: 20)) else { break }
                if let next = desks[source], next.turn == desk.turn, let answer = next.answer {
                    gate.unlock()
                    return answer
                }
            }
        }
        let turn = (desks[source]?.turn ?? 0) + 1, last = desks[source]?.last
        desks[source] = Desk(turn: turn, began: .now, answer: nil, last: last)
        gate.unlock()
        let response = live(last)
        gate.lock()
        if desks[source]?.turn == turn {
            desks[source]?.answer = response
            switch response {
            case .success(let track): desks[source]?.last = track
            case .failure(.unavailable): break
            case .failure: desks[source]?.last = nil
            }
        }
        gate.broadcast()
        gate.unlock()
        return response
    }
}

extension PersonalMusicSource {
    /// Sent by the player itself to everyone on this Mac.
    var announcement: Notification.Name {
        .init(self == .apple ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged")
    }
}
