import AppKit
import ApplicationServices

// look PROCESS dump | find TEXT | button TEXT | press TEXT | show TEXT. Prints what accessibility knows
// about one process, with places. For a disposable Mac only.
let arguments = CommandLine.arguments
guard arguments.count >= 3 else { exit(2) }
func value(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var result: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
}
func words(_ element: AXUIElement) -> String {
    [kAXRoleAttribute, kAXSubroleAttribute, kAXIdentifierAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXHelpAttribute]
        .compactMap { value(element, $0).map { String(describing: $0).replacingOccurrences(of: "\n", with: " ") } }.filter { !$0.isEmpty }.joined(separator: " | ")
}
func frame(_ element: AXUIElement) -> CGRect {
    var point = CGPoint.zero, size = CGSize.zero
    if let place = value(element, kAXPositionAttribute) { AXValueGetValue(place as! AXValue, .cgPoint, &point) }
    if let extent = value(element, kAXSizeAttribute) { AXValueGetValue(extent as! AXValue, .cgSize, &size) }
    return CGRect(origin: point, size: size)
}
var visited = 0
func walk(_ element: AXUIElement, _ depth: Int, _ visit: (AXUIElement, Int) -> Bool) -> Bool {
    visited += 1
    if depth > 40 || visited > 6000 { return false }
    if visit(element, depth) { return true }
    var children = (value(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    if depth == 0 {
        children += (value(element, kAXWindowsAttribute) as? [AXUIElement]) ?? []
        if let extra = value(element, "AXExtrasMenuBar") { children.append(extra as! AXUIElement) }
        if let focused = value(element, kAXFocusedUIElementAttribute) { children.append(focused as! AXUIElement) }
    }
    if let menu = value(element, kAXShownMenuUIElementAttribute) { children.append(menu as! AXUIElement) }
    return children.contains { walk($0, depth + 1, visit) }
}
func describe(_ element: AXUIElement) -> String {
    let box = frame(element)
    return "[\(Int(box.midX)) \(Int(box.midY)) · \(Int(box.width))×\(Int(box.height))] " + words(element).prefix(220)
}
guard let app = NSWorkspace.shared.runningApplications.first(where: {
    $0.executableURL?.lastPathComponent == arguments[1] || $0.localizedName == arguments[1] || $0.bundleIdentifier == arguments[1]
}) else { print("no process"); exit(3) }
let root = AXUIElementCreateApplication(app.processIdentifier)
AXUIElementSetMessagingTimeout(root, 4)
switch arguments[2] {
case "show":
    let found = walk(root, 0) { element, _ in
        guard words(element).localizedCaseInsensitiveContains(arguments[3]) else { return false }
        return AXUIElementPerformAction(element, "AXScrollToVisible" as CFString) == .success
    }
    exit(found ? 0 : 4)
case "find", "press", "button":
    let wanted = arguments[3], press = arguments[2] == "press"
    let found = walk(root, 0) { element, _ in
        guard words(element).localizedCaseInsensitiveContains(wanted), frame(element).width > 4,
              arguments[2] != "button" || [kAXButtonRole, "AXLink"].contains(value(element, kAXRoleAttribute) as? String ?? "") else { return false }
        if press {
            var names: CFArray?
            AXUIElementCopyActionNames(element, &names)
            guard ((names as? [String]) ?? []).contains(kAXPressAction) else { return false }
            print("pressed", describe(element), AXUIElementPerformAction(element, kAXPressAction as CFString).rawValue)
        } else {
            let box = frame(element)
            print(Int(box.midX), Int(box.midY))
        }
        return true
    }
    exit(found ? 0 : 4)
default:
    print("trusted \(AXIsProcessTrusted())")
    _ = walk(root, 0) { element, depth in print(String(repeating: " ", count: depth) + describe(element)); return false }
}
