import SwiftUI

struct DevListTile: View {
    @ObservedObject var tile: Tile
    var body: some View { DevSourceTile(tile: tile) }
}
