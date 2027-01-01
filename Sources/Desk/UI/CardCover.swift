import SwiftUI

/// Lies on a card that goes on living below. Solid with every finish, also with Clear.
struct CardCover:View {
    @ObservedObject var tile:Tile
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:tile.cardRadius,style:.continuous)
        VStack(spacing:8) {
            Image(systemName:"eye.slash").font(.system(size:22,weight:.regular)).foregroundStyle(InkColor.hex(CardLook.faint))
            Text(orbitText("Örtülü","Covered")).cardText(.label)
        }
        .frame(width:tile.size.width,height:tile.size.height)
        .background(InkColor.hex(CardLook.ground))
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.08),lineWidth:1))
        .contentShape(shape)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(tile.coverName+", "+orbitText("örtülü","covered"))
    }
}
