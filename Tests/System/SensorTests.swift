import XCTest
@testable import Desk

private final class SensorCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var total = 0
    var count: Int { lock.withLock { total } }
    func bump() { lock.withLock { total += 1 } }
}

final class SensorTests: XCTestCase {
    @MainActor func testOneWorkerAcrossTilesWithSeparateRemovalAndLock() async throws {
        let gate = MeterPowerGate(observe: false)
        let reads = SensorCounter()
        let hub = MeterHub(gate: gate) { _, _ in
            reads.bump()
            var snapshot = MeterReadings()
            snapshot.cpu = 0.42
            return snapshot
        }
        let first = MeterSession(hub: hub), second = MeterSession(hub: hub)
        let a = UUID(), b = UUID()
        first.request(a, kind: .cpu, enabled: true, preview: true)
        XCTAssertFalse(hub.running)
        first.request(a, kind: .cpu, enabled: true, preview: false)
        second.request(b, kind: .cpu, enabled: true, preview: false)
        for _ in 0..<60 where second.snapshot == nil { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(first.snapshot?.measuredAt, second.snapshot?.measuredAt)
        XCTAssertEqual(reads.count, 1)
        XCTAssertEqual(hub.clientCount, 2)
        first.request(a, kind: .cpu, enabled: false, preview: false)
        XCTAssertTrue(second.running)
        XCTAssertNil(first.snapshot)
        gate.suspend(true, reason: "lock")
        gate.suspend(true, reason: "sleep")
        XCTAssertNil(second.snapshot)
        XCTAssertFalse(hub.running)
        gate.suspend(false, reason: "sleep")
        XCTAssertFalse(hub.running)
        gate.suspend(false, reason: "lock")
        XCTAssertTrue(hub.running)
        second.request(b, kind: .cpu, enabled: false, preview: false)
        XCTAssertFalse(hub.running)
        XCTAssertEqual(hub.clientCount, 0)
    }

    func testDisjointSamplesAndNoStaleDataOnWake() {
        var history = SensorTimeline()
        for i in 20...60 { history.append(["CPU": Double(i)/100], at: Double(i)) }
        XCTAssertEqual(history.measured("CPU"), 40)
        XCTAssertEqual(history.runs("CPU").count, 1)
        history.interrupt()
        history.append(["CPU": 0.25], at: 66)
        XCTAssertEqual(history.runs("CPU").count, 2)
        XCTAssertEqual(history.measured("CPU"), 40)
        history.append(["RAM": 0.5], at: 67)
        history.append(["CPU": 0.6], at: 68)
        XCTAssertEqual(history.runs("CPU").count, 3)
        history.append(["CPU": 0.1], at: 129)
        XCTAssertEqual(history.runs("CPU").first?.count, 1)
        XCTAssertEqual(history.measured("CPU"), 0)
        XCTAssertTrue(history.runs("GPU").isEmpty)
    }

    func testMachineCoresOptionalGPUAndImmutableProcessSample() throws {
        var source = MeterSource()
        var sample = SystemReadings.Machine()
        sample.memoryTotal = 16 * 1_073_741_824
        sample.memory = 10_737_418_240
        sample.ticks = Array(repeating: .init(user: 0, system: 0, nice: 0, idle: 0), count: 8)
        sample.processes = [.init(name: "A", cpu: 150, bytes: 10), .init(name: "A", cpu: 4, bytes: 500)]
        XCTAssertNil(source.machine(sample, at: 1).cpu)
        sample.ticks = (0..<8).map { .init(user: UInt32($0), system: 0, nice: 0, idle: 10) }
        let measured = source.machine(sample, at: 2)
        XCTAssertEqual(measured.cores.count, 8)
        XCTAssertEqual(measured.cores.first, 0)
        XCTAssertFalse(measured.system.contains(where: { $0.name == "GPU" }))
        XCTAssertEqual(measured.top.first?.load, 150)
        XCTAssertEqual(measured.topMemory.first?.bytes, 500)
        let frozen = ProcessSample(program: try XCTUnwrap(measured.top.first), memory: false,
                                   time: Date(timeIntervalSinceReferenceDate: 5))
        sample.gpu = 0.5
        sample.processes = [.init(name: "A", cpu: 300, bytes: 5)]
        let current = source.machine(sample, at: 3)
        XCTAssertEqual(current.top.first?.load, 300)
        XCTAssertEqual(frozen.program.load, 150)
        XCTAssertTrue(current.system.contains(where: { $0.name == "GPU" }))
        XCTAssertNil(source.machine(sample, at: 31).cpu)
        XCTAssertTrue(measured.filtered(for: .system).top.isEmpty)
        XCTAssertEqual(measured.filtered(for: .activity).top.count, 2)
    }

    func testSeparateSensorConsentAndObservedSecondsOnly() {
        var privacy = SensorPrivacy()
        privacy.update(camera: nil, microphone: true, at: 10)
        privacy.update(camera: false, microphone: true, at: 11)
        XCTAssertEqual(privacy.camera.active, false)
        XCTAssertEqual(privacy.microphone.seconds, 1)
        privacy.update(camera: nil, microphone: true, at: 1211)
        XCTAssertNil(privacy.camera.active)
        XCTAssertEqual(privacy.microphone.seconds, 0)
        privacy.update(camera: true, microphone: nil, at: 1212)
        XCTAssertNil(privacy.microphone.active)
        let data = SystemPreview.sample
        XCTAssertNil(data.filtered(for: .network).localAddress)
        XCTAssertEqual(data.filtered(for: .address).localAddress, "192.0.2.18")
        XCTAssertTrue(data.filtered(for: .system).disks.isEmpty)
        XCTAssertNotNil(data.filtered(for: .storage).disks.first)
    }

    func testInventoryIgnoresOrderingAndValueChangesAndHighlightsNewOnlyOnce() {
        var list = DeviceSequence()
        let initial = SystemPreview.sample.devices
        let first = list.order(Array(initial.prefix(4)))
        XCTAssertFalse(first.contains(where: \.fresh))
        var updated = initial
        updated[0].details = "Other"
        let second = list.order(updated.reversed())
        XCTAssertEqual(second.map(\.name), [updated[4].name] + first.map(\.name))
        XCTAssertEqual(second.filter(\.fresh).count, 1)
        XCTAssertEqual(second[1].details, "Other")
        let third = list.order(updated)
        XCTAssertEqual(third.map(\.name), second.map(\.name))
        XCTAssertFalse(third.contains(where: \.fresh))
        XCTAssertEqual(list.order([updated[3]]).count, 1)
    }

    func testUsageDayDoesNotIncludeIdleLockOrPreviousDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSinceReferenceDate: 3600)
        var day = UsageDay(now: start, calendar: calendar)
        for i in 0..<60 {
            let t = start + Double(i * 5)
            day.record(i < 36 ? "A" : "B", from: t, to: t + 5, calendar: calendar)
        }
        XCTAssertEqual(day.values["A"], 180)
        XCTAssertEqual(day.values["B"], 120)
        day.record("B", from: start + 300, to: start + 1500, calendar: calendar)
        day.record(nil, from: start + 1500, to: start + 1505, calendar: calendar)
        XCTAssertEqual(day.total, 300)
        let midnight = start + 82_800
        day.record("B", from: midnight - 3, to: midnight + 2, calendar: calendar)
        XCTAssertEqual(day.values, ["B": 2])
        XCTAssertTrue(UsageDay(raw: "invalid", now: midnight, calendar: calendar).values.isEmpty)
    }

    @MainActor func testSpeedTestConsentCancellationAndLateResultsWithoutNetwork() throws {
        var jobs: [MeterSpeedSession.Completion] = []
        var cancelled = 0
        let session = MeterSpeedSession { completion in
            jobs.append(completion)
            return { cancelled += 1 }
        }
        let id = UUID()
        session.ask()
        session.confirm()
        XCTAssertTrue(jobs.isEmpty)
        session.observe(id, visible: true)
        session.ask()
        session.stop()
        XCTAssertTrue(jobs.isEmpty)
        session.ask()
        session.confirm()
        session.confirm()
        XCTAssertEqual(jobs.count, 1)
        session.stop()
        XCTAssertEqual(cancelled, 1)
        session.ask()
        session.confirm()
        jobs[0](.init(down: 80, up: 2, latency: 1))
        guard case .measuring = session.state else { return XCTFail("Late result was accepted") }
        jobs[1](nil)
        guard case .failed = session.state else { return XCTFail("Failure was reported as a speed") }
        session.ask()
        session.confirm()
        jobs[2](.init(down: 9, up: 2, latency: nil))
        guard case .complete(let result, _) = session.state else { return XCTFail("No result") }
        XCTAssertEqual(result.down, 9)
        session.ask()
        session.stop()
        guard case .complete = session.state else { return XCTFail("Cancel lost the last reading") }
    }
}

