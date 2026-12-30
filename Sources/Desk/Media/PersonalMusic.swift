import AppKit
import Combine
import Carbon

typealias PersonalMusicSource = WorkMusic.Player
typealias PersonalMusicCommand = WorkMusic.Command

/// PID reuse after relaunch must invalidate the warm read path. Never persisted.
struct PlaybackInstance: Equatable {
    let pid: pid_t
    let launchDate: Date?
}

/// Track identity is independent of its current position. It scopes seeks and
/// cover requests to the selected player and never leaves the live session.
struct PlaybackIdentity: Equatable {
    let source: PersonalMusicSource
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: Double?
    var instance: PlaybackInstance? = nil
}

struct PersonalMusicTrack: Equatable {
    let title: String
    let artist: String
    let playing: Bool
    let elapsed: Double?
    let duration: Double?
    let sampled: Date
    let identity: PlaybackIdentity
    let artworkURL: URL?
    let metadataSampled: Date

    init(source:PersonalMusicSource, title:String?, artist:String?, playing:Bool,
         elapsed:Double?, duration:Double?, sampled:Date = .now,
         id:String? = nil, album:String? = nil, artworkURL:URL? = nil,
         instance:PlaybackInstance? = nil, metadataSampled:Date? = nil) {
        self.title=Self.clean(title)
        self.artist=Self.clean(artist)
        self.playing=playing
        self.sampled=sampled
        self.metadataSampled=metadataSampled ?? sampled
        self.elapsed=elapsed.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        let unit:Double = source == .spotify ? 1000 : 1
        self.duration=duration.flatMap { $0.isFinite && (0.01...604800).contains($0 / unit) ? $0 / unit : nil }
        identity=PlaybackIdentity(source:source,id:Self.clean(id),title:self.title,artist:self.artist,album:Self.clean(album),duration:self.duration,instance:instance)
        self.artworkURL=source == .spotify ? artworkURL:nil
    }

    static func clean(_ value:String?) -> String {
        String((value ?? "").prefix(256)).components(separatedBy:.newlines)
            .joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
    }

    func target(fraction:Double) -> Double? {
        guard fraction.isFinite, !title.isEmpty, elapsed != nil, let duration else {return nil}
        // The end of the bar must not advance to the next track.
        return min(max(0,duration - 0.25), max(0,fraction)*duration)
    }

    func fraction(at now:Date)->Double? {
        guard let elapsed,let duration,duration>0 else{return nil}
        let advance = playing ? min(8,max(0,now.timeIntervalSince(sampled))) : 0
        return min(1,max(0,(elapsed+advance)/duration))
    }
}

enum PersonalMusicIssue:Error,Equatable {
    case inactive, needsPermission, denied, unavailable, stale, seekRejected
    var title:String {
        switch self {
        case .inactive: return orbitText("Oynatıcı kapalı","Player closed")
        case .needsPermission:return orbitText("İzin gerekiyor","Allow access")
        case .denied:return orbitText("İzin verilmedi","Access denied")
        case .unavailable:return orbitText("Yanıt alınamadı","No response")
        case .stale:return orbitText("Parça değişti","Track changed")
        case .seekRejected:return orbitText("Konum değişmedi","Seek failed")
        }
    }
}

/// Target an already-running process, never address a player by a URL or
/// execute scripts. The event codes are documented by each player's SDEF.
enum PersonalMusicEvents {
    typealias Descriptor = NSAppleEventDescriptor
    typealias Response = Result<PersonalMusicTrack,PersonalMusicIssue>
    static func code(_ key:StaticString)->OSType {
        key.withUTF8Buffer { $0.reduce(0) { ($0 << 8) | UInt32($1) } }
    }
    static func property(_ key:StaticString,of parent:Descriptor?=nil) throws -> Descriptor {
        let item = Descriptor.record()
        item.setDescriptor(Descriptor(typeCode:code("prop")),forKeyword:AEKeyword(keyAEDesiredClass))
        item.setDescriptor(Descriptor(enumCode:code("prop")),forKeyword:AEKeyword(keyAEKeyForm))
        item.setDescriptor(Descriptor(typeCode:code(key)),forKeyword:AEKeyword(keyAEKeyData))
        item.setDescriptor(parent ?? Descriptor.null(),forKeyword:AEKeyword(keyAEContainer))
        guard let spec=item.coerce(toDescriptorType:DescType(typeObjectSpecifier)) else { throw PersonalMusicIssue.unavailable }
        return spec
    }
    static func command(_ cmd:PersonalMusicCommand,for source:PersonalMusicSource) -> (OSType,OSType) {
        let suite=source == .spotify ? code("spfy") : code("hook")
        switch cmd {
        case .info:return (code("core"),code("getd"))
        case .next:return (suite,code("Next"))
        case .back:return (suite,code("Prev"))
        case .play:return (suite,code("PlPs"))
        }
    }
    static func error(_ status:Int32) -> PersonalMusicIssue {
        switch status {
        case -1744: return .needsPermission
        case -1743: return .denied
        case -600, -609:return .inactive
        default:return .unavailable
        }
    }
}

