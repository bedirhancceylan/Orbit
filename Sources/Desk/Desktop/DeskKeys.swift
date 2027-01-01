import AppKit

/// When a card takes the keys and when it gives them back. A card lies on the desktop and never comes to the front,
/// so the keys belong to another app until somebody clicks the card.
enum DeskKeys {
    /// Without keyboard navigation only a text field needs them, and AppKit sees to that.
    static func take(navigation:Bool,key:Bool,covered:Bool,arranging:Bool)->Bool {
        navigation && !key && !covered && !arranging
    }
    /// Nobody has come to the card, so none of its controls may look as if the next Space would press it.
    static func refuse(navigation:Bool,visited:Bool)->Bool {navigation && !visited}
    /// A key that is still held presses nothing again. The button that was pressed may have made room for another one,
    /// and that one would get a press that nobody meant for it. Space is 49, Return 36 and on the number pad 76.
    static func ignores(repeated:Bool,code:UInt16,typing:Bool)->Bool {repeated && !typing && [49,36,76].contains(code)}
    /// While Orbit is in front itself, there is no other app to give them to.
    static func giveBack(navigation:Bool,key:Bool,active:Bool)->Bool {navigation && key && !active}
    /// A card that was only moved lets somebody type on in the other app.
    static func giveBack(borrowed:Bool,key:Bool,active:Bool)->Bool {borrowed && key && !active}
}

/// An empty panel that takes the keys over and goes at once. macOS then gives them to the app in front. The card
/// itself would have to leave the screen for that.
final class KeyReturn:NSPanel {
    /// True for this moment, so that no other card steps in.
    private(set) static var running=false
    override var canBecomeKey:Bool {true}
    static func run() {
        guard !running else{return}
        running=true
        defer {running=false}
        let panel=KeyReturn(contentRect:CGRect(x:0,y:0,width:1,height:1),styleMask:[.borderless,.nonactivatingPanel],
                            backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        panel.hidesOnDeactivate=false
        panel.ignoresMouseEvents=true
        panel.alphaValue=0
        panel.collectionBehavior=[.canJoinAllSpaces,.ignoresCycle]
        panel.makeKeyAndOrderFront(nil)
        panel.orderOut(nil)
        panel.close()
    }
}
