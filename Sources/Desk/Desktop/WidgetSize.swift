import CoreGraphics

/// The only two sizes of a card. Every width is the same, so cards line up in
/// columns without a grid. Faces take their room from here and never carry a
/// size of their own.
enum WidgetSize: String, CaseIterable, Sendable {
    case wide, square

    static let width: CGFloat = 320
    var height: CGFloat { self == .wide ? 168 : 320 }
    var size: CGSize { .init(width: Self.width, height: height) }

    /// Shared by the surface, the shadow, the selection and the catalog.
    static let radius: CGFloat = 36
    /// Space between the edge and the content of a card.
    static let inset: CGFloat = 16
    static let buttonHeight: CGFloat = 32
    static let symbol: CGFloat = 15

    /// The room that a face can fill.
    var content: CGSize { .init(width: Self.width - 2 * Self.inset, height: height - 2 * Self.inset) }

    /// Panels and their artwork are drawn on a sheet that is 252 points wide.
    /// The sheet fills the card, and its text grows with it.
    static let sheetWidth: CGFloat = 252
    static let sheetZoom = width / sheetWidth
    var sheet: CGSize { .init(width: Self.sheetWidth, height: height / Self.sheetZoom) }

    static func of(_ size: CGSize) -> WidgetSize? { allCases.first { $0.size == size } }
}
