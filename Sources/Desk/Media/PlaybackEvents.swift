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
        let target: Descriptor
        let current: Descriptor

        init(_ source: PersonalMusicSource, ask: Bool) throws {
            try Task.checkCancellation()
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: source.id)
                .first(where: { !$0.isTerminated }) else { throw PersonalMusicIssue.inactive }
            self.source = source
            self.app = app
            target = Descriptor(processIdentifier: app.processIdentifier)
            current = try property("pTrk")
            let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, AEEventClass(typeWildCard),
                                                               AEEventID(typeWildCard), ask)
            guard status == noErr else { throw error(status) }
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
                throw Self.issue(Int32(clamping: cause.code))
            }
            let status = result.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? 0
            if reading && (status == -1728 || status == -1719) { return nil }
            guard status == 0 else { throw Self.issue(status) }
            guard let value = result.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)),
                  value.descriptorType != typeNull,
                  !(value.descriptorType == typeType && value.typeCodeValue == code("msng")) else { return nil }
            return value
        }

        private static func issue(_ code: Int32) -> PersonalMusicIssue { PersonalMusicEvents.error(code) }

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

        func trackID() -> String? {
            try? field(source == .apple ? "pPIS" : "ID  ", of: current)?.stringValue
        }

        /// A track may change between any two events. Check both the stable
        /// identifier and title and never send a seek for a previous track.
        func snapshot() throws -> PersonalMusicTrack {
            guard let state = try field("pPlS")?.enumCodeValue else { throw PersonalMusicIssue.unavailable }
            let playing = state == code("kPSP")
            let id = trackID()
            guard let title = try field("pnam", of: current)?.stringValue, !title.isEmpty else {
                return .init(source: source, title: nil, artist: nil, playing: playing, elapsed: nil, duration: nil)
            }
            let artist = try? field("pArt", of: current)?.stringValue
            let album = try? field("pAlb", of: current)?.stringValue
            let duration = try? field("pDur", of: current)?.doubleValue
            let cover = source == .spotify ? (try? field("aUrl", of: current)?.stringValue) : nil
            let position = try? field("pPos")?.doubleValue
            let sampled = Date()
            guard id == trackID(), try field("pnam", of: current)?.stringValue == title else { throw PersonalMusicIssue.stale }
            return .init(source: source, title: title, artist: artist, playing: playing, elapsed: position,
                         duration: duration, sampled: sampled, id: id, album: album,
                         artworkURL: cover.flatMap { PlaybackArtwork.spotifyURL($0) })
        }

        func seek(_ identity: PlaybackIdentity, seconds: Double) throws {
            let current = try snapshot()
            guard current.identity == identity else { throw PersonalMusicIssue.stale }
            guard let duration = current.duration, current.elapsed != nil, seconds >= 0, seconds < duration else {
                throw PersonalMusicIssue.seekRejected
            }
            do { _ = try send(seekEvent(target: target, seconds: seconds)) }
            catch PersonalMusicIssue.unavailable { throw PersonalMusicIssue.seekRejected }
        }
    }

    static func read(_ source: PersonalMusicSource, _ cmd: PersonalMusicCommand, _ canAsk: Bool,
                     seek: (PlaybackIdentity, Double)? = nil) -> Response {
        do {
            let client = try Client(source, ask: canAsk)
            if let (identity, seconds) = seek {
                try client.seek(identity, seconds: seconds)
            } else if cmd != .info {
                _ = try client.request(cmd)
            }
            let snapshot = try client.snapshot()
            return .success(snapshot)
        } catch let issue as PersonalMusicIssue { return .failure(issue) }
        catch { return .failure(.unavailable) }
    }

    /// Read native bytes separately. A missing or slow cover must not delay
    /// playback controls, and a track switch must not attach the wrong cover.
    static func appleArtwork(for identity: PlaybackIdentity) -> CGImage? {
        guard identity.source == .apple, let client = try? Client(.apple, ask: false),
              (try? client.snapshot().identity) == identity, let art = try? firstArtwork() else { return nil }
        for key: StaticString in ["pRaw", "pPCT"] {
            guard !Task.isCancelled, let value = try? client.field(key, of: art),
                  let image = PlaybackArtwork.thumbnail(value.data) else { continue }
            return (try? client.snapshot().identity) == identity ? image : nil
        }
        return nil
    }
}