extension SensorTests {
    func testR15RawFreeCapacityAndDistinctSystemUsage() throws {
        let rows: [(Int, Int, Double)] = [(309, 1000, 0.309), (1340,4000,0.335), (25,100,0.25), (0,100,0), (100,100,1)]
        for (free, total, fraction) in rows {
            let raw = SystemReadings.Disk(id: URL(fileURLWithPath: "/"), name: "Disk",
                free: free * 1_000_000_000, total: total * 1_000_000_000, readOnly: false)
            let row = try XCTUnwrap(MeterSource.volume(raw))
            XCTAssertEqual(try XCTUnwrap(row.freeFraction), fraction, accuracy: 1e-9)
            XCTAssertEqual(row.used, 1 - fraction, accuracy: 1e-9)
            var source = MeterSource()
            var machine = SystemReadings.Machine()
            machine.disk = raw
            let summary = source.machine(machine, at: 1)
            XCTAssertEqual(summary.system.last?.number ?? -1, 1 - fraction, accuracy: 1e-9)
            XCTAssertTrue(row.spoken.contains(row.freeLabel))
        }
        var row = MeterReadings.Disk(name: "Disk", available: "25 GB", used: 0.75)
        XCTAssertNil(row.freeFraction)
        XCTAssertEqual(row.freeLabel, "25 GB")
        for (available, total) in [(0,0), (-1,0), (0,-1), (1,0), (51,50), (-5,100)] {
            row.free = Int64(available)
            row.total = Int64(total)
            XCTAssertNil(row.freeFraction)
        }
        let sample = SystemPreview.sample
        XCTAssertEqual(sample.disks.compactMap(\.freeFraction), [0.309,0.335])
        let detail = try XCTUnwrap(sample.disks.first)
        XCTAssertEqual(detail.detailLines, [orbitText("309 GB boş", "309 GB free"), orbitText("1 TB toplam", "1 TB total")])
        XCTAssertEqual(detail.summary, detail.detailLines.joined(separator: " · "))
    }

