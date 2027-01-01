import SwiftUI

struct Card: View {
    @ObservedObject var tile: Tile
    var shadow = true
    @State private var arrival = ArrivalMemory()
    var body: some View {
        let covered=tile.covered
        Group {
            if tile.kind.isSessionCounter && !tile.isPreview {
                face.counterAlert(for:tile)
            } else {face}
        }.environment(\.cardExample,tile.showsExample).environment(\.cardIsLive,!tile.isPreview)
        .environment(\.cardArrival,arrival)
        // These are always there. A branch around the card would build it anew
        // and lose its clipboard history or a text that is half written.
        .disabled(covered).allowsHitTesting(!covered).accessibilityHidden(covered)
        .overlay {if covered {CardCover(tile:tile).transition(.opacity)}}
    }

    @ViewBuilder private var face: some View {
        if let ink=tile.inkDesign {
            InkFace(tile:tile,design:ink)
        } else if let id = tile.panel {
            WidgetSurface(size:tile.size,style:tile.finish,bright:id == .weather,shadow:shadow) {
                Group { switch id {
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
                } }
                .frame(width:id.room.width,height:id.room.height)
                .scaleEffect(tile.size.width/id.room.width)
                .frame(width:tile.size.width,height:tile.size.height)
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

extension View {
    func counterAlert(for tile:Tile) -> some View {
        modifier(CounterAlert(tile:tile))
    }
}

private struct CounterAlert:ViewModifier {
    let tile:Tile
    @State private var denied:GapConflict?

    func body(content:Content)->some View {
        content.onReceive(NotificationCenter.default.publisher(for:.counterBlocked)) { note in
            guard let request=note.object as? CounterRejection,request.claim(for:tile) else {return}
            denied=request.active
        }.alert(denied?.status ?? "",isPresented:Binding(get:{denied != nil},set:{if !$0 {denied=nil}}),
                presenting:denied) { active in
            Button(active.action) {
                guard let desk=tile.desktop,desk.runningCounter()?.matches(active)==true,
                      let target=desk.item(active.card) else {return}
                desk.revealInkFocus(target)
            }
            Button(orbitText("Duraklat","Pause")) {_=tile.desktop?.pauseCounter(matching:active)}
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
        } message:{_ in
            Text(orbitText("Aynı anda tek sayaç çalışır. Süren tur duraklatılınca kaldığı yerde bekler.","One counter runs at a time. A paused session keeps its place."))
        }
    }
}
