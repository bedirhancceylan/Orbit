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

    /// The same song at the last certain moment. Nothing runs on from here.
    func held(at now: Date) -> Self {
        let advance = playing ? min(8, max(0, now.timeIntervalSince(sampled))) : 0
        let unit: Double = identity.source == .spotify ? 1000 : 1
        return .init(source: identity.source, title: title, artist: artist, playing: false,
                     elapsed: elapsed.map { min($0 + advance, duration ?? .infinity) }, duration: duration.map { $0 * unit },
                     sampled: sampled, id: identity.id, album: identity.album, artworkURL: artworkURL,
                     instance: identity.instance, metadataSampled: metadataSampled)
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

extension PersonalMusicIssue {
    /// The real reason, in one short line.
    func reason(_ source: PersonalMusicSource) -> String {
        switch self {
        case .inactive: return orbitText("\(source.rawValue) açık değil", "\(source.rawValue) is not open")
        case .needsPermission: return orbitText("Orbit’in \(source.rawValue) için izni yok", "Orbit has no access to \(source.rawValue)")
        case .denied: return orbitText("Otomasyon izni kapalı", "Automation access is off")
        case .unavailable: return orbitText("\(source.rawValue) yanıt vermiyor", "\(source.rawValue) does not respond")
        case .stale, .seekRejected: return title
        }
    }
    /// The one step that solves it.
    func remedy(_ source: PersonalMusicSource) -> String {
        switch self {
        case .inactive: return orbitText(source == .spotify ? "Spotify’ı aç" : "Music’i aç", "Open \(source.rawValue)")
        case .needsPermission: return orbitText("İzin ver", "Allow access")
        case .denied: return orbitText("Ayarları aç", "Open Settings")
        case .unavailable, .stale, .seekRejected: return orbitText("Yeniden dene", "Retry")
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
    /// The requested position confirmed by this reading, before playback advanced.
    @Published private(set) var verifiedSeek: Double?
    @Published private(set) var link: PlaybackLink = .off
    /// What the clocks and the reels follow. While the player is silent the
    /// song stands still, and the controls keep their meaning.
    private var frozen: PersonalMusicTrack?
    var shown: PersonalMusicTrack? { frozen ?? track }
    private weak var tile: Tile?
    private typealias Query = @Sendable (PersonalMusicSource, PersonalMusicCommand, Bool,
                                         PersonalMusicTrack?, (PlaybackIdentity, Double)?,
                                         PlaybackReader.Instant?) -> PersonalMusicEvents.Response
    typealias Delay = @Sendable (Duration) async throws -> Void
    /// Sleeps until one exact moment. A test holds it just before and lets it go.
    typealias Alarm = @Sendable (ContinuousClock.Instant) async throws -> Void
    nonisolated static let alarm: Alarm = { try await Task.sleep(until: $0, clock: .continuous) }
    private let query: Query
    private let delay: Delay
    private let alarm: Alarm
    /// After `expiry` the position is no longer certain. After `patience`
    /// the player is lost and the card says why.
    private let expiry: Duration
    private let patience: Duration
    private var expiryTask: Task<Void, Never>?
    /// The last moment the player answered, or the card began to ask.
    private var heard = ContinuousClock.now
    private var sampleToken = 0
    enum Interruption: Hashable { case sleep, display, session }
    private var interruptions = Set<Interruption>()
    private var observations = Set<AnyCancellable>()
    private let loadCover: Artwork
    private let catalogCover: Artwork
    private let covers: PlaybackCovers?
    private var clients = Set<UUID>()
    private var poll: Task<Void,Never>?
    private var revision = 0
    private var current: PersonalMusicSource?
    private var imageTask: Task<Void,Never>?
    private var imageRevision = 0
    @Published private var imageAttempts = 0
    private var retryImageAfter = Date.distantPast

    convenience init(tile: Tile) {
        self.init(tile: tile, artwork: { await PlaybackArtwork.load($0) }, catalog: { await AppleCatalog.load($0) }, covers: .shared,
                  expiry: .seconds(8), patience: .seconds(45),
                  delay: { try await Task.sleep(for: $0) }, query: { source, command, ask, previous, seek, since in
            PlaybackReader.shared.read(source, since: since) { last in
                PersonalMusicEvents.read(source, command, ask, previous: previous ?? last, seek: seek)
            }
        })
        if !tile.isPreview { observeWorkspace() }
    }
    convenience init(tile: Tile, seek: @escaping Seek = { _,_ in .failure(.seekRejected) },
                     artwork: @escaping Artwork = { _ in nil }, catalog: @escaping Artwork = { _ in nil }, covers: PlaybackCovers? = nil,
                     expiry: Duration = .seconds(8), patience: Duration = .seconds(45),
                     delay: @escaping Delay = { try await Task.sleep(for: $0) }, alarm: @escaping Alarm = PersonalMusicSession.alarm,
                     request: @escaping Request) {
        self.init(tile: tile, artwork: artwork, catalog: catalog, covers: covers, expiry: expiry, patience: patience,
                  delay: delay, alarm: alarm) { source, command, ask, _, target, _ in
            if let (identity, seconds) = target { return seek(identity, seconds) }
            return request(source, command, ask)
        }
    }
    private init(tile: Tile, artwork: @escaping Artwork, catalog: @escaping Artwork, covers: PlaybackCovers?,
                 expiry: Duration, patience: Duration,
                 delay: @escaping Delay, alarm: @escaping Alarm = PersonalMusicSession.alarm, query: @escaping Query) {
        self.tile = tile
        self.query = query
        self.loadCover = artwork
        self.catalogCover = catalog
        self.covers = covers
        self.delay = delay
        self.alarm = alarm
        self.expiry = expiry
        self.patience = patience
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
        // Both players announce a new song, a pause and a resume. The message
        // only says when to look. What the card shows is always read.
        for source in PersonalMusicSource.allCases {
            DistributedNotificationCenter.default().publisher(for: source.announcement)
                .handleEvents(receiveOutput: { note in if source == .apple { AppleCatalog.remember(note.userInfo) } })
                .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
                .sink { [weak self] _ in self?.nudge(source) }.store(in: &observations)
        }
        for (name, opened) in [(NSWorkspace.didLaunchApplicationNotification, true), (NSWorkspace.didTerminateApplicationNotification, false)] {
            center.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] note in
                let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
                guard let source = PersonalMusicSource.allCases.first(where: { $0.id == id }) else { return }
                if opened { self?.nudge(source) } else { self?.closed(source) }
            }.store(in: &observations)
        }
    }

    /// Looks again now instead of at the next beat. Never sends a command.
    func nudge(_ source: PersonalMusicSource) {
        guard current == source, tile?.musicSource == source, !pending, !clients.isEmpty else { return }
        switch issue {
        case .denied, .needsPermission: return
        case .inactive, .unavailable:
            discardTrack(nil)
            heard = .now
            settle(.connecting)
        default: break
        }
        start(source, .info, ask: false, quiet: true)
    }
    func closed(_ source: PersonalMusicSource) {
        guard current == source, !clients.isEmpty else { return }
        discardTrack(.inactive)
        start(source, .info, ask: false, quiet: true)
    }

    func interrupt(_ reason: Interruption, paused: Bool) {
        if paused {
            // Another person may sit down at a locked Mac. A dark display only rests.
            if interruptions.insert(reason).inserted { if reason == .session { clear() } else { rest() } }
        } else if interruptions.remove(reason) != nil, interruptions.isEmpty,
                  !clients.isEmpty, let source = tile?.musicSource {
            start(source, .info, ask: false, quiet: track != nil)
        }
    }

    /// Spotify never hands out a local picture. Music does for songs in the
    /// library, and Apple's catalog has the rest. Both ask first.
    private static func coverKey(_ source: PersonalMusicSource) -> String { source == .spotify ? "spotifyCovers" : "appleCovers" }
    var onlineCovers: Bool {
        guard let source = tile?.musicSource else { return false }
        return tile?.options[Self.coverKey(source)] == "1"
    }
    /// A song whose cover can only come from the internet, and no answer yet.
    var offersCover: Bool {
        guard let track, cover == nil, !onlineCovers, tile?.showsMusicArtwork == true, !track.title.isEmpty else { return false }
        return track.identity.source == .spotify ? track.artworkURL != nil : imageAttempts > 0 && !track.identity.album.isEmpty
    }
    func setOnlineCovers(_ enabled: Bool) {
        guard let tile, !tile.isPreview, let source = tile.musicSource else { return }
        tile.options[Self.coverKey(source)] = enabled ? "1" : nil
        clearCover()
        if let track { updateCover(track) }
    }

    /// Does what `remedy` promises on the card.
    func resolve() {
        guard let source = tile?.musicSource, tile?.isPreview == false else { return }
        switch issue {
        case .inactive:
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.id) else { return send(.info) }
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        case .denied:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
        default: send(.info)
        }
    }
    func display(_ id: UUID, visible: Bool) {
        guard let tile, !tile.isPreview else { return }
        if visible { clients.insert(id) } else { clients.remove(id) }
        guard let selection = tile.musicSource else { clear(); return }
        guard !clients.isEmpty else { rest(); return }
        guard current != selection else { return }
        if track?.identity.source != selection { clear() }
        start(selection, .info, ask: false, quiet: track != nil)
    }
    func connect(_ selection: PersonalMusicSource, covers: Bool? = nil) {
        guard let tile, !tile.isPreview else { return }
        clear()
        let known = tile.musicSource == selection ? onlineCovers : false
        for source in PersonalMusicSource.allCases { tile.options[Self.coverKey(source)] = nil }
        if covers ?? known { tile.options[Self.coverKey(selection)] = "1" }
        tile.options["pMusicSource"] = selection.rawValue
        if !clients.isEmpty { start(selection, .info, ask: true) }
    }
    func disconnect() {
        guard let tile, !tile.isPreview else { return }
        clear()
        for source in PersonalMusicSource.allCases { tile.options[Self.coverKey(source)] = nil }
        tile.options.removeValue(forKey: "pMusicSource")
    }
    func send(_ command: PersonalMusicCommand) {
        guard let source = tile?.musicSource, source == current, !clients.isEmpty, !pending,
              command == .info || ((track != nil || link == .changing) && issue == nil) else { return }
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
              current == .apple || (onlineCovers && snapshot.artworkURL != nil), cover == nil else { return }
        if let known = covers?[snapshot] {
            cover = known
            return
        }
        guard imageTask == nil, Date() >= retryImageAfter else { return }
        let generation = imageRevision
        let loader = loadCover, catalog = onlineCovers && current == .apple ? catalogCover : nil
        imageTask = Task { [weak self] in
            let job = Task.detached(priority: .utility) { () async -> CGImage? in
                if let local = await loader(snapshot) { return local }
                guard let catalog, !Task.isCancelled else { return nil }
                return await catalog(snapshot)
            }
            let image = await withTaskCancellationHandler(operation: { await job.value }, onCancel: { job.cancel() })
            guard let self, !Task.isCancelled, imageRevision == generation,
                  tile?.musicSource == snapshot.identity.source, track?.identity == snapshot.identity, track?.artworkURL == snapshot.artworkURL else { return }
            imageTask = nil
            if let image {
                covers?[snapshot] = image
                cover = image
            } else {
                imageAttempts += 1
                retryImageAfter = Date().addingTimeInterval(imageAttempts == 1 ? 4 : imageAttempts == 2 ? 20 : 120)
            }
        }
    }
    private func settle(_ next: PlaybackLink) {
        guard link != next else { return }
        frozen = next == .reconnecting ? track?.held(at: .now) : nil
        link = next
    }

    private func discardTrack(_ problem: PersonalMusicIssue?) {
        switch problem {
        case .inactive: settle(.closed)
        case .needsPermission: settle(.permission(denied: false))
        case .denied: settle(.permission(denied: true))
        case .none, .stale, .seekRejected: break
        case .unavailable: settle(.lost)
        }
        sampleToken &+= 1
        expiryTask?.cancel()
        expiryTask = nil
        clearCover()
        frozen = nil
        if track != nil { track = nil }
        if seekRejected { seekRejected = false }
        if verifiedSeek != nil { verifiedSeek = nil }
        if issue != problem { issue = problem }
    }
    private func clear() {
        rest()
        discardTrack(nil)
        settle(.off)
    }
    /// Nobody can see the card. Asking stops, but what it showed stays, so a
    /// window that covers the card for a moment does not empty it.
    private func rest() {
        revision &+= 1
        poll?.cancel()
        poll = nil
        current = nil
        sampleToken &+= 1
        expiryTask?.cancel()
        expiryTask = nil
        if track != nil { settle(.reconnecting) }
        if pending { pending = false }
    }

    /// Independent of polling. A blocked Apple Event or repeated manual
    /// commands must not indefinitely extend the life of an old sample.
    private func accept(_ sample: PersonalMusicTrack) {
        if sample.identity != track?.identity || sample.artworkURL != track?.artworkURL { clearCover() }
        if issue != nil { issue = nil }
        if track != sample { track = sample }
        settle(sample.playing ? .playing : .paused)
        heard = .now
        updateCover(sample)
        sampleToken &+= 1
        let stamp = sampleToken
        // The last identity check can itself take time. Count from the
        // actual position sample and then use a monotonic deadline.
        let age = Duration.seconds(max(0, Date().timeIntervalSince(sample.sampled)))
        let deadline = ContinuousClock.now + max(.zero, expiry - age)
        expiryTask?.cancel()
        let alarm = alarm
        expiryTask = Task { [weak self] in
            do { try await alarm(deadline) } catch { return }
            guard let self, sampleToken == stamp, !Task.isCancelled else { return }
            if track != nil { settle(.reconnecting) }
            do { try await alarm(heard + patience) } catch { return }
            guard sampleToken == stamp, !Task.isCancelled else { return }
            discardTrack(.unavailable)
        }
    }

    /// A song that streams may take a while to load, and Music does not answer
    /// while it builds its window. Only a long silence is a lost player.
    private func miss(_ failures: Int) {
        if track != nil {
            if failures >= 3 { settle(.reconnecting) }
        } else if link == .changing ? ContinuousClock.now - heard >= patience : failures >= 5 {
            discardTrack(.unavailable)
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
                       target: (PlaybackIdentity, Double)? = nil, quiet: Bool = false) {
        guard interruptions.isEmpty else { return }
        poll?.cancel()
        revision &+= 1
        if current != source {
            current = source
            heard = .now
        }
        let token = revision, reader = query, sleep = delay, requested = Date()
        let exclusive = command != .info || target != nil || ask, began = ContinuousClock.now
        if !quiet {
            pending = true
            if issue == .unavailable {
                issue = nil
                heard = .now
            }
            if track == nil, link != .changing { settle(.connecting) }
        }
        if seekRejected { seekRejected = false }
        if target != nil, verifiedSeek != nil { verifiedSeek = nil }
        poll = Task { [weak self] in
            var initial = true
            var verifySeek = target
            var noticeUntil = Date.distantPast
            var failures = 0
            // The event that asked for this look is a debounce older than now.
            var since: PlaybackReader.Instant? = exclusive ? nil : began - .milliseconds(150)
            while !Task.isCancelled {
                guard self?.revision == token, self?.tile?.musicSource == source else { return }
                // A timeout does not tell us whether the player already
                // executed the action. Every subsequent event is read-only.
                let action: PersonalMusicCommand = initial ? command : .info
                let position = initial ? target : nil
                let canAsk = initial && ask
                let previous = self?.track, reach = since
                let job = Task.detached(priority: initial ? .userInitiated : .utility) {
                    guard !Task.isCancelled else { return PersonalMusicEvents.Response.failure(.unavailable) }
                    return reader(source, action, canAsk, previous, position, reach)
                }
                let response = await withTaskCancellationHandler(operation: { await job.value }, onCancel: { job.cancel() })
                guard !Task.isCancelled, self?.revision == token, self?.tile?.musicSource == source else { return }
                var wait: Duration = .seconds(3)
                if initial { self?.pending = false }
                let result = response.flatMap { sample -> PersonalMusicEvents.Response in
                    guard sample.identity.source == source else { return .failure(.stale) }
                    guard abs(Date().timeIntervalSince(sample.sampled)) < 8 else { return .failure(.unavailable) }
                    return .success(sample)
                }
                switch result {
                case .success(let snapshot):
                    failures = 0
                    var verifiedGoal: Double?
                    if snapshot.identity != previous?.identity { noticeUntil = .distantPast }
                    if !initial, let (id, goal) = verifySeek {
                        let advance = snapshot.playing ? min(8, max(0, snapshot.sampled.timeIntervalSince(requested))) : 0
                        if previous != nil, snapshot.identity == id, let actual = snapshot.elapsed {
                            if actual < goal - 2.5 || actual > goal + advance + 2.5 {
                                noticeUntil = Date().addingTimeInterval(3)
                            } else {
                                verifiedGoal = goal
                            }
                        }
                        verifySeek = nil
                    }
                    if self?.verifiedSeek != verifiedGoal { self?.verifiedSeek = verifiedGoal }
                    self?.accept(snapshot)
                    if initial && (command != .info || target != nil) { wait = .milliseconds(350) }
                    else if !snapshot.playing { wait = .seconds(5) }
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
                            self?.discardTrack(nil)
                            self?.settle(.changing)
                        }
                        self?.miss(failures)
                    }
                }
                let notice = noticeUntil > Date() && self?.track != nil
                if self?.seekRejected != notice { self?.seekRejected = notice }
                let settled = !initial || !exclusive
                initial = false
                do { try await sleep(wait) } catch { return }
                // After a command only a new reading can show its effect.
                since = settled ? .now - PlaybackReader.reuse : .now
            }
        }
    }
    deinit { poll?.cancel(); imageTask?.cancel(); expiryTask?.cancel() }
}