    func testPowerSignedMeasurementsAndMissingInputs() {
        var p = SystemReadings.Power(level: 0.43, plugged: true, minutes: 40)
        XCTAssertNil(p.remainingLabel)
        p.charging = true
        XCTAssertTrue(p.remainingLabel?.contains("40") == true)
        p.minutes = nil
        XCTAssertNil(p.remainingLabel)
        XCTAssertNil(p.thermalLabel)
        p.applyBattery(["Voltage": 12_000, "InstantAmperage": 1_000, "Temperature": 3230, "CycleCount": 29])
        XCTAssertEqual(p.netWatts, 12)
        XCTAssertEqual(p.celsius, 32.3)
        XCTAssertEqual(p.cycles, 29)
        p.applyBattery(["Voltage": 12_000, "InstantAmperage": 0])
        XCTAssertEqual(p.netWatts, 0)
        XCTAssertNil(p.celsius)
        XCTAssertNil(p.cycles)
        for negative: NSNumber in [NSNumber(value: -500), NSNumber(value: UInt32(bitPattern: -500)),
                                   NSNumber(value: UInt64(bitPattern: -500))] {
            p.applyBattery(["Voltage": 12_000, "InstantAmperage": negative])
            XCTAssertEqual(p.netWatts, -6)
        }
        p.applyBattery(["Voltage": 12_000, "InstantAmperage": 4_294_967_297, "Temperature": 99999])
        XCTAssertNil(p.netWatts)
        XCTAssertNil(p.celsius)
        p.applyBattery(["Amperage": 500])
        XCTAssertNil(p.netWatts)
        XCTAssertNil(p.celsius)
        p.applyBattery(["Voltage": 5000])
        XCTAssertNil(p.netWatts)
    }

    func testIdenticalDeviceNamesStayIndependent() throws {
        let a: [String: Any] = ["Product": "Twin", "Transport": "USB", "BatteryPercent": 59, "_service": UInt64(70)]
        let b: [String: Any] = ["Product": "Twin", "Transport": "USB", "BatteryPercent": 24, "_service": UInt64(32)]
        let c: [String: Any] = ["Product": "Twin", "Transport": "USB", "_service": UInt64(33)]
        let both = SystemReadings.accessories([[a,b],[c]])
        XCTAssertEqual(both.count, 2)
        XCTAssertEqual(both.first?.service, 32)
        XCTAssertEqual(both.compactMap { MeterSource.level($0.detail) }, [0.24,0.59])
        XCTAssertEqual(SystemReadings.accessories([[a]]).compactMap { MeterSource.level($0.detail) }, [0.59])
        let devices = [DeskAudio.Endpoint(id: 5, name: "Twin", identity: "first"),
                       DeskAudio.Endpoint(id: 7, name: "Twin", identity: "second")]
        let audio = DeskAudio.Channel(input: true, devices: devices, id: 7)
        XCTAssertEqual(audio.title(devices[0]), "Twin · 1")
        XCTAssertEqual(audio.title(devices[1]), "Twin · 2")
        XCTAssertFalse(audio.verified(13))
        XCTAssertFalse(audio.changeVolume(.nan))
        XCTAssertFalse(audio.changeVolume(-0.1))
    }

