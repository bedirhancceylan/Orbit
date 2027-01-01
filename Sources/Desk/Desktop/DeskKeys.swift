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
    /// A key that is still held presses nothing again. The button that was pressed may have made room for another one,
    /// and that one would get a press that nobody meant for it. Space is 49, Return 36 and on the number pad 76.
    static func ignores(repeated:Bool,code:UInt16,typing:Bool)->Bool {repeated && !typing && [49,36,76].contains(code)}
}
