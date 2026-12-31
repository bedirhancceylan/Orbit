import Combine
import Foundation

/// Accountless, opt-in peers. Never reads the clipboard, private server token,
/// study history or desktop files. Only observe(.study/.rest/.clear) crosses
/// the boundary from Community.
@MainActor final class OrbitPeerCircle: ObservableObject {
    typealias Wire = OrbitPeerWire
    typealias Kind = Wire.Kind
    typealias Packet = Wire.Envelope
    struct Person: Identifiable, Equatable {
        let id: UUID
        let alias: String
        let sharing: Bool
        let status: Kind?
        // Sender-side data is local to this session. It is never a delivery receipt.
        var outgoing: Kind? = nil
        var lastSent: Date? = nil
        var failed = false
    }
    struct Offer: Equatable {
        let alias: String
        let ticket: String?
        let check: String?
        let expiry: Date
        let issuer: Bool
    }
    enum Issue {
        case invalid, name, full, expired, declined, disconnected, storage, limited, removed
        // The disk refuses changes: status is paused, a withdrawal is marked
        // for the next start, or not even that was possible.
        case paused, withheld, exposed
        // The previous run ended with such a mark.
        case restored
    }
    @Published private(set) var people: [Person] = []
    @Published private(set) var offer: Offer?
    @Published private(set) var connected = false
    @Published private(set) var issue: Issue?
    /// Outranks connection problems until the pair file is written again.
    @Published private(set) var storageIssue: Issue?
    var notice: Issue? { storageIssue ?? issue }
    var busy: Bool { sender != nil || (!outbox.isEmpty && storage.retryAfter <= now()) }
    var needsFinish: Bool { busy || !announced.isEmpty || offer != nil || unsaved }
    var full: Bool { people.count >= 3 }
    var allowed: Int { people.filter(\.sharing).count }
    @Published private(set) var offline = false
    private(set) var needsSample = false
    var resampleCounters: (@MainActor () -> Void)?
    private var lastSent: [UUID: Date] = [:]
    private var failures = Set<UUID>()
    private var activeRequest: [UUID: UUID] = [:]


    private struct Pending {
        let invitation: Wire.Invitation
        let alias: String
        var key: Data?
        var outgoing: Wire.Channel? { key.map { .init($0, invitation.issuer ? .ab : .ba) } }
        var incoming: Wire.Channel? { key.map { .init($0, invitation.issuer ? .ba : .ab) } }
    }
    private struct Delivery {
        let packet: Packet
        let sealed: UInt64
        let channel: Wire.Channel
        let kind: Kind
        let deadline: Date
        var failures = 0
        var recipient: UUID? = nil
        let id = UUID()
    }

    private let relay: any OrbitPeerRelay
    private let vault: OrbitPeerVault?
    private let now: () -> Date
    private var storage = OrbitPeerStorage()
    private var pending: Pending?
    private var local = Kind.clear
    private var latest: [UUID: Wire.Frame] = [:]
    private var announced: [UUID: Date] = [:]
    private var suspended = false
    private var started = false
    private var storageFailed = false
    // Memory is ahead of the pair file. Withdrawals still leave at once, but no
    // status does: a permission in the file must not outlive its withdrawal.
    private var unsaved = false
    private var withheld = false
    private var restored = false
    private var stored = Set<UUID>()
    private var saveWait = 0, saveStep = 0
    private var permitted: Set<UUID> { Set(storage.people.filter(\.sharing).map(\.id)) }
    private var pulse: Task<Void, Never>?
    private var listener: Task<Void, Never>?
    private var subscription = UUID()

    // A subscription can reconnect many times with the same topics. Never
    // compare service seconds across sockets or to either device's clock.
    private struct Reception {
        let id = UUID()
        var opened = false
        var since: Int64?
        var last: [UUID: Int64] = [:]

        mutating func begin(at time: Int64?) {
            // A second open on one socket leaves the boundary ambiguous.
            since = opened ? nil : time
            opened = true
            last.removeAll()
        }

