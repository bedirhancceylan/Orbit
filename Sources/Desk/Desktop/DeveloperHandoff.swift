import AppKit

extension Desktop {
    // The read-only helper sees the last committed layout, not a just-started
    // timer or the 160 ms of coalesced edits. Recheck on the main thread.
    @MainActor func prepareForDeveloperUpdate() -> Bool {
        guard hasStarted, writable, !isDesktopIdle, !arranging, placement == nil,
              !panels.values.contains(where: { $0.hasDrag || $0.partOfDrag }),
              !items.contains(where: { tile in
                  let clock = ClockRun(tile.options)
                  return tile.timer.running || tile.timer.paused || tile.timer.ringing ||
                      clock.running || clock.offset > 0 || tile.options["interrupted"] == "1"
              }) else { return false }
        flush()
        return failure == nil
    }

    @MainActor func canTerminateForUpdate() -> Bool {
        guard allowReleaseHandoff() else {return false}
        let journal = URL.applicationSupportDirectory
            .appendingPathComponent("Orbit Developer Update/installation-transaction.json")
        guard FileManager.default.fileExists(atPath: journal.path),
              Bundle.main.bundleURL.path == "/Applications/Orbit.app" else { return true }
        return !NSApp.isActive && NSApp.modalWindow == nil && prepareForDeveloperUpdate()
    }
}
