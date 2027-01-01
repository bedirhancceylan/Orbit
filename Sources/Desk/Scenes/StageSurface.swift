import SwiftUI
import SceneKit

/// The presentation cannot fabricate playback. Only a confirmed track opens
/// the light gate. Rendering never polls a player or creates an audio session.
enum StageStatus: Equatable {
    case disconnected, waiting, denied, unavailable, empty
    case track(String, String, playing: Bool)

    var playing: Bool {
        if case let .track(title, _, active) = self {
            return active && !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        }
        return false
    }
    func lights(visible: Bool, preview: Bool, reduced: Bool, awake: Bool,
                lowPower: Bool, pendingPause: Bool, paused: Bool = false) -> Bool {
        playing && visible && awake && !preview && !reduced && !lowPower && !pendingPause && !paused
    }
}

struct StageSurface<World: View, Rotation: View>: View {
    enum Action { case select(String), connect, settings, previous, play, next, disconnect }
    let title: String
    let source: String
    let status: StageStatus
    let english: Bool
    let lights: Bool
    let preview: Bool
    let busy: Bool
    var surfaceStrength: Double = 1
    let action: (Action) -> Void
    @ViewBuilder var world: World
    @ViewBuilder var rotation: Rotation
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var solid
    private var pearl: Bool { scheme == .light }
    private var paper: Color { pearl ? .stage(0x151920) : .stage(CardLook.text) }
    private var quiet: Color { pearl ? .stage(0x505969) : .stage(CardLook.quiet) }
    private var mint: Color { pearl ? .stage(0x066C58) : .stage(CardLook.accent) }
    private var onMint: Color { pearl ? .white : .stage(CardLook.onAccent) }
    private func label(_ tr:String,_ en:String) -> String { english ? en : tr }

    var body: some View {
        VStack(spacing:5) {
            HStack(spacing:8) {
                Text(title).cardText(.title,paper)
                Spacer(minLength:0)
                rotation
            }.padding(.horizontal,CardLook.inset-WidgetSize.inset).frame(height:28)
            ZStack {
                StageLight(active:lights && !preview && !reduce && status.playing, pearl:pearl)
                Ellipse().fill(.black.opacity(pearl ? 0.25 : 0.55))
                    .frame(width:230,height:20).blur(radius:10).offset(y:62)
                world.allowsHitTesting(false)
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity).accessibilityHidden(true)
            transport.padding(.horizontal,12).frame(maxWidth:.infinity).frame(height:80)
                .background((pearl ? Color.white : Color.black).opacity(pearl ? 0.69 : 0.42),
                            in:RoundedRectangle(cornerRadius:20,style:.continuous))
        }
        .frame(width:WidgetSize.square.content.width,height:WidgetSize.square.content.height)
        .foregroundStyle(paper)
        .buttonStyle(CardPress())
        .background {
            LinearGradient(colors:pearl ? [.stage(0xF0F3FA), .stage(0xDEE4F3)] :
                            [.stage(0x171B2A), .stage(0x10101A)],
                           startPoint:.topLeading,endPoint:.bottomTrailing)
                .padding(-WidgetSize.inset).opacity(solid ? 1 : surfaceStrength)
        }
    }

    @ViewBuilder private var transport: some View {
        switch status {
        case .disconnected:
            HStack(spacing:10) {
                VStack(alignment:.leading,spacing:8) {
                    Text(label("Oynatıcı seç","Choose player")).cardText(.label,quiet)
                    CardSegments(options:["Music","Spotify"],selection:source,title:{$0}) { action(.select($0)) }
                }
                Spacer(minLength:0)
                mainButton(label("Bağlan","Connect"),.connect)
            }
        case .denied, .unavailable:
            let denied = status == .denied
            HStack(spacing:9) {
                VStack(alignment:.leading,spacing:2) {
                    Text(source).cardText(.note,quiet)
                    Text(denied ? label("Müzik denetimine izin verilmedi","Music control was denied") :
                        label("Oynatıcıya ulaşılamıyor","Player unavailable"))
                    .font(CardLook.Role.label.font).lineLimit(2)
                    .frame(maxWidth:.infinity, alignment:.leading)
                }
                mainButton(denied ? label("Ayarları aç","Open Settings") :
                            label("Yeniden bağlan","Reconnect"),denied ? .settings : .connect)
                options
            }
        case .waiting:
            HStack {
                Text(source).cardText(.title,paper)
                Spacer()
                Text(label("Bağlanıyor…","Connecting…")).cardText(.label,quiet)
                options
            }
        case .empty, .track:
            let (name,artist) = details
            HStack(spacing:4) {
                VStack(alignment:.leading,spacing:2) {
                    Text(source).cardText(.note,quiet)
                    StageTrackTitle(name: name)
                    if !artist.isEmpty { Text(artist).cardText(.label,quiet,minimum:1).contentTransition(.opacity).help(artist) }
                // Another song takes the place of the one before, without a jump.
                }.frame(maxWidth:.infinity,alignment:.leading).animation(CardLook.motion(.change,reduced:reduce),value:name)
                if status != .empty {
                    control("backward.fill",label("Önceki","Previous"),.previous)
                    control(status.playing ? "pause.fill" : "play.fill",
                            status.playing ? label("Duraklat","Pause") : label("Oynat","Play"),.play,main:true)
                    control("forward.fill",label("Sonraki","Next"),.next)
                }
                options
            }
        }
    }