        mutating func isCurrent(_ time: Int64?, for id: UUID) -> Bool {
            guard let since, let time, time > since, time >= (last[id] ?? since) else { return false }
            last[id] = time
            return true
        }
    }
    private var reception: Reception?
    private var subscribed = [String]()
    private var sender: Task<Void, Never>?
    private var outbox = [Delivery]()
    private var sendAfter = Date.distantPast
    // A dead subscription stops all presence POSTs. A broken publish path
    // with a healthy socket has one shared retry budget, not one per friend.
    private var linkLost = false
    private var publishFailures = 0
    private var revealing: Task<Void, Never>?

    init(relay: any OrbitPeerRelay = OrbitPeerHTTPS(), vault: OrbitPeerVault? = nil,
         now: @escaping () -> Date = Date.init) {
        self.relay = relay
        self.vault = vault
        self.now = now
    }

    deinit { pulse?.cancel(); listener?.cancel(); sender?.cancel(); revealing?.cancel() }

    /// Called after local unlock and the first counter sample. No saved pairs
    /// and no invitation means no subscription, timers, writes or POSTs.
    func start() {
        guard !started else { return }
        started = true
        withheld = vault?.withheld == true
        do { storage = try vault?.load() ?? .init() }
        catch { storageFailed = true; issue = .storage; return }
        stored = permitted
        settle()
        if withheld { restored = true; save() }
        reconcile()
        refresh()
    }

    @discardableResult func invite(alias: String) -> Bool {
        guard let name = prepare(alias) else { return false }
        pending = Pending(invitation: .init(now: now()), alias: name)
        refresh()
        return true
    }

    @discardableResult func join(_ text: String, alias: String) -> Bool {
        guard let name = prepare(alias) else { return false }
        let code = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let invite = try? Wire.Invitation(text: code, now: now()), let key = invite.shared else {
            issue = .invalid
            return false
        }
        pending = Pending(invitation: invite, alias: name, key: key)
        refresh()
        enqueue(.request, invite.channel, applicant: invite.publicKey, until: invite.expiry)
        return true
    }

    private func prepare(_ alias: String) -> String? {
        start()
        guard !storageFailed, !suspended, pending == nil, !unsaved || save() else { return nil }
        guard !full else { issue = .full; return nil }
        guard let name = OrbitPeerRecord.localName(alias),
              !people.contains(where: { $0.alias.localizedCaseInsensitiveCompare(name) == .orderedSame })
        else { issue = .name; return nil }
        issue = nil
        return name
    }

    func approve() {
        guard let pending, pending.invitation.issuer, let channel = pending.outgoing else { return }
        guard pending.invitation.expiry > now() else { cancel(); issue = .expired; return }
        if confirm(pending) { enqueue(.approve, channel, until: pending.invitation.expiry) }
    }

    private func confirm(_ item: Pending) -> Bool {
        guard let key = item.key, !full, !suspended else { return false }
        storage.people.append(.init(id: UUID(), alias: item.alias, key: key, issuer: item.invitation.issuer))
        guard save() else { storage.people.removeLast(); return false }
        pending = nil
        issue = nil
        refresh()
        return true
    }

    func cancel() {
        guard let item = pending else { return }
        pending = nil
        outbox.removeAll { $0.packet.topic == item.invitation.channel.topic }
        if let outbound = item.outgoing {
            enqueue(item.invitation.issuer ? .deny : .remove, outbound)
        }
        refresh()
    }

    func share(_ flag: Bool, with id: UUID) {
        guard !storageFailed, let i = storage.people.firstIndex(where: { $0.id == id }),
              storage.people[i].sharing != flag else { return }
        storage.people[i].sharing = flag
        if !flag { forgetSent(id) }
        restored = false
        // A permission that cannot be saved is not given. A withdrawal counts
        // from now on, whatever the disk says.
        if !save() {
            if flag { storage.people[i].sharing = false; save() }
        } else if flag && connected && !suspended && needsSample { resampleCounters?() }
        reconcile()
        refresh()
    }

