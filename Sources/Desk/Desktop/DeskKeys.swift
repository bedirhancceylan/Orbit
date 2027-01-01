import Foundation

/// When a card takes the keys and what they do there. A card lies on the desktop and never comes to the front, so the
/// keys belong to another app until somebody clicks the card.
enum DeskKeys {
    /// With keyboard navigation every click brings them, so Tab goes on from there. Without it only a place that works
    /// with keys asks for them. A text field does not have to, AppKit sees to that.
    static func take(navigation:Bool,asked:Bool,key:Bool,covered:Bool,arranging:Bool)->Bool {
        (navigation || asked) && !key && !covered && !arranging
    }
    /// Nobody has come to the card, so none of its controls may look as if the next Space would press it.
    static func refuse(navigation:Bool,visited:Bool)->Bool {navigation && !visited}
    /// The app in front gets them back. While Orbit itself is there, its own windows share them.
    static func returns(front:Int32?,own:Int32)->Bool {front != nil && front != own}
    /// The app that comes back if a question on a card brings Orbit itself forward. Somebody who presses a card with a
    /// window of Orbit in front works there, and no app from an earlier press may come in front of that window.
    static func former(_ known:Int32?,front:Int32?,own:Int32,window:Bool)->Int32? {
        returns(front:front,own:own) ? front:window ? nil:known
    }
    /// A disk that sleeps or a second try answers much later. Somebody who has typed since the press works in another app
    /// by then, so what opens on the card leaves the keys there. Both are seconds that have passed.
    static func late(press:Double,key:Double)->Bool {key<press}
    enum Question {case stays, comesForward, quiet}
    /// A question or a file panel opens while another app is in front. Orbit comes forward for it. That would bring a
    /// catalog behind the windows of the other app along, and a card or a popover with the keys would lose its place.
    /// Then the window only takes the keys and Orbit stays where it is.
    static func question(away:Bool,keys:Bool,windows:Bool)->Question {
        !away ? .stays:keys || windows ? .quiet:.comesForward
    }
    enum Answered {case nothing, formerApp, window, release}
    /// The question has closed. Nothing happens if Orbit was in front before, or if somebody has gone to a third app.
    static func answered(front:Int32?,own:Int32,former:Int32?,keys:Bool)->Answered {
        guard let former,let front else{return .nothing}
        if front==own {return .formerApp}
        return front != former ? .nothing:keys ? .window:.release
    }
    /// A popover, a question or a file panel has closed. Without keyboard navigation nothing else on the card needs the
    /// keys, unless somebody went on to a text or a chart there.
    static func spare(navigation:Bool,key:Bool,open:Bool,focused:Bool,dragging:Bool)->Bool {
        !navigation && key && !open && !focused && !dragging
    }
    enum Escape {case stays, leavesText, goesBack}
    /// Esc on a card, once nothing on it had a use for it. A popover or a question closes first. With keyboard navigation
    /// Tab can go on from a text, so Esc only leaves the text. Without it nothing else on the card needs the keys.
    static func escape(open:Bool,typing:Bool,navigation:Bool)->Escape {
        open ? .stays:typing && navigation ? .leavesText:.goesBack
    }
    /// A key that is still held presses nothing again. The button that was pressed may have made room for another one,
    /// and that one would get a press that nobody meant for it. Space is 49, Return 36 and on the number pad 76.
    static func ignores(repeated:Bool,code:UInt16,typing:Bool)->Bool {repeated && !typing && [49,36,76].contains(code)}
}
