import AppKit
// desk mode | desk start APP | desk windows PID
let words = CommandLine.arguments
switch words.count > 1 ? words[1] : "" {
case "mode":
    // The largest plain mode up to 1920 x 1080, so that every card of the measurement fits.
    let display = CGMainDisplayID()
    let modes = (CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] ?? []).filter { $0.width <= 1920 && $0.height <= 1200 && $0.isUsableForDesktopGUI() }
    if let best = modes.max(by: { $0.width * $0.height < $1.width * $1.height }) {
        // A mode that a program sets for itself ends with the program. This one stays for the session.
        var change: CGDisplayConfigRef?
        CGBeginDisplayConfiguration(&change)
        CGConfigureDisplayWithDisplayMode(change, display, best, nil)
        let result = CGCompleteDisplayConfiguration(change, .forSession)
        print("display", best.width, best.height, "result", result.rawValue)
    }
case "start":
    // The same event macOS sends when it opens an app at login: the cards come, the catalog stays closed.
    let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil,
                                       returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
    let options = NSWorkspace.OpenConfiguration()
    options.activates = false
    options.appleEvent = event
    let done = DispatchSemaphore(value: 0)
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: words[2]), configuration: options) { _, error in
        if let error { print("start failed", error) }
        done.signal()
    }
    _ = done.wait(timeout: .now() + 30)
case "windows":
    let owner = Int(words[2]) ?? 0, screen = CGDisplayBounds(CGMainDisplayID())
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var inside = 0, outside = 0, large: [String] = []
    for window in all where window[kCGWindowOwnerPID as String] as? Int == owner {
        guard let box = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), box.width > 90, box.height > 70 else { continue }
        if box.width > 500 || box.height > 500 { large.append("\(Int(box.width))x\(Int(box.height))") }
        else if screen.contains(box) { inside += 1 } else { outside += 1 }
    }
    print("cards \(inside) inside, \(outside) cut off, large \(large.joined(separator: " "))")
default:
    exit(2)
}
