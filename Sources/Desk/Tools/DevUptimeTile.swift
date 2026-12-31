import SwiftUI

struct DevUptimeTile: View {
    @ObservedObject var tile: Tile
    var body: some View { DevSourceTile(tile: tile) }
}
