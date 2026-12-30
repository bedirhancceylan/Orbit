import SwiftUI

extension CatalogEntry {
    init(_ tile:Tile) {
        if let design=tile.inkDesign {self = .ink(design)}
        else if let panel=tile.panel {self = .panel(panel)}
        else {self = .tool(tile.kind)}
    }
}

extension Tile {
    /// The options that select a face. Everything else belongs to the person
    /// using the card and never reaches an example.
    static let faceOptions:Set<String>=["orbitInk","orbitMode","orbitLens","orbitGap"]

    /// An inert copy with the same face, size and material. It has no desktop,
    /// no user content and no running timer.
    var example:Tile {
        var row=Record(kind:kind,finish:finish,accent:accent,options:options.filter{Self.faceOptions.contains($0.key)})
        row.panel=panel
        row.compact=compact
        let copy=Tile(row,preview:true,example:true)
        if panel == .timer,inkDesign != nil {copy.timer.configure(seconds:1500)}
        return copy
    }
}

extension View {
    /// A preview takes no clicks. An example keeps its enabled look, because
    /// the card it stands for is not dimmed either.
    func inert(_ tile:Tile)->some View {
        disabled(tile.isPreview && !tile.showsExample)
            .allowsHitTesting(!tile.isPreview)
    }
    /// Keeps the keyboard out of the text of an example.
    func textEntry()->some View {modifier(ExampleText())}
}

private struct ExampleText:ViewModifier {
    @Environment(\.cardExample) private var example
    func body(content:Content)->some View {content.disabled(example)}
}

/// The one view behind the catalog, the detail view and the design tests. It
/// mounts the card that lands on the desktop. Only the scale can differ.
struct CardExample:View {
    @ObservedObject var tile:Tile
    var scale:CGFloat=1
    private var shape:RoundedRectangle {RoundedRectangle(cornerRadius:tile.cardRadius,style:.continuous)}
    var body:some View {
        Card(tile:tile,shadow:false)
            .foregroundStyle(tile.finish == .pearl ? Color.black:Color.white)
            .frame(width:tile.size.width,height:tile.size.height)
            .background {
                // Glass and Clear show the desktop through the card.
                if tile.inkDesign == nil && tile.finish.surface != .dusk {OrbitBackdrop().clipShape(shape)}
            }
            .scaleEffect(scale)
            .frame(width:tile.size.width*scale,height:tile.size.height*scale)
            .environment(\.inkShowcaseActive,false)
            .environment(\.colorScheme,.dark)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct CatalogArtwork:View {
    static let width:CGFloat=320
    @StateObject private var tile:Tile
    init(tile:@escaping @autoclosure ()->Tile) {_tile=StateObject(wrappedValue:tile())}

    /// A wide card fills the column. A tall one never outgrows a square.
    static func scale(_ size:CGSize)->CGFloat {width/max(1,size.width,size.height)}
    /// Rounded so that a row of the grid never lands on a fractional point.
    static func footprint(_ size:CGSize)->CGSize {
        CGSize(width:(size.width*scale(size)).rounded(),height:(size.height*scale(size)).rounded())
    }

    var body:some View {
        let area=Self.footprint(tile.size)
        CardExample(tile:tile,scale:Self.scale(tile.size))
            .frame(width:area.width,height:area.height)
            // Composite once, so that scrolling moves one flat layer.
            .compositingGroup()
    }
}
