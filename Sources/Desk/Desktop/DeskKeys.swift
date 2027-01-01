import AppKit

/// What the keys do on a card.
enum DeskKeys {
    /// A key that is still held presses nothing again. The button that was pressed may have made room for another one,
    /// and that one would get a press that nobody meant for it. Space is 49, Return 36 and on the number pad 76.
    static func ignores(repeated:Bool,code:UInt16,typing:Bool)->Bool {repeated && !typing && [49,36,76].contains(code)}
}