extension Tile {
    // Both Now Playing and Music Controls have artwork. Never request
    // cover bytes for an unrelated card or for a catalog sample.
    var showsMusicArtwork:Bool {
        !isPreview && kind != .concert && (panel == .music || kind == .music)
    }

    var musicSource:PersonalMusicSource? {
        guard !isPreview, let name=options["pMusicSource"] else{return nil}
        return PersonalMusicSource(rawValue:name)
    }
}

/// Desktop and Hub share a single poll. The transport and the thumbnail have
/// separate lifetimes so a slow image cannot block playback or replace newer art.
@MainActor final class PersonalMusicSession:ObservableObject {
    typealias Request = @Sendable (PersonalMusicSource, PersonalMusicCommand, Bool) -> PersonalMusicEvents.Response
    typealias Seek = @Sendable (PlaybackIdentity, Double) -> PersonalMusicEvents.Response
    typealias Artwork = @Sendable (PersonalMusicTrack) async -> CGImage?
    @Published private(set) var track: PersonalMusicTrack?
    @Published private(set) var issue: PersonalMusicIssue?
    @Published private(set) var pending = false
    @Published private(set) var cover: CGImage?
    @Published private(set) var seekRejected = false
    private weak var tile: Tile?
    private typealias Query = @Sendable (PersonalMusicSource, PersonalMusicCommand, Bool,
                                         PersonalMusicTrack?, (PlaybackIdentity, Double)?) -> PersonalMusicEvents.Response
    typealias Delay = @Sendable (Duration) async throws -> Void
    private let query: Query
    private let delay: Delay
    private let expiry: Duration
    private var expiryTask: Task<Void, Never>?
    private var sampleToken = 0
    enum Interruption: Hashable { case sleep, display, session }
    private var interruptions = Set<Interruption>()
    private var observations = Set<AnyCancellable>()
    private let loadCover: Artwork
    private var clients = Set<UUID>()
    private var poll: Task<Void,Never>?
    private var revision = 0
    private var current: PersonalMusicSource?
    private var imageTask: Task<Void,Never>?
    private var imageRevision = 0
    private var imageAttempts = 0
    private var retryImageAfter = Date.distantPast

    convenience init(tile: Tile) {
        self.init(tile: tile, artwork: { await PlaybackArtwork.load($0) }, expiry: .seconds(8),
                  delay: { try await Task.sleep(for: $0) }, query: { source, command, ask, previous, seek in
            PersonalMusicEvents.read(source, command, ask, previous: previous, seek: seek)
        })
        if !tile.isPreview { observeWorkspace() }
    }
    convenience init(tile: Tile, seek: @escaping Seek = { _,_ in .failure(.seekRejected) },
                     artwork: @escaping Artwork = { _ in nil }, expiry: Duration = .seconds(8),
                     delay: @escaping Delay = { try await Task.sleep(for: $0) }, request: @escaping Request) {
        self.init(tile: tile, artwork: artwork, expiry: expiry, delay: delay) { source, command, ask, _, target in
            if let (identity, seconds) = target { return seek(identity, seconds) }
            return request(source, command, ask)
        }
    }
    private init(tile: Tile, artwork: @escaping Artwork, expiry: Duration,
                 delay: @escaping Delay, query: @escaping Query) {
        self.tile = tile
        self.query = query
        self.loadCover = artwork
        self.delay = delay
        self.expiry = expiry
    }

