import AppKit
import Carbon

extension PersonalMusicEvents {
    /// Apple Music exposes artwork as an indexed element of the current track.
    static func firstArtwork() throws -> Descriptor {
        let item = Descriptor.record()
        item.setDescriptor(Descriptor(typeCode: code("cArt")), forKeyword: AEKeyword(keyAEDesiredClass))
        item.setDescriptor(Descriptor(enumCode: OSType(formAbsolutePosition)), forKeyword: AEKeyword(keyAEKeyForm))
        item.setDescriptor(Descriptor(int32: 1), forKeyword: AEKeyword(keyAEKeyData))
        item.setDescriptor(try property("pTrk"), forKeyword: AEKeyword(keyAEContainer))
        guard let result = item.coerce(toDescriptorType: DescType(typeObjectSpecifier)) else {
            throw PersonalMusicIssue.unavailable
        }
        return result
    }

    static func seekEvent(target: Descriptor, seconds: Double) throws -> Descriptor {
        guard (0...604800).contains(seconds) else { throw PersonalMusicIssue.seekRejected }
        let event = Descriptor(eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAESetData),
                               targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                               transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(try property("pPos"), forKeyword: AEKeyword(keyDirectObject))
        event.setParam(Descriptor(double: seconds), forKeyword: AEKeyword(keyAEData))
        return event
    }

    private struct Client {
        let source: PersonalMusicSource
        let app: NSRunningApplication
        let instance: PlaybackInstance
        let target: Descriptor
        let current: Descriptor