    /// The first answer is what macOS 26 prints on a Mac where no backup disk was ever chosen.
    func testAMacWithoutABackupDiskSaysSo() {
        func list(_ inside: String) -> String {
            """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>\(inside)</dict></plist>
            """
        }
        XCTAssertEqual(SystemReadings.unset(list("")), true)
        XCTAssertEqual(SystemReadings.unset(list("<key>Destinations</key><array/>")), true)
        XCTAssertEqual(SystemReadings.unset(list("<key>Destinations</key><array><dict><key>Name</key><string>Yedek</string></dict></array>")), false)
        XCTAssertNil(SystemReadings.unset(list("<key>Other</key><string>1</string>")), "An answer we do not know is no proof")
        XCTAssertNil(SystemReadings.unset("tmutil: not allowed"))
        XCTAssertNil(SystemReadings.unset(nil))
        var backup = SystemReadings.Backup()
        XCTAssertEqual(SensorBackup.missing(backup), orbitText("Yedek tarihi alınamadı", "Backup date unavailable"))
        backup.unset = true
        XCTAssertEqual(SensorBackup.missing(backup), orbitText("Yedek diski seçilmemiş", "No backup disk chosen"))
    }
    func testBackupNeverAdvancesWhenStatusIsMissing() {
        let running = SystemReadings.backup(status: "Backup session status: { Running = 1; Percent = 0.63; }", timestamp: nil)
        XCTAssertTrue(running.running == true)
        XCTAssertEqual(running.percent, 0.63)
        XCTAssertNil(running.last)
        let nested = SystemReadings.backup(status: """
            Backup session status:
            {
                BackupPhase = Copying;
                Progress =     {
                    Percent = "0.4125";
                    TimeRemaining = 380;
                };
                Running = 1;
            }
            """, timestamp: nil)
        XCTAssertEqual(nested.percent, 0.4125)
        let preparing = SystemReadings.backup(status: "{ Progress = { Percent = \"-1\"; }; Running = 1; }", timestamp: nil)
        XCTAssertEqual(preparing.running, true)
        XCTAssertNil(preparing.percent)
        let inactive = SystemReadings.backup(status: "{ Running = 0; Percent = 1; }", timestamp: "2026-12-29-140500\n")
        XCTAssertEqual(inactive.running, false)
        XCTAssertNil(inactive.percent)
        XCTAssertNotNil(inactive.last)
        let bad = SystemReadings.backup(status: "{ Running = 1; Percent = 63; }", timestamp: "forbidden")
        XCTAssertNil(bad.last)
        XCTAssertNil(bad.percent)
        let denied = SystemReadings.backup(status: nil, timestamp: nil)
        XCTAssertNil(denied.running)
        XCTAssertNil(denied.percent)
        XCTAssertNil(denied.last)
    }

    func testCPUResetAndSinglePeakHistory() {
        typealias Ticks = SystemReadings.Ticks
        let old = Ticks(user: 4000, system: 1000, nice: 0, idle: 1000)
        let reset = Ticks(user: 0, system: 0, nice: 0, idle: 10)
        XCTAssertNil(reset.utilization(since: old))
        var trace = SensorTimeline()
        for i in 0...60 {
            trace.append(["CPU": i == 47 ? 1 : 0], at: Double(i))
        }
        XCTAssertEqual(trace.points.count, 60)
        XCTAssertEqual(trace.points.first?.time, 1)
        XCTAssertEqual(trace.measured("CPU"), 60)
        XCTAssertEqual(trace.points.filter { $0.values["CPU"] == 1 }.count, 1)
        trace.append([:], at: 61)
        trace.append(["CPU": 0], at: 62)
        XCTAssertEqual(trace.runs("CPU").count, 2)
    }

