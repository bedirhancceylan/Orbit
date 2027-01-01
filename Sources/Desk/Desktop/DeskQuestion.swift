import AppKit

/// Every question and every file panel that Orbit opens as a window of its own goes through here. Somebody has asked for
/// it, and Return or Esc must never end up in the app in front instead. A window like that has the keys for certain only
/// while Orbit is in front, so Orbit comes there for it, and afterwards the app that was there before gets everything back.
@MainActor struct DeskQuestion {
    /// The app that was in front. Nil while that was Orbit itself, then nothing is given back.
    private let former:NSRunningApplication?
    /// The window of Orbit that had the keys, for example a card or a popover.
    private weak var holder:NSWindow?

    init(_ window:NSWindow) {
        let front=NSWorkspace.shared.frontmostApplication
        former=DeskKeys.returns(front:front?.processIdentifier,own:Self.own) ? front:nil
        holder=NSApp.keyWindow
        switch DeskKeys.question(away:former != nil,keys:holder != nil,windows:NSApp.windows.contains{$0.isVisible && $0.level == .normal && $0.canBecomeMain}) {
        case .stays:break
        case .comesForward:NSApp.activate(ignoringOtherApps:true)
        case .quiet:window.styleMask.insert(.nonactivatingPanel)
        }
    }
    func end() {
        let front=NSWorkspace.shared.frontmostApplication?.processIdentifier
        let held=holder.flatMap{$0.isVisible ? $0:nil}
        switch DeskKeys.answered(front:front,own:Self.own,former:former?.processIdentifier,keys:held != nil) {
        case .nothing:break
        case .formerApp:former?.activate(options:[])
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
    @MainActor @discardableResult func runInFront()->NSApplication.ModalResponse {DeskQuestion.run(window) {runModal()}}
}
extension NSSavePanel {
    @MainActor func runInFront()->NSApplication.ModalResponse {DeskQuestion.run(self) {runModal()}}
}
