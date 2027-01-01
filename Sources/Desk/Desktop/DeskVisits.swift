import AppKit
import Combine

extension Notification.Name {static let orbitVisited=Notification.Name("Orbit.Visited")}
extension NotificationCenter {
    /// Somebody turns to Orbit after work in another app: a window came to the front, or a card was clicked that left
    /// the keys where they were. What was changed meanwhile, for example a permission, is read again.
    var orbitVisits:Publishers.Merge<NotificationCenter.Publisher,NotificationCenter.Publisher> {
        publisher(for:NSApplication.didBecomeActiveNotification).merge(with:publisher(for:.orbitVisited))
    }
}

extension Desktop {
    @objc func anotherAppCame() {
        wasElsewhere=true
        DeskPanel.anotherAppCame()
    }
    /// A click on a card, maybe the first one since. A card that takes the keys makes Orbit active, which tells the same.
    func arrive(active:Bool) {
        guard wasElsewhere else{return}
        wasElsewhere=false
        if !active {NotificationCenter.default.post(name:.orbitVisited,object:self)}
    }
}
