import AppKit
import ApplicationServices

// The hands and the eyes of keys.py. For a disposable Mac only.
// state | mode | start APP | card PID | click X Y AWAYX AWAYY | right X Y | move X Y | drag X Y X Y | tap CODE [shift] |
// hold CODE SECONDS | type TEXT | item PID PATTERN | status PID | focus PID X Y W H | list PID X Y W H | place PID X Y W H | text PID | race PID SECONDS
// X Y W H is the card on the screen, for place the wanted window. Every answer is one line of JSON.
let words = CommandLine.arguments
func number(_ place: Int) -> Double { words.count > place ? Double(words[place]) ?? 0 : 0 }
func answer(_ value: Any) {
    let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data("{}".utf8)
    print(String(decoding: data, as: UTF8.self))
}

// MARK: Hands

func post(_ event: CGEvent?, _ pause: UInt32 = 40_000) {
    event?.post(tap: .cghidEventTap)
    usleep(pause)
}
func key(_ code: Int, down: Bool, again: Bool = false, shift: Bool = false) -> CGEvent? {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)
    event?.flags = shift ? .maskShift : []
    if again { event?.setIntegerValueField(.keyboardEventAutorepeat, value: 1) }
    return event
}
func mouse(_ type: CGEventType, _ point: CGPoint, _ button: CGMouseButton = .left) -> CGEvent? {
    let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
    if type != .mouseMoved { event?.setIntegerValueField(.mouseEventClickState, value: 1) }
    return event
}

// MARK: Eyes

