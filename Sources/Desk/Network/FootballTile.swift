import SwiftUI

struct FootballTile: View {
    @ObservedObject var tile: Tile
    var body: some View { SourceTile(tile: tile) }
}