    func testIndependentAddressAndAccessoryDetails() {
        let sample = SystemPreview.sample
        XCTAssertTrue(sample.filtered(for: .ports).devices.isEmpty)
        XCTAssertTrue(sample.filtered(for: .ports).disks.isEmpty)
        XCTAssertFalse(sample.filtered(for: .ports).connections.isEmpty)
        XCTAssertTrue(sample.filtered(for: .devices).connections.isEmpty)
        XCTAssertTrue(sample.filtered(for: .power).peripherals.isEmpty)
        XCTAssertNil(sample.filtered(for: .power).localAddress)
        XCTAssertTrue(sample.filtered(for: .power).power.allSatisfy { $0.symbol == "laptopcomputer" })
        XCTAssertFalse(sample.filtered(for: .batteries).peripherals.isEmpty)
    }
}

extension SensorTests {
    func testAudioEditsDoNotFollowReplacementDevicesOrOtherChannels() throws {
        typealias Target = AudioEdit.Target
        let a = DeskAudio.Endpoint(id: 1, name: "Twin", identity: "one")
        let b = DeskAudio.Endpoint(id: 2, name: "Twin", identity: "two")
        var channel = DeskAudio.Channel(input: false, devices: [a, b], id: 1, volume: 0.3, volumeKey: 1)
        let initial = try XCTUnwrap(Target(channel))
        var writes: [Float] = []
        func write(_ f: Float) -> Bool { writes.append(f); return true }
        var edit = AudioEdit()
        edit.begin(initial)
        XCTAssertTrue(edit.write(0.4, for: initial, using: write))
        XCTAssertEqual(edit.temporary, 0.4)
        channel.input = true
        XCTAssertFalse(edit.write(0.6, for: try XCTUnwrap(Target(channel)), using: write))
        channel.input = false
        channel.id = 2
        let second = try XCTUnwrap(Target(channel))
        XCTAssertFalse(edit.write(0.7, for: second, using: write))
        channel.devices[1].identity = a.identity
        XCTAssertFalse(edit.write(0.8, for: try XCTUnwrap(Target(channel)), using: write))
        channel.id = 1
        channel.devices[0].identity = b.identity
        XCTAssertFalse(edit.write(0.9, for: try XCTUnwrap(Target(channel)), using: write))
        XCTAssertEqual(writes, [0.4])
        XCTAssertNil(edit.temporary)
        edit.end()
        XCTAssertNil(edit.owner)
        // Keyboard changes do not leave a pending drag value.
        XCTAssertTrue(edit.write(0.5, for: second, using: write))
        XCTAssertNil(edit.temporary)
        for invalid: Float in [.nan, .infinity, -.infinity, -0.1, 1.1] {
            XCTAssertFalse(edit.write(invalid, for: second, using: write))
        }
        edit.begin(second)
        XCTAssertFalse(edit.write(1, for: second) { _ in false })
        XCTAssertNil(edit.temporary)
        XCTAssertEqual(writes, [0.4, 0.5])
    }

    func testAudioSwitchShowsTheNewReadingBeforeTheViewClearsTheOldEdit() throws {
        let devices = [DeskAudio.Endpoint(id: 1, name: "Twin", identity: "one"),
                       DeskAudio.Endpoint(id: 2, name: "Twin", identity: "two")]
        var channel = DeskAudio.Channel(input: false, devices: devices, id: 1, volume: 0.3, volumeKey: 1)
        let first = try XCTUnwrap(AudioEdit.Target(channel))
        var edit = AudioEdit()
        edit.begin(first)
        XCTAssertTrue(edit.write(0.9, for: first) { _ in true })
        edit.receivedReading()
        XCTAssertEqual(edit.displayedLevel(0.3, for: first), 0.9)

        channel.id = 2
        channel.volume = 0.1
        let second = try XCTUnwrap(AudioEdit.Target(channel))
        let measured = try XCTUnwrap(channel.volume)
        // The body runs before onChange, both during a drag and just after release.
        XCTAssertEqual(edit.displayedLevel(measured, for: second), 0.1)
        var stillDragging = edit
        XCTAssertFalse(stillDragging.write(0.8, for: second) { _ in
            XCTFail("The old drag must never write to the replacement")
            return true
        })
        XCTAssertEqual(stillDragging.displayedLevel(measured, for: second), 0.1)

        edit.end()
        XCTAssertEqual(edit.displayedLevel(0.3, for: first), 0.9)
        XCTAssertEqual(edit.displayedLevel(measured, for: second), 0.1)
        edit.receivedReading()
        XCTAssertEqual(edit.displayedLevel(0.85, for: first), 0.85)
    }