func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var result: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
}
func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
    guard let found = value(parent, name), CFGetTypeID(found) == AXUIElementGetTypeID() else { return nil }
    return (found as! AXUIElement)
}
func text(_ element: AXUIElement, _ name: String) -> String {
    guard let found = value(element, name), CFGetTypeID(found) != AXUIElementGetTypeID() else { return "" }
    return String(describing: found).replacingOccurrences(of: "\n", with: " ")
}
func frame(_ element: AXUIElement) -> CGRect {
    var point = CGPoint.zero, size = CGSize.zero
    if let place = value(element, kAXPositionAttribute) { AXValueGetValue(place as! AXValue, .cgPoint, &point) }
    if let extent = value(element, kAXSizeAttribute) { AXValueGetValue(extent as! AXValue, .cgSize, &size) }
    return CGRect(origin: point, size: size)
}
/// An element that is not drawn has an endless frame, and an endless number ends the program.
func whole(_ value: CGFloat) -> Int { value.isFinite ? Int(min(99_999, max(-99_999, value))) : -99_999 }
func children(_ element: AXUIElement) -> [AXUIElement] { (value(element, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
func describe(_ element: AXUIElement) -> [String: Any] {
    let box = frame(element)
    let name = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute].map { text(element, $0) }.filter { !$0.isEmpty }
    return ["role": text(element, kAXRoleAttribute), "name": name.joined(separator: " | "), "help": text(element, kAXHelpAttribute),
            "enabled": (value(element, kAXEnabledAttribute) as? Bool) ?? true, "focused": (value(element, kAXFocusedAttribute) as? Bool) ?? false,
            "x": whole(box.minX), "y": whole(box.minY), "w": whole(box.width), "h": whole(box.height)]
}
func near(_ a: CGRect, _ b: CGRect) -> Bool {
    abs(a.minX - b.minX) < 4 && abs(a.minY - b.minY) < 4 && abs(a.width - b.width) < 4 && abs(a.height - b.height) < 4
}
/// The window of the card. A panel of an app without a Dock icon may be missing in the list of windows, a point in it is not.
func window(_ app: AXUIElement, _ card: CGRect) -> AXUIElement? {
    let known = ((value(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []) + children(app)
    if let found = known.first(where: { near(frame($0), card) }) { return found }
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(app, Float(card.midX), Float(card.midY), &hit) == .success, var top = hit else { return nil }
    while let parent = element(top, kAXParentAttribute), text(parent, kAXRoleAttribute) != kAXApplicationRole { top = parent }
    return top
}
func walk(_ element: AXUIElement, _ depth: Int = 0, _ visit: (AXUIElement) -> Void) {
    guard depth < 50 else { return }
    visit(element)
    children(element).forEach { walk($0, depth + 1, visit) }
}
func target() -> (app: AXUIElement, card: CGRect) {
    let app = AXUIElementCreateApplication(pid_t(number(2)))
    AXUIElementSetMessagingTimeout(app, 3)
    return (app, CGRect(x: number(3), y: number(4), width: number(5), height: number(6)))
}

switch words.count > 1 ? words[1] : "" {
case "state":
    answer(["sees": AXIsProcessTrusted(), "presses": CGPreflightPostEventAccess(), "navigation": NSApplication.shared.isFullKeyboardAccessEnabled,
            "front": NSWorkspace.shared.frontmostApplication?.localizedName ?? ""])
case "mode":
    // The largest plain mode up to 1920 x 1200. It stays for the session.
    let display = CGMainDisplayID()
    let modes = (CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] ?? []).filter { $0.width <= 1920 && $0.height <= 1200 && $0.isUsableForDesktopGUI() }
    guard let best = modes.max(by: { $0.width * $0.height < $1.width * $1.height }) else { answer(["width": 0]); exit(0) }
    var change: CGDisplayConfigRef?
    CGBeginDisplayConfiguration(&change)
    CGConfigureDisplayWithDisplayMode(change, display, best, nil)
    answer(["width": best.width, "height": best.height, "result": Int(CGCompleteDisplayConfiguration(change, .forSession).rawValue)])
case "start":
    // The same event macOS sends when it opens an app at login: the card comes, the catalog stays closed.
    let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil,
                                       returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
    let options = NSWorkspace.OpenConfiguration()
    options.activates = false
    options.appleEvent = event
    let done = DispatchSemaphore(value: 0)
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: words[2]), configuration: options) { _, error in
        answer(["error": error.map { String(describing: $0) } ?? ""])
        done.signal()
    }
    _ = done.wait(timeout: .now() + 30)
case "card":
    // One card at a time. Its shadow is a larger window of its own, and everything else of Orbit has another size.
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    // A panel for files is drawn by a program of its own.
    var cards: [CGRect] = [], others: [String] = []
    for row in all where row[kCGWindowOwnerPID as String] as? Int == Int(number(2)) || (row[kCGWindowOwnerName as String] as? String ?? "").contains("Open and Save Panel") {
        guard let box = (row[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { continue }
        if (310...330).contains(box.width), (160...330).contains(box.height) { cards.append(box) }
        else if box.width > 90, box.height > 70 { others.append("\(Int(box.width))x\(Int(box.height))") }
    }
    let box = cards.first ?? .zero
    answer(["cards": cards.count, "others": others, "boxes": cards.map { [Int($0.minX), Int($0.minY), Int($0.width), Int($0.height)] }, "x": Int(box.minX), "y": Int(box.minY), "w": Int(box.width), "h": Int(box.height)])
case "click":
    let point = CGPoint(x: number(2), y: number(3))
    post(mouse(.mouseMoved, point), 120_000)
    post(mouse(.leftMouseDown, point), 70_000)
    post(mouse(.leftMouseUp, point), 70_000)
    // A pointer that stays over the card stops the time of its messages and lights its buttons.
    post(mouse(.mouseMoved, CGPoint(x: number(4), y: number(5))))
    answer([:] as [String: Any])
case "right":
    // The pointer stays, or the menu that comes would follow it.
    let point = CGPoint(x: number(2), y: number(3))
    post(mouse(.mouseMoved, point), 120_000)
    post(mouse(.rightMouseDown, point, .right), 70_000)
    post(mouse(.rightMouseUp, point, .right), 70_000)
    answer([:] as [String: Any])
case "move":
    for step in 0..<3 { post(mouse(.mouseMoved, CGPoint(x: number(2) + Double(step), y: number(3)))) }
    answer([:] as [String: Any])
case "item":
    // The open menu of the app is asked line by line what lies there.
    let app = target().app, wanted = words.count > 3 ? words[3] : ""
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var names: [String] = [], found: [String: Any] = [:]
    for row in all where row[kCGWindowOwnerPID as String] as? Int == Int(number(2)) && row[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow)) {
        guard found.isEmpty, let box = (row[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { continue }
        for y in stride(from: box.minY + 4, to: box.maxY, by: 5) where found.isEmpty {
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(app, Float(box.minX + 40), Float(y), &hit) == .success, let hit else { continue }
            let line = describe(hit), name = line["name"] as? String ?? ""
            guard line["role"] as? String == kAXMenuItemRole, !name.isEmpty else { continue }
            if names.last != name { names.append(name) }
            if name.range(of: wanted, options: [.regularExpression, .caseInsensitive]) != nil { found = line }
        }
    }
    found["seen"] = names
    answer(found)
case "status":
    // The sign of the app in the menu bar.
    let bar = element(target().app, "AXExtrasMenuBar")
    answer(bar.flatMap { children($0).first }.map(describe) ?? [:])
case "drag":
    let from = CGPoint(x: number(2), y: number(3)), to = CGPoint(x: number(4), y: number(5))
    post(mouse(.mouseMoved, from), 120_000)
    post(mouse(.leftMouseDown, from), 70_000)
    for step in 1...12 {
        let share = Double(step) / 12
        post(mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)), 30_000)
    }
    post(mouse(.leftMouseUp, to), 70_000)
    answer([:] as [String: Any])
case "tap":
    let shift = words.count > 3 && words[3] == "shift"
    post(key(Int(number(2)), down: true, shift: shift))
    post(key(Int(number(2)), down: false, shift: shift))
    answer([:] as [String: Any])
case "hold":
    // What a keyboard sends while a finger rests on a key: one press, repeated presses, one release.
    let code = Int(number(2)), end = Date().addingTimeInterval(number(3))
    post(key(code, down: true), 400_000)
    var count = 0
    while Date() < end {
        post(key(code, down: true, again: true), 80_000)
        count += 1
    }
    post(key(code, down: false))
    answer(["repeats": count])
case "type":
    for letter in words[2] {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: Array(String(letter).utf16))
            post(event)
        }
    }
    answer([:] as [String: Any])
case "focus":
    let (app, card) = target()
    var owner = pid_t(0), from = "app", first = element(app, kAXFocusedUIElementAttribute)
    // An app that is not in front may keep silent. The whole Mac knows who gets the keys.
    if first == nil, let other = element(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute),
       AXUIElementGetPid(other, &owner) == .success, owner == pid_t(number(2)) { (first, from) = (other, "the whole Mac") }
    var row = first.map(describe) ?? ["role": "", "name": ""]
    row["from"] = first == nil ? "nothing" : from
    func nameless(_ row: [String: Any]) -> Bool { (row["name"] as? String ?? "").isEmpty }
    // The app may only name the view around the control. Then the control says so itself.
    if nameless(row) {
        walk(window(app, card) ?? first ?? app) {
            guard (value($0, kAXFocusedAttribute) as? Bool) == true else { return }
            let inner = describe($0)
            if !nameless(inner) { row = inner; row["from"] = "element" }
        }
    }
    // Words that hold the keyboard can be a group around their text. The whole card is none.
    if nameless(row), let first, !near(frame(first), card), frame(first).width < card.width + 4 {
        var parts: [String] = []
        walk(first) { if parts.count < 4, let name = describe($0)["name"] as? String, !name.isEmpty { parts.append(name) } }
        row["name"] = parts.joined(separator: " | ")
        row["from"] = "group"
    }
    row["key"] = element(app, kAXFocusedWindowAttribute).map { near(frame($0), card) } ?? false
    answer(row)
case "place":
    let (app, wanted) = target()
    var point = wanted.origin, size = wanted.size, done = false
    if let first = (value(app, kAXWindowsAttribute) as? [AXUIElement])?.first, let place = AXValueCreate(.cgPoint, &point), let extent = AXValueCreate(.cgSize, &size) {
        AXUIElementSetAttributeValue(first, kAXSizeAttribute as CFString, extent)
        done = AXUIElementSetAttributeValue(first, kAXPositionAttribute as CFString, place) == .success
    }
    answer(["done": done])
case "text":
    // What was typed into the other app.
    var found: String?
    walk(target().app) { if found == nil, text($0, kAXRoleAttribute) == kAXTextAreaRole { found = value($0, kAXValueAttribute) as? String ?? "" } }
    answer(["there": found != nil, "text": found ?? ""])
case "race":
    // Types a letter every few milliseconds until one lands in the other app. `at` is the time of the first one.
    let app = target().app, end = Date().addingTimeInterval(number(3))
    var page: AXUIElement?
    walk(app) { if page == nil, text($0, kAXRoleAttribute) == kAXTextAreaRole { page = $0 } }
    func length() -> Int { page.flatMap { value($0, kAXValueAttribute) as? String }?.count ?? 0 }
    let before = length()
    var at = 0.0
    while at == 0, Date() < end {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: Array("k".utf16))
            post(event, 6_000)
        }
        if length() > before { at = Date().timeIntervalSince1970 }
    }
    answer(["at": at])
case "list":
    let (app, card) = target()
    var rows: [[String: Any]] = []
    if let top = window(app, card) {
        walk(top) {
            guard rows.count < 400 else { return }
            let row = describe($0)
            if "\(row["name"] ?? "")" != "" || "\(row["help"] ?? "")" != "" { rows.append(row) }
        }
    }
    // If the tree says nothing, every place of the card is asked what lies there.
    if rows.count < 2 {
        var known = Set<String>()
        for y in stride(from: card.minY + 8, to: card.maxY, by: 14) {
            for x in stride(from: card.minX + 8, to: card.maxX, by: 14) {
                var hit: AXUIElement?
                guard AXUIElementCopyElementAtPosition(app, Float(x), Float(y), &hit) == .success, let hit else { continue }
                let row = describe(hit)
                if let name = row["name"] as? String, !name.isEmpty, known.insert("\(name) \(row["x"] ?? 0) \(row["y"] ?? 0)").inserted { rows.append(row) }
            }
        }
    }
    answer(rows)
default:
    exit(2)
}