    /// Revoke all permissions in one write. No friend is removed and a
    /// future opt-in always targets just one person.
    func stopSharing() {
        guard !storageFailed, storage.people.contains(where: \.sharing) else { return }
        for i in storage.people.indices where storage.people[i].sharing {
            storage.people[i].sharing = false
            forgetSent(storage.people[i].id)
        }
        save()
        reconcile()
        refresh()
    }

    private func forgetSent(_ id: UUID) {
        activeRequest[id] = nil
        lastSent[id] = nil
        failures.remove(id)
    }

    private func record(_ item: Delivery, success: Bool) {
        guard !suspended, !needsSample, item.kind.active, local == item.kind,
              let id = item.recipient, activeRequest[id] == item.id,
              storage.people.contains(where: { $0.id == id && $0.sharing }) else { return }
        if success {
            lastSent[id] = now()
            failures.remove(id)
            offline = false
        } else { failures.insert(id) }
        present()
    }

    func remove(_ id: UUID, notify: Bool = true) {
        guard let i = storage.people.firstIndex(where: { $0.id == id }) else { return }
        let person = storage.people.remove(at: i)
        announced[id] = nil
        forgetSent(id)
        latest[id] = nil
        outbox.removeAll { $0.packet.topic == person.outgoing.topic }
        if notify { enqueue(.remove, person.outgoing) }
        save()
        refresh()
    }

    func reset() {
        cancel()
        for person in storage.people { remove(person.id) }
        // Retain the rate budget even after all pairs have been forgotten.
    }

    func observe(_ value: Kind) {
        guard value.active || value == .clear else { return }
        let waking = suspended || needsSample
        needsSample = false
        suspended = false
        guard waking || local != value else { return }
        local = value
        if started { reconcile(changed: true); refresh() }
    }

    func sleep() {
        guard !suspended else { return }
        suspended = true
        needsSample = true
        lastSent.removeAll()
        activeRequest.removeAll()
        failures.removeAll()
        local = .clear
        latest.removeAll()
        cancel()
        reconcile()
        refresh()
    }

    func finish() async {
        if unsaved { save() }
        sleep()
        await sender?.value
    }

    /// One publication per state transition and one renewal per active pair
    /// every four minutes. Paused/idle people do not produce a heartbeat.
    private func reconcile(changed: Bool = false) {
        let date = now()
        for person in storage.people {
            let id = person.id
            if !suspended && !unsaved && person.sharing && local.active {
                guard !needsSample else { continue }
                if !changed, let sent = announced[id], date >= sent, date.timeIntervalSince(sent) < 240 { continue }
                announced[id] = date
                enqueue(local, person.outgoing, recipient: id)
            } else if announced.removeValue(forKey: id) != nil {
                activeRequest[id] = nil
                failures.remove(id)
                outbox.removeAll { $0.recipient == id && $0.kind.active }
                enqueue(.clear, person.outgoing)
            }
        }
    }

    private func refresh() {
        if let pending {
            let invite = pending.invitation
            offer = Offer(alias: pending.alias, ticket: invite.issuer && pending.key == nil ? invite.text : nil,
                          check: pending.key.map(Wire.check), expiry: invite.expiry, issuer: invite.issuer)
        } else { offer = nil }
        var channels = storage.people.map { $0.incoming.topic }
        if let pending {
            if pending.key == nil { channels.append(pending.invitation.channel.topic) }
            if let key = pending.incoming { channels.append(key.topic) }
        }
        subscribe(suspended || storageFailed ? [] : channels.sorted())
        present()
        maintainClock()
    }

    private func present() {
        let date = now()
        let display = storage.people.map { person -> Person in
            let frame = latest[person.id]
            let live = connected && !suspended && frame.map {
                $0.kind.active && $0.sent <= date + 30 && $0.sent + 300 > date
            } == true
            let active = person.sharing && !unsaved && !suspended && !needsSample && local.active
            return Person(id: person.id, alias: person.alias, sharing: person.sharing,
                          status: live ? frame?.kind : nil,
                          outgoing: active ? local : nil,
                          lastSent: lastSent[person.id],
                          failed: active && (failures.contains(person.id) || linkLost))
        }
        if people != display { people = display }
    }