    func testAudioKeyboardLevelRequiresTheSameUIDAndDirectionAndASuccessfulWrite() throws {
        let device = DeskAudio.Endpoint(id: 1, name: "Twin", identity: "one")
        var channel = DeskAudio.Channel(input: false, devices: [device], id: 1, volume: 0.1, volumeKey: 1)
        let output = try XCTUnwrap(AudioEdit.Target(channel))
        var edit = AudioEdit()
        XCTAssertTrue(edit.write(0.9, for: output) { _ in true })
        XCTAssertNil(edit.owner)
        XCTAssertEqual(edit.displayedLevel(0.1, for: output), 0.9)
        channel.input = true
        XCTAssertEqual(edit.displayedLevel(0.1, for: try XCTUnwrap(AudioEdit.Target(channel))), 0.1)
        channel.input = false
        channel.devices[0].identity = "replacement"
        XCTAssertEqual(edit.displayedLevel(0.1, for: try XCTUnwrap(AudioEdit.Target(channel))), 0.1)
        XCTAssertEqual(edit.displayedLevel(0.1, for: nil), 0.1)
        XCTAssertFalse(edit.write(0.8, for: output) { _ in false })
        XCTAssertEqual(edit.displayedLevel(0.1, for: output), 0.1)
    }

    func testAudioUnavailableEmptyFixedAndUnverifiedAreDistinct() {
        var c = DeskAudio.Channel(input: true)
        XCTAssertEqual(c.availability, .noDevices)
        c.unavailable = true
        XCTAssertEqual(c.availability, .unavailable)
        c.unavailable = false
        c.devices = [.init(id: 43, name: "A", identity: "device")]
        XCTAssertEqual(c.availability, .disconnected)
        c.id = 43
        XCTAssertEqual(c.availability, .ready)
        XCTAssertNil(AudioEdit.Target(c))
        c.volume = 0
        c.volumeKey = 1
        XCTAssertNotNil(AudioEdit.Target(c))
        c.fixed = true
        XCTAssertNil(AudioEdit.Target(c))
        c.fixed = false
        c.unavailable = true
        XCTAssertNil(AudioEdit.Target(c))
        c.unavailable = false
        c.volume = .nan
        XCTAssertNil(AudioEdit.Target(c))
        c.volume = 1
        c.devices[0].identity = ""
        XCTAssertNil(AudioEdit.Target(c))
        c.devices[0].identity = nil
        XCTAssertNil(AudioEdit.Target(c))
        c.devices = []
        XCTAssertNil(AudioEdit.Target(c))
    }

    func testStorageDetailNeedsTheSelectedVolumeAndMountTogether() throws {
        var row = try XCTUnwrap(SystemPreview.sample.disks.first)
        row.url = URL(fileURLWithPath: "/Volumes/SyntheticA", isDirectory: true)
        let selected = try XCTUnwrap(MountedVolume(row))
        row.free = 1_000_000_000
        XCTAssertTrue(selected.matches(row))
        row.url = URL(fileURLWithPath: "/Volumes/SyntheticB", isDirectory: true)
        XCTAssertFalse(selected.matches(row))
        row.url = URL(fileURLWithPath: "/Volumes/SyntheticA", isDirectory: true)
        row.volumeID = "replacement"
        XCTAssertFalse(selected.matches(row))
        row.volumeID = nil
        XCTAssertNil(MountedVolume(row))
        row.volumeID = ""
        XCTAssertNil(MountedVolume(row))
    }

    func testObservedDurationIsOnlyShownForAnActiveInput() {
        var input = SensorPrivacy.Signal(active: true)
        XCTAssertEqual(input.observedTime, "00:00")
        input.seconds = 134.99
        XCTAssertEqual(input.observedTime, "02:14")
        input.seconds = 3605.1
        XCTAssertEqual(input.observedTime, "01:00:05")
        input.update(true, elapsed: 1200)
        XCTAssertEqual(input.observedTime, "00:00")
        for invalid: Double in [.nan, .infinity, -1] {
            input.seconds = invalid
            XCTAssertNil(input.observedTime)
        }
        input.update(nil, elapsed: 1)
        XCTAssertNil(input.observedTime)
        input.update(false, elapsed: 1)
        XCTAssertNil(input.observedTime)
    }
}

