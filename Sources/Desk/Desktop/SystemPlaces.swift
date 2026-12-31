import AppKit

/// Widgets of macOS on the desktop. Their windows stand one level above Orbit's
/// cards, so a card below one of them would be hidden. Places of windows need no
/// permission, only their names and pictures would.
enum SystemPlaces {
    /// macOS keeps a margin around each widget inside its window.
    static let margin: CGFloat = 8
    static let level = Int(CGWindowLevelForKey(.desktopIconWindow)) + 2
    /// The gallery stands above everything while a person edits widgets.
    static let galleryLevel = 20

    /// From the upper left corner of the main display, as the list has them, to
    /// the lower left corner that windows use.
    static func rects(_ windows: [[String: Any]], owner: pid_t, height: CGFloat) -> [CGRect] {
        windows.compactMap { row in
            guard row[kCGWindowOwnerPID as String] as? pid_t == owner, row[kCGWindowLayer as String] as? Int == level,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary, let box = CGRect(dictionaryRepresentation: bounds) else { return nil }
            let rect = box.insetBy(dx: margin, dy: margin)
            guard rect.width >= 80, rect.height >= 80 else { return nil }
            return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
        }
    }
    @MainActor static func current() -> [CGRect] {
        guard let owner = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first?.processIdentifier,
              let height = NSScreen.screens.first?.frame.maxY,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return rects(windows, owner: owner, height: height)
    }
}
