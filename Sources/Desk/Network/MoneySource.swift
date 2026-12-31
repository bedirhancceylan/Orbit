import SwiftUI

struct MoneySource: View {
    @ObservedObject var tile: Tile
    var body: some View { SourceTile(tile: tile) }
}
