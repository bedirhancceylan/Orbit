import AppKit
import Combine
import Carbon

typealias PersonalMusicSource = WorkMusic.Player
typealias PersonalMusicCommand = WorkMusic.Command

/// Track identity is independent of its current position. It scopes seeks and
/// cover requests to the selected player and never leaves the live session.
struct PlaybackIdentity: Equatable {
    let source: PersonalMusicSource
    let id: String
    let title: String
    let artist: String
    let album: String
    let duration: Double?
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

    init(source:PersonalMusicSource, title:String?, artist:String?, playing:Bool,
         elapsed:Double?, duration:Double?, sampled:Date = .now,
         id:String? = nil, album:String? = nil, artworkURL:URL? = nil) {
        func clean(_ value:String?) -> String {
            String((value ?? "").prefix(256)).components(separatedBy:.newlines)
                .joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
        }
        self.title=clean(title)
        self.artist=clean(artist)
        self.playing=playing
        self.sampled=sampled
        self.elapsed=elapsed.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        let unit:Double = source == .spotify ? 1000 : 1
        self.duration=duration.flatMap { $0.isFinite && (0.01...604800).contains($0 / unit) ? $0 / unit : nil }
        identity=PlaybackIdentity(source:source,id:clean(id),title:self.title,artist:self.artist,album:clean(album),duration:self.duration)
        self.artworkURL=source == .spotify ? artworkURL:nil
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
    private let request: Request
    private let setPosition: Seek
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
        self.init(tile: tile,
                  seek: { PersonalMusicEvents.read($0.source, .info, false, seek: ($0, $1)) },
                  artwork: { await PlaybackArtwork.load($0) },
                  request: { PersonalMusicEvents.read($0, $1, $2) })
    }
    init(tile: Tile, seek: @escaping Seek = { _,_ in .failure(.seekRejected) },
         artwork: @escaping Artwork = { _ in nil }, request: @escaping Request) {
        self.tile = tile
        self.request = request
        self.setPosition = seek
        self.loadCover = artwork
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
                  track?.identity == snapshot.identity, track?.artworkURL == snapshot.artworkURL else { return }
            imageTask = nil
            if let image { cover = image }
            else {
                imageAttempts += 1
                retryImageAfter = Date().addingTimeInterval(imageAttempts == 1 ? 4 : imageAttempts == 2 ? 20 : 120)
            }
        }
    }
    private func clear() {
        revision &+= 1
        poll?.cancel()
        poll = nil
        current = nil
        clearCover()
        if track != nil { track = nil }
        if issue != nil { issue = nil }
        if pending { pending = false }
        if seekRejected { seekRejected = false }
    }

    private func start(_ source: PersonalMusicSource, _ command: PersonalMusicCommand, ask: Bool,
                       target: (PlaybackIdentity, Double)? = nil) {
        poll?.cancel()
        revision &+= 1
        current = source
        let token = revision
        let reader = request, seeker = setPosition
        pending = true
        if seekRejected { seekRejected = false }
        poll = Task { [weak self] in
            var initial = true
            var verifySeek = target
            var noticeUntil = Date.distantPast
            while !Task.isCancelled {
                let action: PersonalMusicCommand = initial ? command : .info
                let position = initial ? target : nil
                let canAsk = initial && ask
                let job = Task.detached(priority: initial ? .userInitiated : .utility) {
                    if let (identity, seconds) = position { return seeker(identity, seconds) }
                    return reader(source, action, canAsk)
                }
                let result = await withTaskCancellationHandler(operation: { await job.value }, onCancel: { job.cancel() })
                guard !Task.isCancelled, self?.revision == token, self?.tile?.musicSource == source else { return }
                var wait: Duration = .seconds(2)
                if initial { self?.pending = false }
                switch result {
                case .success(let snapshot):
                    if self?.issue != nil { self?.issue = nil }
                    if snapshot.identity != self?.track?.identity || snapshot.artworkURL != self?.track?.artworkURL {
                        self?.clearCover()
                        noticeUntil = .distantPast
                    }
                    if !initial, let (id, goal) = verifySeek {
                        if snapshot.identity == id, let actual = snapshot.elapsed, abs(goal - actual) > 2.5 {
                            noticeUntil = Date().addingTimeInterval(3)
                        }
                        verifySeek = nil
                    }
                    self?.track = snapshot
                    self?.updateCover(snapshot)
                    if initial && (command != .info || target != nil) { wait = .milliseconds(350) }
                    else if !snapshot.playing { wait = .seconds(4) }
                case .failure(let error):
                    if error == .seekRejected || error == .stale {
                        verifySeek = nil
                        if error == .seekRejected { noticeUntil = Date().addingTimeInterval(3) }
                        else { self?.clearCover(); self?.track = nil }
                        wait = initial ? .milliseconds(200) : .seconds(1)
                    } else {
                        self?.clearCover()
                        self?.track = nil
                        self?.issue = error
                        if error == .denied || error == .needsPermission { return }
                        wait = error == .inactive ? .seconds(8) : .seconds(4)
                    }
                }
                let notice = noticeUntil > Date()
                if self?.seekRejected != notice { self?.seekRejected = notice }
                initial = false
                do { try await Task.sleep(for: wait) } catch { return }
            }
        }
    }
    deinit { poll?.cancel(); imageTask?.cancel() }
}