    private func maintainClock() {
        if outbox.isEmpty && !unsaved && (suspended || (pending == nil && storage.people.isEmpty)) {
            pulse?.cancel()
            pulse = nil
        } else if pulse == nil {
            pulse = Task { [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                    guard let self else { return }
                    self.tick()
                }
            }
        }
    }

    /// After the clock stood far ahead. A message sealed with that time would be
    /// refused, so an unsent withdrawal is sealed again and a status is renewed.
    private func settle() {
        let date = now(), limit = date + 30
        storage.settle(at: date)
        sendAfter = min(sendAfter, date + 300)
        lastSent = lastSent.filter { $0.value <= limit }
        latest = latest.filter { $0.value.sent <= limit }
        let ahead = outbox.filter { Double($0.sealed) / 1_000 > limit.timeIntervalSince1970 }
        guard !ahead.isEmpty else { return }
        outbox.removeAll { item in ahead.contains { $0.id == item.id } }
        for item in ahead where item.kind.priority { enqueue(item.kind, item.channel) }
    }

    func tick() {
        settle()
        outbox.removeAll { $0.deadline <= now() }
        if unsaved {
            saveWait -= 1
            if saveWait <= 0, !save() {
                saveStep = min(30, saveStep * 2)
                saveWait = saveStep
            }
        }
        // An invitation lasts ten minutes. A later end was set by a wrong clock.
        if let item = pending, item.invitation.expiry <= now() || item.invitation.expiry > now() + 660 {
            cancel()
            if !storageFailed { issue = .expired }
        }
        if issue == .limited && storage.retryAfter <= now(),
           storage.attempts.filter({ $0 > now() - 86_400 }).count < 212 { issue = nil }
        reconcile()
        present()
        flush()
        maintainClock()
    }

    @discardableResult private func save() -> Bool {
        guard !storageFailed else { return false }
        do {
            try vault?.save(storage)
            stored = permitted
            unsaved = false
            withheld = false
            if storageIssue != (restored ? .restored : nil) { storageIssue = restored ? .restored : nil }
            return true
        } catch {
            let revoked = !stored.isSubset(of: permitted)
            if revoked && !withheld { withheld = vault?.withhold() == true }
            storageIssue = withheld ? .withheld : revoked ? .exposed : .paused
            if !unsaved {
                unsaved = true
                saveStep = 1
                saveWait = 1
                // Nobody may keep seeing a status that can no longer be renewed.
                outbox.removeAll { $0.kind.active }
                reconcile()
                present()
                maintainClock()
            }
            return false
        }
    }

    private func ingest(_ packet: Packet, time: Int64?) {
        let date = now()
        guard !suspended, !storageFailed else { return }
        if let item = pending, item.invitation.expiry > date {
            if item.invitation.issuer, item.key == nil,
               let frame = item.invitation.channel.open(packet, now: date), frame.kind == .request,
               let applicant = frame.applicant, let paired = try? item.invitation.accept(applicant) {
                pending?.key = paired
                refresh()
                return
            }
            if let frame = item.incoming?.open(packet, now: date) {
                if !item.invitation.issuer && frame.kind == .approve {
                    _ = confirm(item)
                } else if frame.kind == .remove || (!item.invitation.issuer && frame.kind == .deny) {
                    pending = nil
                    issue = .declined
                    refresh()
                }
                return
            }
        }
        guard let index = storage.people.firstIndex(where: { $0.incoming.topic == packet.topic }) else { return }
        let person = storage.people[index]
        guard let frame = person.incoming.open(packet, now: date),
              frame.milliseconds >= person.received,
              frame.milliseconds > (latest[person.id]?.milliseconds ?? 0) else { return }
        if frame.kind == .remove {
            remove(person.id, notify: false)
            if !storageFailed { issue = .removed }
        } else if frame.kind == .clear || frame.kind.active {
            // Remember even an ambiguous, authenticated transition so an old
            // packet cannot revive it after a restart or hide a newer clear.
            guard !frame.kind.active || frame.milliseconds > person.received else { return }
            let current = reception?.isCurrent(time, for: person.id) == true
            latest[person.id] = current || frame.kind == .clear ? frame : nil
            if frame.milliseconds > person.received {
                storage.people[index].received = frame.milliseconds
                save()
            }
            present()
        }
    }

