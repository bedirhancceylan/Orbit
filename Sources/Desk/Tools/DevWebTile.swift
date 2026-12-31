import SwiftUI

struct DevWebTile: View {
    @ObservedObject var tile: Tile
    var body: some View { DevSourceTile(tile: tile) }
}