extension SensorTests {
    func testSpeedReadingsRejectBooleanFieldsAndPreserveTinyPositiveRates() throws {
        typealias Speed = SystemReadings.Speed
        for bad in ["false", "true", "-1", "null", "\"100\""] {
            XCTAssertNil(Speed.parse("{\"dl_throughput\":\(bad),\"ul_throughput\":42}"))
            XCTAssertNil(Speed.parse("{\"dl_throughput\":42,\"ul_throughput\":\(bad)}"))
        }
        let sample = try XCTUnwrap(Speed.parse(#"{"dl_throughput":1,"ul_throughput":0,"base_rtt":true}"#))
        XCTAssertNil(sample.latency)
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        // System follows the region even when the display language is different.
        let cases: [(OrbitLanguageChoice, String, String, String)] = [
            (.system, "en", "tr_TR", ","),
            (.system, "tr", "en_US", "."),
            (.english, "en", "tr_TR", "."),
            (.turkish, "tr", "en_US", ",")
        ]
        for (choice, language, region, separator) in cases {
            OrbitLanguage.snapshot = OrbitFormat(choice: choice, languages: [language], region: Locale(identifier: region))
            XCTAssertEqual(Speed.formatted(sample.down), "<0" + separator + "1")
            XCTAssertEqual(Speed.formatted(sample.up), "0")
            XCTAssertEqual(Speed.formatted(0.1), "0" + separator + "1")
            XCTAssertEqual(Speed.formatted(82.4), "82" + separator + "4")
        }
    }

    @MainActor func testStoppedAppUsageClearsAtMidnightWithoutAnotherReading() async throws {
        let tile = Tile(PanelID.cpu.record())
        let gate = MeterPowerGate(observe: false)
        let notices = NotificationCenter()
        let midnight = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        var now = midnight - 9
        var reads = 0
        let usage = ApplicationUsage(tile: tile, gate: gate, now: { now },
            sample: { reads += 1; return (false, "Example") }, activations: notices, changes: notices)
        let id = UUID()
        usage.observe(id, visible: true)
        XCTAssertEqual(reads, 0)
        usage.start()
        now = now + 5
        usage.stop()
        XCTAssertEqual(usage.day.total, 5)
        XCTAssertNotNil(tile.options["usageTimes"])
        let previous = reads
        now = midnight + 1
        notices.post(name: .NSCalendarDayChanged, object: nil)
        for _ in 0..<30 where usage.day.total > 0 { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(usage.day.date, midnight)
        XCTAssertEqual(usage.day.total, 0)
        XCTAssertNil(tile.options["usageTimes"])
        XCTAssertFalse(usage.tracking)
        XCTAssertEqual(previous, reads)
        usage.observe(id, visible: false)
    }

    @MainActor func testUsageDayIgnoresSleepAndHiddenIntervalsAcrossClients() {
        let tile = Tile(PanelID.cpu.record())
        let gate = MeterPowerGate(observe: false)
        let notices = NotificationCenter()
        var now = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000)) + 3600
        let usage = ApplicationUsage(tile: tile, gate: gate, now: { now },
            sample: { (false, "Example") }, activations: notices, changes: notices)
        let a = UUID(), b = UUID()
        usage.observe(a, visible: true)
        usage.observe(b, visible: true)
        usage.start()
        now = now + 2
        usage.observe(a, visible: false)
        now = now + 1
        usage.stop()
        XCTAssertEqual(usage.day.total, 3)
        usage.start()
        gate.suspend(true, reason: "sleep")
        now = now + 1200
        gate.suspend(false, reason: "sleep")
        usage.observe(b, visible: false)
        now = now + 5
        usage.observe(a, visible: true)
        now = now + 2
        usage.stop()
        XCTAssertEqual(usage.day.total, 5)
        usage.clear()
        XCTAssertNil(tile.options["usageTimes"])
        XCTAssertEqual(usage.day.total, 0)
        usage.observe(a, visible: false)
    }
}

extension SensorTests {
    @MainActor func testTrackingCalendarChangeIncludesOnlyTheNewDayAndNoDuplicateTime() async throws {
        let tile = Tile(PanelID.cpu.record())
        let notices = NotificationCenter()
        let midnight = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        var now = midnight - 3
        let usage = ApplicationUsage(tile: tile, gate: MeterPowerGate(observe: false), now: { now },
            sample: { (false, "Example") }, activations: notices, changes: notices)
        let id = UUID()
        usage.observe(id, visible: true)
        usage.start()
        now = midnight + 2
        notices.post(name: .NSCalendarDayChanged, object: nil)
        for _ in 0..<30 where usage.day.date < midnight { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(usage.day.date, midnight)
        XCTAssertEqual(usage.day.total, 2)
        now = now + 1
        usage.stop()
        XCTAssertEqual(usage.day.total, 3)
        usage.observe(id, visible: false)
    }
}

extension SensorTests {
    func testBatteryPowerKeepsOneMinuteOfTheSharedReadings() {
        var line = SensorTimeline()
        for step in 0...60 { line.append(["watts": step < 40 ? 90 : 5], at: Double(step) * 5, window: 300, maximumGap: 8) }
        let minute = line.recent(60)
        XCTAssertEqual(minute.window, 60)
        XCTAssertEqual(minute.measured("watts"), 60)
        XCTAssertEqual(minute.points.compactMap { $0.values["watts"] }.max(), 5)
        XCTAssertEqual(line.window, 300)
        XCTAssertEqual(minute.recent(300).points.count, minute.points.count)
        XCTAssertTrue(SensorTimeline().recent(10).points.isEmpty)
    }

