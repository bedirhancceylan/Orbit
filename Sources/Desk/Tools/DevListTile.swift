import SwiftUI

/// The news, repository and pull request cards on the desktop. Nothing is sent
/// before the person connects, and the connection ends with the screen.
struct DevListTile: View {
    @ObservedObject var tile: Tile
    @State private var state: DevListState
    @State private var address = ""
    @State private var problem: DevSourceError?
    /// Only in memory, until something is typed or the card closes.
    @State private var forgotten: String?
    @State private var now = Date.now
    @Environment(\.catalogSampleTime) private var sampleTime

    init(tile: Tile) {
        self.tile = tile
        _state = State(initialValue: DevListState(tile.kind, example: tile.showsExample ? CardSamples.source(tile.kind) : nil))
    }
    private var saved: String? { tile.options["publicSource"] }

    /// The days of an example count back from the moment of the catalog.
    private var example: DevListState? {
        guard tile.showsExample, let sampleTime else { return nil }
        return DevListState(tile.kind, example: CardSamples.source(tile.kind, now: sampleTime))
    }

    var body: some View {
        DevListFace(state: example ?? state, now: example == nil ? now : sampleTime ?? now, example: tile.showsExample, address: $address, saved: saved != nil, error: problem?.errorDescription,
                    forgotten: forgotten != nil, act: perform)
            .tint(WorkInk.ice)
            .disabled(tile.desktop?.writable == false)
            .inert(tile)
            .listMoment($now, next: old, live: !tile.isPreview && !state.bare)
            .onAppear { if !tile.isPreview { address = saved ?? "" } }
            .onChange(of: address) { _, typed in
                problem = nil
                if !typed.isEmpty { forgotten = nil }
            }
            .onDisappear { close() }
            .onReceive(DistributedNotificationCenter.default().publisher(for: .init("com.apple.screenIsLocked"))) { _ in close() }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in close() }
            .task(id: state.session.id) { await load() }
    }
    /// When the list turns old without a new answer.
    private var old: Date? {
        guard let read = state.read, read + DevListState.limit > now else { return nil }
        return read + DevListState.limit
    }

    private func perform(_ command: DevListFace.Command) {
        switch command {
        case .connect: connect()
        case .refresh: state.refresh()
        case .edit:
            close()
            address = saved ?? ""
        case .forget: forget()
        case .undo:
            guard let back = forgotten else { return }
            tile.options["publicSource"] = back
            address = back
        case .open(let entry):
            // A click can arrive after the list has changed.
            guard let url = entry.url, state.entries.contains(entry) else { return }
            NSWorkspace.shared.open(url)
        }
    }
    private func connect() {
        guard !tile.isPreview, state.session.id == nil else { return }
        let source = address.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if tile.kind == .news { _ = try DevService.endpoint(source) } else { _ = try DevService.repoName(source) }
            tile.options["publicSource"] = source
            problem = nil
            state.start(source)
        } catch { problem = error as? DevSourceError ?? .invalidURL }
    }
    private func forget() {
        let last = saved
        close()
        tile.options.removeValue(forKey: "publicSource")
        address = ""
        forgotten = last
    }
    private func close() {
        // An example has no connection to end.
        guard !tile.isPreview else { return }
        state.stop()
        problem = nil
        forgotten = nil
    }

    private func load() async {
        guard !tile.isPreview, let token = state.session.id else { return }
        state.begin(token)
        do {
            let answer = try await DevService.load(kind: tile.kind, source: state.source)
            guard !Task.isCancelled else { return }
            state.finish(token, response: answer, error: nil, date: .now)
        } catch {
            guard !Task.isCancelled else { return }
            let cause: OrbitNetworkError = error is DevSourceError ? .malformed : .describe(error)
            state.finish(token, response: nil, error: .init(cause: cause), date: .now)
        }
        now = .now
    }
}