    private func observeWorkspace() {
        let events: [(Interruption, Notification.Name, Notification.Name)] = [
            (.sleep, NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification),
            (.display, NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification),
            (.session, NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)
        ]
        let center = NSWorkspace.shared.notificationCenter
        for (reason, stop, resume) in events {
            for (name, paused) in [(stop, true), (resume, false)] {
                center.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] _ in
                    self?.interrupt(reason, paused: paused)
                }.store(in: &observations)
            }
        }
    }

    func interrupt(_ reason: Interruption, paused: Bool) {
        if paused {
            if interruptions.insert(reason).inserted { clear() }
        } else if interruptions.remove(reason) != nil, interruptions.isEmpty,
                  !clients.isEmpty, let source = tile?.musicSource {
            start(source, .info, ask: false)
        }
    }

    var spotifyCovers: Bool { tile?.musicSource == .spotify && tile?.options["spotifyCovers"] == "1" }
    func setSpotifyCovers(_ enabled: Bool) {
        guard let tile, !tile.isPreview, tile.musicSource == .spotify else { return }
        tile.options["spotifyCovers"] = enabled ? "1" : nil
        clearCover()
        if let track { updateCover(track) }
    }
    func display(_ id: UUID, visible: Bool) {
        guard let tile, !tile.isPreview else { return }
        if visible { clients.insert(id) } else { clients.remove(id) }
        guard !clients.isEmpty, let selection = tile.musicSource else { clear(); return }
        if current != selection { clear(); start(selection, .info, ask: false) }
    }
    func connect(_ selection: PersonalMusicSource, covers: Bool? = nil) {
        guard let tile, !tile.isPreview else { return }
        clear()
        if selection != .spotify || tile.musicSource != selection { tile.options["spotifyCovers"] = nil }
        if selection == .spotify, let covers { tile.options["spotifyCovers"] = covers ? "1" : nil }
        tile.options["pMusicSource"] = selection.rawValue
        if !clients.isEmpty { start(selection, .info, ask: true) }
    }
    func disconnect() {
        guard let tile, !tile.isPreview else { return }
        clear()
        tile.options["spotifyCovers"] = nil
        tile.options.removeValue(forKey: "pMusicSource")
    }
    func send(_ command: PersonalMusicCommand) {
        guard let source = tile?.musicSource, source == current, !clients.isEmpty, !pending,
              command == .info || (track != nil && issue == nil) else { return }
        if command == .next || command == .back { clearCover() }
        start(source, command, ask: command == .info)
    }
    func seek(_ fraction: Double, identity: PlaybackIdentity) {
        guard !pending, !clients.isEmpty, issue == nil, let track, track.identity == identity,
              let source = tile?.musicSource, source == current, source == identity.source,
              let seconds = track.target(fraction: fraction) else { return }
        start(source, .info, ask: false, target: (identity, seconds))
    }

    private func clearCover() {
        imageRevision &+= 1
        imageTask?.cancel()
        imageTask = nil
        if cover != nil { cover = nil }
        imageAttempts = 0
        retryImageAfter = .distantPast
    }
    private func updateCover(_ snapshot: PersonalMusicTrack) {
        guard tile?.showsMusicArtwork == true,
              !clients.isEmpty, !snapshot.title.isEmpty, current == snapshot.identity.source,
              current == .apple || (spotifyCovers && snapshot.artworkURL != nil),
              cover == nil, imageTask == nil, Date() >= retryImageAfter else { return }
        let generation = imageRevision
        let loader = loadCover
        imageTask = Task { [weak self] in
            let job = Task.detached(priority: .utility) { await loader(snapshot) }
            let image = await withTaskCancellationHandler(operation: { await job.value }, onCancel: { job.cancel() })
            guard let self, !Task.isCancelled, imageRevision == generation,
                  tile?.musicSource == snapshot.identity.source, track?.identity == snapshot.identity, track?.artworkURL == snapshot.artworkURL else { return }
            imageTask = nil
            if let image { cover = image }
            else {
                imageAttempts += 1
                retryImageAfter = Date().addingTimeInterval(imageAttempts == 1 ? 4 : imageAttempts == 2 ? 20 : 120)
            }
        }
    }
    private func discardTrack(_ problem: PersonalMusicIssue?) {
        sampleToken &+= 1
        expiryTask?.cancel()
        expiryTask = nil
        clearCover()
        if track != nil { track = nil }
        if seekRejected { seekRejected = false }
        if issue != problem { issue = problem }
    }
    private func clear() {
        revision &+= 1
        poll?.cancel()
        poll = nil
        current = nil
        discardTrack(nil)
        if pending { pending = false }
    }

    /// Independent of polling. A blocked Apple Event or repeated manual
    /// commands must not indefinitely extend the life of an old sample.
    private func accept(_ sample: PersonalMusicTrack) {
        if sample.identity != track?.identity || sample.artworkURL != track?.artworkURL { clearCover() }
        if issue != nil { issue = nil }
        if track != sample { track = sample }
        updateCover(sample)
        sampleToken &+= 1
        let stamp = sampleToken
        // The last identity check can itself take time. Count from the
        // actual position sample and then use a monotonic deadline.
        let age = Duration.seconds(max(0, Date().timeIntervalSince(sample.sampled)))
        let deadline = ContinuousClock.now + max(.zero, expiry - age)
        expiryTask?.cancel()
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            guard self?.sampleToken == stamp, !Task.isCancelled else { return }
            self?.discardTrack(.unavailable)
        }
    }

    static func retryDelay(_ failures: Int) -> Duration {
        switch failures {
        case ...1: return .milliseconds(250)
        case 2: return .milliseconds(750)
        case 3: return .milliseconds(1500)
        case 4: return .seconds(3)
        default: return .seconds(6)
        }
    }

    private func start(_ source: PersonalMusicSource, _ command: PersonalMusicCommand, ask: Bool,
                       target: (PlaybackIdentity, Double)? = nil) {
        guard interruptions.isEmpty else { return }
        poll?.cancel()
        revision &+= 1
        current = source
        let token = revision, reader = query, sleep = delay, requested = Date()
        pending = true
        if seekRejected { seekRejected = false }
        poll = Task { [weak self] in
            var initial = true
            var verifySeek = target
            var noticeUntil = Date.distantPast
            var failures = 0
            while !Task.isCancelled {
                guard self?.revision == token, self?.tile?.musicSource == source else { return }
                // A timeout does not tell us whether the player already
                // executed the action. Every subsequent event is read-only.
                let action: PersonalMusicCommand = initial ? command : .info
                let position = initial ? target : nil
                let canAsk = initial && ask
                let previous = self?.track
                let job = Task.detached(priority: initial ? .userInitiated : .utility) {
                    guard !Task.isCancelled else { return PersonalMusicEvents.Response.failure(.unavailable) }
                    return reader(source, action, canAsk, previous, position)
                }
                let response = await withTaskCancellationHandler(operation: { await job.value }, onCancel: { job.cancel() })
                guard !Task.isCancelled, self?.revision == token, self?.tile?.musicSource == source else { return }
                var wait: Duration = .seconds(2)
                if initial { self?.pending = false }
                let result = response.flatMap { sample -> PersonalMusicEvents.Response in
                    guard sample.identity.source == source else { return .failure(.stale) }
                    guard abs(Date().timeIntervalSince(sample.sampled)) < 8 else { return .failure(.unavailable) }
                    return .success(sample)
                }
                switch result {
                case .success(let snapshot):
                    failures = 0
                    if snapshot.identity != previous?.identity { noticeUntil = .distantPast }
                    if !initial, let (id, goal) = verifySeek {
                        let advance = snapshot.playing ? min(8, max(0, snapshot.sampled.timeIntervalSince(requested))) : 0
                        if previous != nil, snapshot.identity == id, let actual = snapshot.elapsed,
                           actual < goal - 2.5 || actual > goal + advance + 2.5 {
                            noticeUntil = Date().addingTimeInterval(3)
                        }
                        verifySeek = nil
                    }
                    self?.accept(snapshot)
                    if initial && (command != .info || target != nil) { wait = .milliseconds(350) }
                    else if !snapshot.playing { wait = .seconds(4) }
                case .failure(let error):
                    failures += 1
                    wait = Self.retryDelay(failures)
                    switch error {
                    case .seekRejected:
                        verifySeek = nil
                        noticeUntil = Date().addingTimeInterval(3)
                    case .denied, .needsPermission:
                        self?.discardTrack(error)
                        return
                    case .inactive:
                        verifySeek = nil
                        noticeUntil = .distantPast
                        self?.discardTrack(.inactive)
                        wait = .seconds(8)
                    case .stale, .unavailable:
                        if error == .stale || action == .next || action == .back {
                            verifySeek = nil
                            noticeUntil = .distantPast
                            self?.discardTrack(failures < 3 ? nil : .unavailable)
                        } else if self?.track == nil, failures >= 3 {
                            self?.discardTrack(.unavailable)
                        }
                    }
                }
                let notice = noticeUntil > Date() && self?.track != nil
                if self?.seekRejected != notice { self?.seekRejected = notice }
                initial = false
                do { try await sleep(wait) } catch { return }
            }
        }
    }
    deinit { poll?.cancel(); imageTask?.cancel(); expiryTask?.cancel() }
}