    private var details: (String,String) {
        if case let .track(title,artist,_) = status { return (title,artist) }
        return (label("Parça yok","No track"),"")
    }
    @ViewBuilder private var options: some View {
        if preview {
            Image(systemName:"ellipsis").frame(width:24,height:34)
        } else {
            Menu {
            Button(label("Bağlantıyı kes","Disconnect")) { action(.disconnect) }
        } label: {
            Image(systemName:"ellipsis").frame(width:24,height:34).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(label("Oynatıcı","Player"))
        }
    }
    private func mainButton(_ text:String,_ event:Action) -> some View {
        Button { action(event) } label: {
            Text(text).cardText(.label,onMint).fixedSize().padding(.horizontal,14).frame(minWidth:88,minHeight:36)
                .background(mint,in:RoundedRectangle(cornerRadius:12,style:.continuous)).opacity(busy ? 0.5:1).contentShape(Rectangle())
        }.disabled(busy)
    }
    private func control(_ icon:String,_ name:String,_ command:Action,main:Bool=false) -> some View {
        Button { action(command) } label: {
            Group {
                if main {
                    // Play and pause are one mark that turns into the other.
                    let mark = PlayMark(bars:status.playing ? 1:0)
                    ZStack {
                        mark.fill(onMint)
                        // Rounds the corners by a point.
                        mark.stroke(onMint,style:.init(lineWidth:2,lineJoin:.round))
                    }.frame(width:12,height:13).offset(x:status.playing ? 0:1)
                        .animation(CardLook.motion(.change,reduced:reduce),value:status.playing)
                } else { Image(systemName:icon).font(.system(size:14,weight:.medium)).foregroundStyle(paper) }
            }.frame(width:main ? 40 : 31,height:40)
                .background(main ? mint : Color.clear,in:Circle()).opacity(busy ? 0.5:1).contentShape(Rectangle())
        }.disabled(busy).accessibilityLabel(name).help(name)
    }
}

private struct StageTrackTitle: View {
    let name: String
    @FocusState private var focused: Bool
    var body: some View {
        Text(name).font(CardLook.Role.title.font).lineLimit(1).contentTransition(.opacity)
            // The long name shows while the title has the focus, so it has to lose it again.
            .focusable().focused($focused).takesKeys($focused).help(name).accessibilityLabel(name)
            .overlay(alignment:.bottomLeading) {
                if focused {
                    Text(name).font(.system(size:13,weight:.medium)).lineLimit(nil)
                        .fixedSize(horizontal:false,vertical:true).padding(10).frame(width:268,alignment:.leading)
                        .foregroundStyle(.white).background(.black.opacity(0.94),in:RoundedRectangle(cornerRadius:9))
                        .offset(y:-50).allowsHitTesting(false)
                }
            }
    }
}

struct StageLight: View {
    let active: Bool
    let pearl: Bool
    /// Paints one moment of the breath, for a picture of it.
    var moment: Double? = nil
    private var rest: Double { pearl ? 0.19 : 0.31 }
    var body: some View {
        HStack(spacing:-60) {
            ForEach([0x15D8C2,0x9061FF],id:\.self) { color in
                if active && moment == nil {
                    StageGlow(color:.stage(color),rest:rest)
                } else {
                    let strength = moment.map { StageGlow.strength($0,rest:rest) } ?? rest
                    RadialGradient(colors:[Color.stage(color).opacity(strength),.clear],
                                   center:.center,startRadius:2,endRadius:StageGlow.radius)
                }
            }
        }.allowsHitTesting(false)
    }
}

private extension Color {
    static func stage(_ value:Int) -> Color {
        Color(red:Double(value>>16)/255, green:Double((value>>8)&255)/255, blue:Double(value&255)/255)
    }
}
