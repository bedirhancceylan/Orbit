import SwiftUI

/// Lies on a card that goes on living below. Solid with every finish, also with Clear.
struct CardCover:View {
    @ObservedObject var tile:Tile
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:tile.cardRadius,style:.continuous)
        VStack(spacing:9) {
            Image(systemName:"eye.slash").font(.system(size:22,weight:.medium)).foregroundStyle(.white.opacity(0.62))
            Text(orbitText("Örtülü","Covered")).font(.system(size:14,weight:.semibold)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(width:tile.size.width,height:tile.size.height)
        .background(Color.rgb(0x101319))
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.1),lineWidth:1))
        .contentShape(shape)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(tile.coverName+", "+orbitText("örtülü","covered"))
    }
}
