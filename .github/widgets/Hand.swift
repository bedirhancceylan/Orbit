import AppKit

// hand right X Y | click X Y | drag X Y X Y | wheel X Y STEPS | type TEXT | key CODE | list. For a disposable Mac only.
let a = CommandLine.arguments
func post(_ event: CGEvent?) { event?.post(tap: .cghidEventTap); usleep(60_000) }
switch a.count > 1 ? a[1] : "" {
case "right", "click":
    let point = CGPoint(x: Double(a[2])!, y: Double(a[3])!), right = a[1] == "right"
    post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left))
    post(CGEvent(mouseEventSource: nil, mouseType: right ? .rightMouseDown : .leftMouseDown, mouseCursorPosition: point, mouseButton: right ? .right : .left))
    post(CGEvent(mouseEventSource: nil, mouseType: right ? .rightMouseUp : .leftMouseUp, mouseCursorPosition: point, mouseButton: right ? .right : .left))
case "drag":
    let from = CGPoint(x: Double(a[2])!, y: Double(a[3])!), to = CGPoint(x: Double(a[4])!, y: Double(a[5])!)
    post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: from, mouseButton: .left))
    post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: from, mouseButton: .left))
    for step in 1...10 {
        let share = Double(step) / 10
        post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share), mouseButton: .left))
    }
    post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: to, mouseButton: .left))
case "wheel":
    post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: Double(a[2])!, y: Double(a[3])!), mouseButton: .left))
    let steps = Int32(a[4])!
    for _ in 0..<abs(steps) { post(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: steps.signum() * 40, wheel2: 0, wheel3: 0)) }
case "type":
    for c in a[2] {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: Array(String(c).utf16))
            post(event)
        }
    }
case "key":
    for down in [true, false] { post(CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(a[2])!, keyDown: down)) }
default:
    let rows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
    for row in rows {
        let box = row["kCGWindowBounds"] as? [String: Double] ?? [:], owner = row["kCGWindowOwnerName"] as? String ?? "?"
        guard (box["Width"] ?? 0) > 60, (box["Height"] ?? 0) > 60 else { continue }
        print(owner, "|", row["kCGWindowName"] ?? "", "| layer", row["kCGWindowLayer"] ?? "", "| on", row["kCGWindowIsOnscreen"] ?? 0,
              "| alpha", row["kCGWindowAlpha"] ?? "", "|", box["X"] ?? 0, box["Y"] ?? 0, box["Width"] ?? 0, box["Height"] ?? 0)
    }
}
