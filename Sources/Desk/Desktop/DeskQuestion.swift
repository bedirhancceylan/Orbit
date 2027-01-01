import AppKit

/// Every question and every file panel that Orbit opens as a window of its own goes through here. Somebody has asked for
/// it, and Return or Esc must never end up in the app in front instead. A window like that has the keys for certain only
/// while Orbit is in front, so Orbit comes there for it, and afterwards the app that was there before gets everything back.
@MainActor final class DeskQuestion {
    /// The app that was in front. Nil while that was Orbit itself, then nothing is given back.
    private let former:NSRunningApplication?
    /// The window of Orbit that had the keys, for example a card or a popover.
    private weak var holder:NSWindow?
    /// The app in front, and the ways to change that. A test sets its own.
    static var front:@MainActor ()->NSRunningApplication? = {NSWorkspace.shared.frontmostApplication}
    static var active:@MainActor ()->Bool = {NSApp.isActive}
    static var forward:@MainActor ()->Void = {NSApp.activate(ignoringOtherApps:true)}
    static var back:@MainActor (NSRunningApplication)->Void = {_=$0.activate(options:[])}
    /// The catalog or another ordinary window of Orbit, no card and no panel.
    static var windowsOpen:Bool {NSApp.windows.contains{$0.isVisible && $0.level == .normal && $0.canBecomeMain}}
    /// It has closed and gives everything back with the next turn. What the answer opens comes first.
    private static var due:DeskQuestion?
    /// It has given everything back and looks for a moment whether that has arrived.
    private static weak var watched:DeskQuestion?
    private var ended=0.0
    /// Seconds since somebody pressed the mouse, in any app. A test sets its own.
    static var sinceClick:@MainActor ()->Double = {
        [CGEventType.leftMouseDown,.rightMouseDown,.otherMouseDown].map {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:$0)
        }.min() ?? .infinity
    }

    init(_ window:NSWindow) {
        let front=Self.front(),away=DeskKeys.returns(front:front?.processIdentifier,own:Self.own)
        // A question that follows another one gives back what the first one has found.
        former=away ? front:Self.due?.former
        holder=Self.due?.holder ?? NSApp.keyWindow
        Self.due=nil
        Self.watched=nil
        switch DeskKeys.question(away:away,keys:holder != nil,windows:Self.windowsOpen) {
        case .stays:break
        case .comesForward:Self.forward()
        case .quiet:
            window.styleMask.insert(.nonactivatingPanel)
            // A question is told so only after it was made. If it has no keys then, Return would go to the app in front,
            // and that is worse than a catalog that comes along.
            guard !(window is NSSavePanel) else{return}
            DispatchQueue.main.asyncAfter(deadline:.now()+0.2) {[weak window] in
                if window?.isVisible==true,!Self.active() {Self.forward()}
            }
        }
    }
    /// SwiftUI opens the question of a card itself. Its window can bring Orbit forward all the same, and the card knows
    /// which app was there before.
    static func giveBack(to app:Int32) {
        if let former=NSRunningApplication(processIdentifier:app) {DeskQuestion(former:former).end()}
    }
    private init(former:NSRunningApplication) {self.former=former}
    func end() {
        Self.due=self
        ended=ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.async {self.giveBack()}
    }
    /// The answer has opened the catalog. Orbit stays in front with it.
    nonisolated static func stays() {MainActor.assumeIsolated {due=nil;watched=nil}}
    /// Something opens on a card next and has the keys by right.
    static func lookAway() {due=nil;watched=nil}
    private func giveBack() {
        guard Self.due===self else{return}
        Self.due=nil
        guard (NSApp.keyWindow as? DeskPanel)?.needsKeys != true else{return}
        // A contextual menu may briefly make the mouse-only card key.
        // Preserve real editors, keyboard navigation and other windows.
        let held=holder.flatMap { window -> NSWindow? in
            guard window.isVisible else{return nil}
            if let card=window as? DeskPanel,former != nil,!DeskPanel.navigation(),!card.needsKeys {return nil}
            return window
        }
        handOver(held)
        guard former != nil,held==nil else{return}
        Self.watched=self
        look(5)
    }
    /// Once is not always enough. The window of a question leaves with an animation, and a card can become the key window
    /// after it although the other app is in front by then. So this looks again for half a second. It takes nothing from
    /// somebody who has clicked meanwhile, and nothing from another window of Orbit.
    private func look(_ times:Int) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.1) {
            guard Self.watched===self else{return}
            let key=NSApp.keyWindow
            let elapsed=ProcessInfo.processInfo.systemUptime-self.ended
            let front=Self.front()?.processIdentifier
            guard times>0,!NSWorkspace.shared.isVoiceOverEnabled,
                  key==nil || (key as? DeskPanel)?.needsKeys==false,
                  front==Self.own || front==self.former?.processIdentifier,
                  min(Self.sinceClick(),DeskPanel.sinceKey())>=elapsed else{Self.watched=nil;return}
            if Self.active() {self.handOver(nil)}
            self.look(times-1)
        }
    }
    private func handOver(_ held:NSWindow?) {
        let front=Self.front()?.processIdentifier
        switch DeskKeys.answered(front:front,own:Self.own,former:former?.processIdentifier,keys:held != nil) {
        case .nothing:break
        case .formerApp:if let former {Self.back(former)}
        case .window:held?.makeKey()
        case .release:DeskPanel.release()
        }
    }
    private static var own:Int32 {ProcessInfo.processInfo.processIdentifier}
    fileprivate static func run(_ window:NSWindow,_ modal:@MainActor ()->NSApplication.ModalResponse)->NSApplication.ModalResponse {
        let question=DeskQuestion(window)
        defer {question.end()}
        return modal()
    }
}
extension NSAlert {
    /// Some callers only know by themselves that they stand on the main thread. Any other one ends here.
    @discardableResult nonisolated func runInFront()->NSApplication.ModalResponse {
        .init(rawValue:MainActor.assumeIsolated {DeskQuestion.run(window) {runModal()}.rawValue})
    }
}
extension NSSavePanel {
    nonisolated func runInFront()->NSApplication.ModalResponse {
        .init(rawValue:MainActor.assumeIsolated {DeskQuestion.run(self) {runModal()}.rawValue})
    }
}