    private func subscribe(_ topics: [String]) {
        guard topics != subscribed else { return }
        subscribed = topics
        reception = nil
        latest.removeAll()
        listener?.cancel()
        revealing?.cancel()
        connected = false
        let id = UUID()
        subscription = id
        guard !topics.isEmpty else { return }
        listener = Task { [weak self, relay] in
            var delay: Double = 2
            while !Task.isCancelled {
                do {
                    let began = Date()
                    guard self?.subscription == id else { return }
                    let attempt = Reception()
                    self?.reception = attempt
                    try await relay.listen(topics: topics) { [weak self] event in
                        guard let self, self.subscription == id, self.reception?.id == attempt.id else { return }
                        switch event {
                        case .open(let time):
                            self.reception?.begin(at: time)
                            self.opened(id)
                        case .message(let packet, let time):
                            self.ingest(packet, time: time)
                        }
                    }
                    if Date().timeIntervalSince(began) > 180 { delay = 2 }
                } catch OrbitPeerRelayError.limited(let seconds) {
                    delay = max(delay, seconds)
                } catch {
                    guard !Task.isCancelled, self?.subscription == id else { return }
                    self?.offline = (error as? URLError)?.code == .notConnectedToInternet
                }
                guard !Task.isCancelled, self?.subscription == id else { return }
                self?.lost()
                do { try await Task.sleep(for: .seconds(delay + Double.random(in: 0...1))) }
                catch { return }
                delay = min(300, delay * 2)
            }
        }
    }

