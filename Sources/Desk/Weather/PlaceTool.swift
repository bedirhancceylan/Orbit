import SwiftUI

struct PlaceTool: View {
    @ObservedObject var tile: Tile
    var body: some View { SourceTile(tile: tile) }
}