    func testPackTemperatureIsReadOnlyIfTheLegacySensorIsAbsent() {
        var source=SystemReadings.Power()
        source.applyBattery(["Temperature":3200]) { XCTFail("unnecessary pack lookup");return [] }
        XCTAssertEqual(source.celsius,32)
        source.applyBattery(["Temperature":false]) { [["BatteryData":["Temperature":3189,"VirtualTemperature":3250]]] }
        XCTAssertEqual(source.celsius,31.89)
        XCTAssertEqual(source.heat?.source,.pack)
        source.applyBattery(["Temperature":Double.infinity]) {
            [["BatteryData":["Temperature":3001]],["BatteryData":["Temperature":3220]],["BatteryData":["Temperature":99000]]]
        }
        XCTAssertEqual(source.heat?.values,[30.01,32.20])
        XCTAssertEqual(source.celsius,32.2)
        source.applyBattery([:]) { [["BatteryData":["VirtualTemperature":3240]]] }
        XCTAssertEqual(source.heat?.source,.virtual)
        XCTAssertEqual(source.celsius,32.4)
        source.applyBattery([:]) { [["BatteryData":["Temperature":"3189"]]] }
        XCTAssertNil(source.celsius)
        source.hasBattery=false
        source.applyBattery(["Temperature":3400]) { XCTFail("No internal battery");return [] }
        XCTAssertNil(source.celsius)
    }

    /// A missing value is told by its age and never repeated as a reading of now.
    func testALostTemperatureIsNamedByItsAge() {
        let before=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=before}
        var timeline=SensorTimeline()
        for second in stride(from:0.0,through:130,by:5) {
            timeline.append(second<=10 ? ["heat.gpu":47.6,"heat.cpu":59]:["heat.cpu":59],at:second,window:300,maximumGap:8)
        }
        XCTAssertEqual(timeline.latest("heat.gpu")?.value,47.6)
        XCTAssertEqual(timeline.latest("heat.gpu")?.age,120)
        XCTAssertEqual(timeline.latest("heat.cpu")?.age,0)
        XCTAssertNil(timeline.latest("temperature"))
        OrbitLanguage.english=false
        XCTAssertEqual(SensorTemperature.last(timeline.latest("heat.gpu"),window:300),"Son okuma 2 dk önce · 47,6 °C")
        XCTAssertEqual(SensorTemperature.last(nil,window:300),"Son 5 dk içinde okuma yok")
        OrbitLanguage.english=true
        XCTAssertTrue(SensorTemperature.last(timeline.latest("heat.gpu"),window:300).hasPrefix("Last reading 2 min ago · 47"))
        timeline.append([:],at:400,window:300,maximumGap:8)
        XCTAssertNil(timeline.latest("heat.gpu"))
    }

    func testTemperatureHistoryDoesNotBridgeMissingOrDifferentSources() {
        var timeline=SensorTimeline()
        var source=SystemReadings.Power()
        for (index,input) in [3200,0,3300,0,0,3200].enumerated() {
            source.applyBattery(input == 0 ? [:]:["Temperature":input]) {
                index == 1 ? [["BatteryData":["Temperature":3190]]] : []
            }
            timeline.append(source.celsius.map{[source.temperatureKey:$0]} ?? [:],at:Double(index))
        }
        XCTAssertEqual(timeline.runs("temperature").map(\.count),[1,1,1])
        XCTAssertEqual(timeline.runs("temperature.pack").map(\.count),[1])
    }
}