    private func opened(_ id: UUID) {
        guard let attempt = reception?.id else { return }
        connected = false
        latest.removeAll()
        present()
        revealing?.cancel()
        // The first retry is jittered by up to one second. Allow peers
        // recovering together to subscribe before our single fresh update.
        let wait = linkLost && resampleCounters != nil && storage.people.contains(where: \.sharing) ? 1100 : 350
        revealing = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(wait)) } catch { return }
            guard !Task.isCancelled, let self, self.subscription == id,
                  self.reception?.id == attempt else { return }
            self.connected = true
            self.offline = false
            if self.linkLost {
                self.linkLost = false
                self.sendAfter = .distantPast
                // A countdown or user action may already have sampled the
                // outage. Otherwise request one fresh observation, never a
                // renewal of a cached status. observe() reconciles synchronously.
                if self.needsSample, !self.suspended, !self.storageFailed,
                   self.storage.people.contains(where: \.sharing), let sample = self.resampleCounters {
                    sample()
                } else {
                    self.reconcile(changed: true)
                }
                self.flush()
            }
            if self.issue == .disconnected { self.issue = nil }
            self.present()
        }
    }

    private func lost() {
        reception = nil
        linkLost = true
        needsSample = true
        activeRequest.removeAll()
        outbox.removeAll { $0.kind.active }
        revealing?.cancel()
        connected = false
        if issue == nil { issue = .disconnected }
        latest.removeAll()
        present()
    }

    private func enqueue(_ kind: Kind, _ channel: Wire.Channel, applicant: Data? = nil, until end: Date? = nil, recipient: UUID? = nil) {
        guard !storageFailed, !suspended || kind.priority else { return }
        settle()
        let date = now()
        let current = UInt64(max(0, date.timeIntervalSince1970 * 1_000))
        storage.sent = max(storage.sent + 1, current)
        guard let packet = try? channel.seal(kind, milliseconds: storage.sent, applicant: applicant) else {
            issue = .invalid
            return
        }
        if kind.active || kind == .clear {
            outbox.removeAll { $0.packet.topic == channel.topic && ($0.kind.active || $0.kind == .clear) }
        }
        let lifetime: TimeInterval = kind.active ? 240 : kind == .clear ? 300 : 600
        let item = Delivery(packet: packet, sealed: storage.sent, channel: channel, kind: kind, deadline: end ?? date + lifetime, recipient: recipient)
        if let recipient { activeRequest[recipient] = item.id }
        outbox.append(item)
        if kind.priority { sendAfter = min(sendAfter, date + 45) }
        flush()
        maintainClock()
    }

    private var readyIndex: Int? {
        guard !storageFailed, now() >= sendAfter, now() >= storage.retryAfter else { return nil }
        // Removal and invite cancellation can be the final operation, with
        // no subscription left to reconnect. Give them a bounded attempt.
        return outbox.firstIndex {
            (!linkLost || $0.kind == .remove || $0.kind == .deny) && (!unsaved || $0.kind.priority)
        }
    }

    private func flush() {
        guard sender == nil, readyIndex != nil else { return }
        sender = Task { [weak self, relay] in
            defer { self?.sender = nil; self?.maintainClock() }
            while !Task.isCancelled, let self, !self.outbox.isEmpty, !self.storageFailed {
                let date = self.now()
                self.outbox.removeAll { $0.deadline <= date }
                guard let index = self.readyIndex else { return }
                var item = self.outbox.remove(at: index)
                if !self.storage.reserve(at: date, priority: item.kind.priority) {
                    self.issue = .limited
                    self.record(item, success: false)
                    // Discard blocked work instead of delivering outdated claims.
                    // A future heartbeat or state change will carry fresh state.
                    continue
                }
                if !self.save(), !item.kind.priority {
                    // Nothing was sent. Keep the budget, and a pending invitation step.
                    self.storage.attempts.removeLast()
                    if !item.kind.active { self.outbox.insert(item, at: 0) }
                    continue
                }
                do {
                    try await relay.publish(item.packet)
                    self.record(item, success: true)
                    self.publishFailures = 0
                    self.sendAfter = .distantPast
                    if self.connected && self.issue == .disconnected { self.issue = nil }
                } catch OrbitPeerRelayError.limited(let seconds) {
                    self.record(item, success: false)
                    self.storage.retryAfter = self.now() + seconds
                    if item.kind == .clear, self.storage.retryAfter < item.deadline,
                       !self.outbox.contains(where: { $0.packet.topic == item.packet.topic }) {
                        self.outbox.append(item)
                    }
                    self.issue = .limited
                    self.save()
                } catch {
                    guard !self.storageFailed else { return }
                    if (error as? URLError)?.code == .notConnectedToInternet { self.offline = true }
                    self.record(item, success: false)
                    if self.issue == nil { self.issue = .disconnected }
                    self.publishFailures = min(5, self.publishFailures + 1)
                    self.sendAfter = self.now() + [8.0, 30, 90, 180, 300][self.publishFailures - 1]
                    item.failures += 1
                    guard item.failures <= 4, item.deadline > self.now(),
                          !self.outbox.contains(where: {
                              $0.packet.topic == item.packet.topic && ($0.kind == .remove || item.kind != .approve)
                          }) else { continue }
                    if item.kind.active {
                        guard !self.suspended, !self.unsaved, !self.needsSample, self.local == item.kind,
                              let recipient = item.recipient, self.activeRequest[recipient] == item.id,
                              self.storage.people.contains(where: {
                                  $0.outgoing.topic == item.packet.topic && $0.sharing
                              }) else { continue }
                    }
                    if item.kind == .request, self.pending?.invitation.channel.topic != item.packet.topic { continue }
                    self.outbox.insert(item, at: 0)
                    return
                }
            }
        }
    }
}