        init(_ source: PersonalMusicSource, ask: Bool) throws {
            try Task.checkCancellation()
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: source.id)
                .first(where: { !$0.isTerminated }) else { throw PersonalMusicIssue.inactive }
            self.source = source
            self.app = app
            instance = PlaybackInstance(pid: app.processIdentifier, launchDate: app.launchDate)
            target = Descriptor(processIdentifier: app.processIdentifier)
            current = try property("pTrk")
            let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, AEEventClass(typeWildCard),
                                                               AEEventID(typeWildCard), ask)
            guard status == noErr else { throw transportIssue(status, terminated: app.isTerminated) }
        }

        func send(_ event: Descriptor, reading: Bool = false) throws -> Descriptor? {
            try Task.checkCancellation()
            guard !app.isTerminated else { throw PersonalMusicIssue.inactive }
            let noPrompt = Descriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
            let result: Descriptor
            do {
                result = try event.sendEvent(options: [.waitForReply, .neverInteract, noPrompt], timeout: 1.5)
            } catch let cause as NSError {
                if reading && [-1728, -1719].contains(cause.code) { return nil }
                throw transportIssue(Int32(clamping: cause.code), terminated: app.isTerminated)
            }
            try Task.checkCancellation()
            guard !app.isTerminated else { throw PersonalMusicIssue.inactive }
            let status = result.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? 0
            if reading && (status == -1728 || status == -1719) { return nil }
            guard status == 0 else { throw transportIssue(status, terminated: app.isTerminated) }
            guard let value = result.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)),
                  value.descriptorType != typeNull,
                  !(value.descriptorType == typeType && value.typeCodeValue == code("msng")) else { return nil }
            return value
        }

        func request(_ verb: PersonalMusicCommand, _ object: Descriptor? = nil) throws -> Descriptor? {
            let (suite, eventID) = command(verb, for: source)
            let event = Descriptor(eventClass: suite, eventID: eventID, targetDescriptor: target,
                                   returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
            if let object { event.setParam(object, forKeyword: AEKeyword(keyDirectObject)) }
            return try send(event, reading: verb == .info)
        }

        func field(_ key: StaticString, of parent: Descriptor? = nil) throws -> Descriptor? {
            try request(.info, property(key, of: parent))
        }

        func snapshot(previous: PersonalMusicTrack? = nil) throws -> PersonalMusicTrack {
            try PersonalMusicEvents.sample(source, instance: instance, previous: previous) { key, onTrack in
                try field(key, of: onTrack ? current : nil)
            }
        }

        func matches(_ identity: PlaybackIdentity) throws -> Bool {
            guard identity.source == source, identity.instance == instance else { return false }
            guard !identity.id.isEmpty else { return try snapshot().identity == identity }
            let id = try field(source == .apple ? "pPIS" : "ID  ", of: current)?.stringValue
            guard PersonalMusicTrack.clean(id) == identity.id else { return false }
            return PersonalMusicTrack.clean(try field("pnam", of: current)?.stringValue) == identity.title
        }

        func seek(_ identity: PlaybackIdentity, seconds: Double, previous: PersonalMusicTrack?) throws {
            let current = try snapshot(previous: previous)
            guard current.identity == identity else { throw PersonalMusicIssue.stale }
            guard let duration = current.duration, current.elapsed != nil, seconds >= 0, seconds < duration else {
                throw PersonalMusicIssue.seekRejected
            }
            do { _ = try send(seekEvent(target: target, seconds: seconds)) }
            catch PersonalMusicIssue.unavailable { throw PersonalMusicIssue.seekRejected }
        }
    }

    /// A dead Apple Event connection can still belong to a running player.
    /// Explicit permission errors must never be hidden behind cached metadata.
    static func transportIssue(_ status: Int32, terminated: Bool) -> PersonalMusicIssue {
        if terminated { return .inactive }
        let problem = error(status)
        return problem == .inactive ? .unavailable : problem
    }

    /// Metadata is reusable only for a short time, in one session, when both
    /// the running process and a stable track key match. Position, state and
    /// identity are always live reads. Never cache a title-only stream.
    static func sample(_ source: PersonalMusicSource, instance: PlaybackInstance,
                       previous: PersonalMusicTrack?, now: () -> Date = { .now },
                       field: (StaticString, Bool) throws -> Descriptor?) throws -> PersonalMusicTrack {
        let old = previous?.identity
        var changed = old.map { $0.instance != instance || $0.source != source } ?? false
        let idKey: StaticString = source == .apple ? "pPIS" : "ID  "
        do {
            guard let state = try field("pPlS", false)?.enumCodeValue, state != 0 else {
                throw PersonalMusicIssue.unavailable
            }
            let playing = state == code("kPSP")
            let id = try field(idKey, true)?.stringValue ?? ""
            if let old, !id.isEmpty, PersonalMusicTrack.clean(id) != old.id { changed = true }
            guard let title = try field("pnam", true)?.stringValue, !title.isEmpty else {
                // Music and Spotify can briefly remove pTrk at a boundary.
                // A stopped player with no current item is a valid empty state.
                guard !playing, id.isEmpty, state == code("kPSS") || old?.title.isEmpty != false else {
                    throw PersonalMusicIssue.unavailable
                }
                return .init(source: source, title: nil, artist: nil, playing: false, elapsed: nil,
                             duration: nil, sampled: now(), instance: instance)
            }
            if let old, PersonalMusicTrack.clean(title) != old.title { changed = true }
            if !changed, old?.id.isEmpty == false, id.isEmpty { throw PersonalMusicIssue.unavailable }

            let artist: String?, album: String?, duration: Double?, cover: URL?, metadataDate: Date
            if let previous, !changed, !id.isEmpty, (0..<30).contains(now().timeIntervalSince(previous.metadataSampled)) {
                artist = previous.artist
                album = previous.identity.album
                duration = previous.duration.map { source == .spotify ? $0 * 1000 : $0 }
                cover = previous.artworkURL
                metadataDate = previous.metadataSampled
            } else {
                artist = try field("pArt", true)?.stringValue
                album = try field("pAlb", true)?.stringValue
                duration = try field("pDur", true)?.doubleValue
                let url = source == .spotify ? try field("aUrl", true)?.stringValue : nil
                cover = url.flatMap(PlaybackArtwork.spotifyURL)
                // A partial refresh is not evidence that known fields were
                // deleted. Let the session's expiry bound that uncertainty.
                if !changed, !id.isEmpty, let previous,
                   (duration == nil && previous.duration != nil ||
                    artist == nil && !previous.artist.isEmpty ||
                    album == nil && !previous.identity.album.isEmpty ||
                    url == nil && previous.artworkURL != nil) {
                    throw PersonalMusicIssue.unavailable
                }
                metadataDate = now()
            }
            let position = try field("pPos", false)?.doubleValue
            let sampled = now()
            let endID = try field(idKey, true)?.stringValue ?? ""
            guard endID == id else { throw endID.isEmpty ? PersonalMusicIssue.unavailable : .stale }
            guard let endTitle = try field("pnam", true)?.stringValue, !endTitle.isEmpty else {
                throw PersonalMusicIssue.unavailable
            }
            guard endTitle == title else { throw PersonalMusicIssue.stale }
            if !changed, previous?.elapsed != nil, position == nil { throw PersonalMusicIssue.unavailable }
            return .init(source: source, title: title, artist: artist, playing: playing, elapsed: position,
                         duration: duration, sampled: sampled, id: id, album: album, artworkURL: cover,
                         instance: instance, metadataSampled: metadataDate)
        } catch PersonalMusicIssue.unavailable where changed {
            // We already know the old track went away. A slow new title must
            // not bring back the old cover or expose its seek control.
            throw PersonalMusicIssue.stale
        }
    }

    static func read(_ source: PersonalMusicSource, _ cmd: PersonalMusicCommand, _ canAsk: Bool,
                     previous: PersonalMusicTrack? = nil, seek: (PlaybackIdentity, Double)? = nil) -> Response {
        do {
            let client = try Client(source, ask: canAsk)
            if (cmd != .info || seek != nil), let old = previous?.identity.instance, old != client.instance {
                return .failure(.stale)
            }
            if let (identity, seconds) = seek {
                try client.seek(identity, seconds: seconds, previous: previous)
            } else if cmd != .info {
                _ = try client.request(cmd)
            }
            let snapshot = try client.snapshot(previous: previous)
            return .success(snapshot)
        } catch let issue as PersonalMusicIssue { return .failure(issue) }
        catch { return .failure(.unavailable) }
    }

    /// Read native bytes separately. A missing or slow cover must not delay
    /// playback controls, and a track switch must not attach the wrong cover.
    static func appleArtwork(for identity: PlaybackIdentity) -> CGImage? {
        guard identity.source == .apple, let client = try? Client(.apple, ask: false),
              (try? client.matches(identity)) == true, let art = try? firstArtwork() else { return nil }
        for key: StaticString in ["pRaw", "pPCT"] {
            guard !Task.isCancelled, let value = try? client.field(key, of: art),
                  let image = PlaybackArtwork.thumbnail(value.data) else { continue }
            return (try? client.matches(identity)) == true ? image : nil
        }
        return nil
    }
}
