import SwiftUI

struct Card: View {
    @ObservedObject var tile: Tile
    var shadow = true
    var body: some View {
        if let ink=tile.inkDesign {
            InkFace(tile:tile,design:ink)
        } else if let id = tile.panel {
            WidgetSurface(size:tile.size,style:tile.finish,bright:id == .weather,shadow:shadow) {
                switch id {
                case .timer:
                    if tile.isStudyMode {FocusFace(tile:tile)} else {Dial(tile:tile)}
                case .calendar where tile.mode=="upcoming":UpcomingFace(tile:tile)
                case .friends:FriendsFace(tile:tile)
                case .limits:LimitsFace(tile:tile)
                case .three:ThreeFace(tile:tile)
                case .shuttle:ShuttleFace(tile:tile)
                case .desk: DeskPowerFace(tile:tile)
                case .air,.weather,.radar: ForecastFace(tile:tile,id:id)
                case .batteries,.cpu,.activity,.devices,.caffeine,.system,.storage,.network: MeterFace(tile:tile,id:id)
                case .countdown,.clock,.day,.calendar,.files,.audio,.currency,.stock,.music,.clipboard: PersonalFace(tile:tile,id:id)
                }
            }
        } else {
            LegacyFace(tile:tile)
        }
    }
}

struct ScaledFace: View {
    @ObservedObject var tile: Tile
    var shadow = true
    var body: some View {
        Card(tile:tile,shadow:shadow)
            .scaleEffect(tile.scale)
            .frame(width: tile.scaled.width,height: tile.scaled.height)
    }
}
