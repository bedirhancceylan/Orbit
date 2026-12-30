import AppKit
import ApplicationServices

// ax PROCESS dump | press TEXT | windows. A small accessibility client for the
// update rehearsal. It only talks to the named process.
func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var result: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
}
func words(_ element: AXUIElement) -> String {
    [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute]
        .compactMap { value(element, $0).map { String(describing: $0) } }.filter { !$0.isEmpty }.joined(separator: " | ")
}
func walk(_ element: AXUIElement, _ depth: Int, _ visit: (AXUIElement, Int) -> Bool) -> Bool {
    if depth > 40 { return false }
    if visit(element, depth) { return true }
    var children = (value(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    if depth == 0 {
        children += (value(element, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        if let extra = value(element, "AXExtrasMenuBar") { children.append(extra as! AXUIElement) }
    }
    return children.contains { walk($0, depth + 1, visit) }
}

let arguments = CommandLine.arguments
guard arguments.count >= 3 else { exit(2) }
print("trusted \(AXIsProcessTrusted())")
if arguments[2] == "windows" {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for row in list { print(row["kCGWindowOwnerName"] ?? "?", row["kCGWindowName"] ?? "", row["kCGWindowLayer"] ?? "", row["kCGWindowBounds"] ?? "") }
    exit(0)
}
guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == arguments[1] || $0.executableURL?.lastPathComponent == arguments[1] }) else {
    print("no process"); exit(3)
}
let root = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(root, 4)
if arguments[2] == "dump" {
    _ = walk(root, 0) { element, depth in print(String(repeating: " ", count: depth) + words(element).prefix(180)); return false }
} else {
    let wanted = arguments[3]
    let found = walk(root, 0) { element, _ in
        let role = value(element, kAXRoleAttribute) as? String ?? ""
        guard [kAXButtonRole, kAXMenuItemRole, "AXMenuBarItem"].contains(role), words(element).contains(wanted) else { return false }
        let status = AXUIElementPerformAction(element, kAXPressAction as CFString)
        print("pressed \(words(element)) \(status.rawValue)")
        return true
    }
    exit(found ? 0 : 4)
}
