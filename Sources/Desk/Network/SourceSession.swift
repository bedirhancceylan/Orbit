import Observation
import SwiftUI

/// The connection of one card to an outside service. Nothing is sent before the
/// person connects. A failed refresh keeps the last result and its time.
@MainActor @Observable final class SourceSession {
    private(set) var reading: Reading?
    private(set) var issue: SourceIssue?
    private(set) var busy = false
    /// When the shown result arrived.
    private(set) var updated: Date?
    /// The last request, also one that failed.
    private(set) var tried: Date?
    /// Every 15 minutes while the card is in sight. Off at first, never stored.
    var automatic = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var requestID = UUID()
    static let interval: TimeInterval = 900

    /// A card in the catalog shows its example and never connects.
    init(example: Reading? = nil) { reading = example }

    func refresh(_ kind: Kind, _ input: String?, load: @escaping (Kind, String) async throws -> Reading = { try await Feed.fetch($0, input: $1) }) {
        guard !busy, let input else { return }
        let id = UUID()
        requestID = id
        busy = true
        issue = nil
        tried = .now
        task = Task { @MainActor [weak self] in
            var fresh: Reading?, problem: SourceIssue?
            do { fresh = try await load(kind, input) } catch { problem = SourceIssue(error) }
            guard let self, !Task.isCancelled, self.requestID == id else { return }
            self.busy = false
            self.issue = problem
            if let fresh {
                self.reading = fresh
                self.updated = .now
            }
        }
    }
    func clear() {
        requestID = UUID()
        task?.cancel()
        task = nil
        busy = false
        automatic = false
        reading = nil
        updated = nil
        tried = nil
        issue = nil
    }
    /// Seconds until the next automatic request.
    func rest(_ now: Date = .now) -> TimeInterval { max(0, Self.interval - (tried.map { now.timeIntervalSince($0) } ?? Self.interval)) }

    func age(_ kind: WorkAge.Kind = .fetched, limit: TimeInterval? = nil, date: Date? = nil, example: Bool) -> WorkAge {
        var age = WorkAge(kind: kind, date: date ?? updated, limit: limit, example: example)
        if let issue {
            age.failed = true
            age.reason = issue.message
            if case .service(.offline) = issue { age.offline = true }
        }
        return age
    }
}

private struct SourceRunner: ViewModifier {
    let tile: Tile
    let session: SourceSession
    let input: String?
    @State private var visible = false
    func body(content: Content) -> some View {
        content
            .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
            // A hidden card skips its turn and catches up once when it returns.
            .task(id: session.automatic && visible) {
                guard !tile.isPreview else { return }
                while session.automatic, visible, !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(max(1, session.rest()))) } catch { return }
                    guard session.automatic, visible, session.rest() == 0 else { continue }
                    session.refresh(tile.kind, input)
                }
            }
            .onDisappear { if !tile.isPreview { session.clear() } }
    }
}

extension View {
    func sourceSession(_ session: SourceSession, _ tile: Tile, input: String?) -> some View { modifier(SourceRunner(tile: tile, session: session, input: input)) }
}
