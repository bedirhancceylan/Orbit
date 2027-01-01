import SwiftUI

struct PersonalPlayerSettings:View {
    @ObservedObject var tile: Tile
    @ObservedObject private var player: PersonalMusicSession
    @State private var host = UUID()
    @State private var visible = false
    init(tile: Tile) { self.tile = tile; player = tile.musicSession }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(orbitText("Önce Müzik veya Spotify’ı aç. Orbit parça bilgilerini okumak ve oynatıcıyı denetlemek için macOS Otomasyon izni ister.",
                           "Open Music or Spotify first. Orbit requires Automation access to read the current track and control the player."))
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            if tile.isPreview {
                Text(orbitText("Bağlamak için önce masaüstüne ekle.", "Add to the desktop before connecting.")).font(.caption)
            } else {
                HStack {
                    ForEach(PersonalMusicSource.allCases,id:\.self) { source in
                        Button {
                            player.connect(source)
                        } label: {
                            Label(source == .apple ? "Apple Music" : "Spotify",
                                  systemImage: tile.musicSource == source ? "checkmark.circle.fill" : "music.note")
                        }.disabled(tile.musicSource == source && player.pending)
                    }
                }
                if let source = tile.musicSource {
                    HStack {
                        Image(systemName: player.issue == nil ? "waveform" : "exclamationmark.triangle")
                        Text(player.issue?.title ?? player.link.note ?? (player.track == nil ? orbitText("Bekleniyor","Waiting") : orbitText("Bağlı","Connected")))
                            .font(.callout)
                        Spacer()
                        Button(orbitText("Bağlantıyı kes","Disconnect")) { player.disconnect() }
                    }
                    if player.issue == .denied {
                        Text(orbitText("Sistem Ayarları → Gizlilik ve Güvenlik → Otomasyon içinde Orbit için \(source.rawValue) erişimini kontrol et.",
                                       "Check Orbit’s access to \(source.rawValue) in System Settings → Privacy & Security → Automation."))
                            .font(.caption).fixedSize(horizontal:false,vertical:true)
                    }
                    if tile.showsMusicArtwork {
                        Toggle(source == .spotify ? orbitText("Spotify kapaklarını internetten al","Load artwork from Spotify online") :
                                orbitText("Eksik kapakları Apple’dan al","Load missing artwork from Apple"),
                               isOn: Binding(get: { player.onlineCovers },set: player.setOnlineCovers))
                            .toggleStyle(.switch).controlSize(.small)
                        Text(source == .spotify ?
                             orbitText("Yalnızca Spotify’ın verdiği kapak adresi i.scdn.co üzerinden açılır. Orbit görseli diske kaydetmez.",
                                       "Only Spotify’s cover URL on i.scdn.co is requested. Orbit keeps the image in memory.") :
                             orbitText("Müzik kapağı vermezse albümün numarası veya sanatçı ve albüm adı itunes.apple.com’a sorulur. Orbit görseli diske kaydetmez.",
                                       "If Music has no cover, itunes.apple.com is asked for the album number or the artist and album name. Orbit keeps the image in memory."))
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    Text(orbitText("Karta dönüp çubuğa tıkla veya zaman seçmek için sürükle. Ok tuşları 5 saniye atlar.",
                                   "Click or drag the progress bar on your card. Arrow keys skip 5 seconds."))
                        .font(.caption).fixedSize(horizontal:false,vertical:true)
                }
            }
        }
        .background { if !tile.isPreview { MeterVisibility(visible:$visible) } }
        .onChange(of:visible,initial:true) { _,active in player.display(host,visible:active) }
        .onChange(of:tile.musicSource) { _,_ in player.display(host,visible:visible) }
        .onDisappear { player.display(host,visible:false) }
    }
}

struct PersonalPlayer: View {
    @ObservedObject var tile: Tile
    @ObservedObject private var player: PersonalMusicSession
    @State private var visible = false
    @State private var client = UUID()
    @FocusState private var focused: PersonalMusicCommand?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var back=false
    /// The first song of this card has come. Later ones turn the cover over and do not arrive again.
    @State private var arrived=false

    init(tile: Tile) { self.tile = tile; player = tile.musicSession }

    private func button(_ symbol: String, _ title: String, _ command: PersonalMusicCommand, playing: Bool = false) -> some View {
        let icon=Group {
            if command == .play {
                let mark=PlayMark(bars:playing ? 1:0)
                ZStack {
                    mark.fill()
                    // Rounds the corners by a point.
                    mark.stroke(style:.init(lineWidth:2,lineJoin:.round))
                }.frame(width:deck ? 15:12,height:deck ? 18:13)
                    .animation(CardLook.motion(.change,reduced:reduced),value:playing)
            } else {Image(systemName:symbol).font(.system(size:deck ? 18:14,weight:.semibold))}
        }.frame(width:36,height:deck ? 36:30).contentShape(Rectangle())
        return Group {
            if example {icon}
            else {
                Button {
                    // The next song comes from the other side after a step back.
                    back=command == .back
                    player.send(command)
                } label:{icon}
                    .buttonStyle(TransportPress()).keyboardRest(player.pending).focused($focused,equals:command).accessibilityLabel(title).help(title)
            }
        }
    }

    private var deck:Bool {MusicPresentation(CatalogEntry(tile)) == .cassette}
    @ViewBuilder private func sourceLabel(_ source:PersonalMusicSource?)->some View {
        if deck {DeckSource(source:source)} else {plate(source)}
    }
    private func plate(_ source:PersonalMusicSource?)->some View {
        HStack(spacing:4) {
            Text(source?.rawValue ?? orbitText("Bağlan","Connect"))
            Image(systemName:"chevron.down").font(.system(size:8,weight:.bold))
        }.font(.system(size:source == nil ? 13 : 11.5,weight:.semibold))
            .padding(.horizontal,9).frame(height:source == nil ? 29 : 28)
            .background(source == nil ? Color.rgb(0x91f5d2) : Color.black.opacity(0.78),in:Capsule())
            .foregroundStyle(source == nil ? Color.black : Color.white)
    }

    private var sourceMenu: some View {
        Menu {
            Text(orbitText("Açık oynatıcıya bağlan · Otomasyon","Connect to an open player · Automation"))
            if tile.showsMusicArtwork {
                Button(orbitText("Apple Music ve çevrimiçi kapaklar","Apple Music with online covers")) { player.connect(.apple, covers:true) }
                Button(orbitText("Apple Music · yalnızca yerel","Apple Music · local only")) { player.connect(.apple, covers:false) }
                Button(orbitText("Spotify ve çevrimiçi kapaklar","Spotify with online covers")) {
                    player.connect(.spotify, covers:true)
                }
                Button(orbitText("Spotify · yalnızca yerel","Spotify · local only")) {player.connect(.spotify,covers:false)}
            } else {
                Button("Apple Music") { player.connect(.apple) }
                Button("Spotify"){player.connect(.spotify,covers:false)}
            }
            if tile.musicSource != nil {
                Divider()
                if tile.showsMusicArtwork {
                    Toggle(orbitText("Çevrimiçi kapaklar","Online artwork"),
                           isOn: Binding(get:{ player.onlineCovers },set:player.setOnlineCovers))
                }
                Button(orbitText("Yenile","Refresh")) { player.send(.info) }.disabled(player.pending)
                if player.issue == .denied {
                    Button(orbitText("Otomasyon ayarlarını aç","Open Automation settings")) {
                        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                Button(orbitText("Bağlantıyı kes","Disconnect")) { player.disconnect() }
            }
        } label: {
            sourceLabel(tile.musicSource)
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .modifier(DeckTouch(plate:deck && tile.musicSource != nil ? 9:nil))
            .help(orbitText("Oynatıcı seç. macOS Otomasyon izni isteyebilir.","Select a player. macOS may ask for Automation permission."))
    }

    @State private var awake=true
    @State private var unlocked=true
    private var example:Bool {tile.isPreview}
    private var active:Bool {visible && awake && unlocked && !example}
    private var track:PersonalMusicTrack? {
        if example {return MusicPresentation.sample}
        guard let track=player.track,player.issue==nil,tile.musicSource==track.identity.source else{return nil}
        return track
    }
    private var moving:Bool {active && track?.playing==true && player.link.moving && !tile.motionPaused}
    private var note:String? {example ? nil:player.link.note}
    private var artwork:some View {
        ZStack(alignment:.bottom) {
            PlaybackWheel(moving:moving,cover:example ? nil:player.cover,example:example)
                .frame(width:100,height:100)
            if example || tile.musicSource != nil {
                if example {
                    sourceLabel(.apple)
                } else { sourceMenu }
            }
        }.frame(width:103,height:102)
    }

    private func transport(_ track:PersonalMusicTrack) -> some View {
        HStack(spacing:0) {
            button("backward.fill",orbitText("Önceki","Previous"),.back)
            Spacer(minLength:0)
            button("",track.playing ? orbitText("Duraklat","Pause") : orbitText("Oynat","Play"),.play,playing:track.playing)
            Spacer(minLength:0)
            button("forward.fill",orbitText("Sonraki","Next"),.next)
        }
    }

    @ViewBuilder private func controls(_ track: PersonalMusicTrack, _ source: PersonalMusicSource) -> some View {
        let title = track.title.isEmpty ? orbitText("Parça yok","No track") : track.title
        let artist = track.artist.isEmpty ? (track.identity.album.isEmpty ? source.rawValue : track.identity.album) : track.artist
        VStack(alignment:.leading, spacing:0) {
            Text(title).font(.system(size:15.5,weight:.bold)).lineLimit(1)
                .frame(maxWidth:.infinity,alignment:.leading).help(title)
            Text(note ?? artist).font(.system(size:12.5,weight:.medium)).lineLimit(1)
                .foregroundStyle(note == nil ? AnyShapeStyle(.foreground):AnyShapeStyle(Color.rgb(0xffc872)))
                .opacity(note == nil ? 0.78:1).frame(maxWidth:.infinity,alignment:.leading)
                .help([artist,track.identity.album].filter { !$0.isEmpty }.joined(separator:" · "))
            Spacer(minLength:0)
            PlaybackPosition(track:example ? track:player.shown ?? track,player:player,example:example)
            Spacer(minLength:0)
            transport(track)
        }
    }
    private var connect: some View {
        VStack(alignment:.leading,spacing:6) {
            Text(player.issue?.title ?? note ?? (tile.musicSource == nil ? orbitText("Oynatıcı seç","Choose player") : orbitText("Bağlanıyor…","Connecting…")))
                .font(.system(size:15.5,weight:.bold)).minimumScaleFactor(0.77)
            if let issue = player.issue, let source = tile.musicSource {
                Text(issue.reason(source))
                    .font(.system(size:11.5)).opacity(0.8).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                Button { player.resolve() } label: {
                    Text(issue.remedy(source)).font(.system(size:11.5,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal,10).frame(height:28).background(.white.opacity(0.13),in:Capsule())
                }.buttonStyle(.plain).disabled(player.pending)
            } else if tile.musicSource == nil {
                Text("Music · Spotify").font(.system(size:12,weight:.medium)).opacity(0.86)
                sourceMenu
            } else if player.link == .changing {
                Spacer(minLength:0)
                skip
            } else { ProgressView().controlSize(.small) }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    /// The next song is still loading. Another press skips it as well.
    private var skip:some View {
        HStack(spacing:0) {
            button("backward.fill",orbitText("Önceki","Previous"),.back)
            Spacer(minLength:0)
            ProgressView().controlSize(.small)
            Spacer(minLength:0)
            button("forward.fill",orbitText("Sonraki","Next"),.next)
        }
    }

    private var record:some View {
        HStack(spacing:10) {
            artwork
            Group {
                if let track {controls(track,track.identity.source)}
                else {connect}
            }.frame(width:121,height:101)
        }.frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
    }

    @Environment(\.tapeSample) private var tapeSample
    /// What the deck plays, or that the next song is on its way. Both have the same place, so one turns into the other.
    private var label:(song:[String],title:String,artist:String)? {
        guard let track else {return player.link == .changing ? ([],note ?? "",""):nil}
        let song=example ? tapeSample?.track ?? track:track
        return ([song.title,song.artist,song.identity.album],song.title.isEmpty ? orbitText("Parça yok","No track"):song.title,
                song.artist.isEmpty ? song.identity.source.rawValue:song.artist)
    }
    private var cassette:some View {
        let shown=example || arrived
        return ZStack {
            if let track {
                TapeDeck(track:track,player:player,example:example,active:active,motionPaused:tile.motionPaused,arrived:shown)
            } else {
                TapeDrawing(frame:TapeFrame()).tapeSheet()
            }
            if let label {
                TapeLabel(song:label.song,title:label.title,artist:label.artist,cover:example ? nil:player.cover,example:example,
                          waits:!example && player.pending,back:back,
                          request:!example && player.offersCover ? {player.setOnlineCovers(true)}:nil)
                    .scaleEffect(shown || reduced ? 1:0.96).opacity(shown ? 1:0)
                    .animation(reduced ? .brief(0.14):CardLook.motion(.arrive,reduced:false),value:shown)
                    .position(x:WidgetSize.width/2,y:TapeLabelLayout.middle)
            }
            if let track {
                controls {transport(example ? tapeSample?.track ?? track:track).frame(width:132)}
            } else if player.link == .changing {
                controls {skip.frame(width:132)}
            } else if let issue=player.issue,let source=tile.musicSource {
                notice(issue.title,issue.reason(source))
                HStack {
                    sourceMenu.padding(.leading,-DeckSource.room)
                    Spacer(minLength:CardLook.steps[2])
                    Button(issue.remedy(source)){player.resolve()}.buttonStyle(DeckAction()).disabled(player.pending)
                }.frame(width:WidgetSize.width-2*CardLook.inset,height:28).position(x:WidgetSize.width/2,y:134)
            } else {
                notice(tile.musicSource==nil ? orbitText("Oynatıcı seç","Choose player"):orbitText("Bağlanıyor…","Connecting…"),"Music · Spotify")
                sourceMenu.position(x:WidgetSize.width/2,y:134)
            }
        }.frame(width:WidgetSize.width,height:WidgetSize.wide.height)
            .onChange(of:label == nil,initial:true) { _, none in if !none {arrived=true} }
    }
    private func notice(_ title:String,_ text:String)->some View {
        VStack(spacing:2) {
            Text(title).cardText(.title,tile.finish == .pearl ? Color.black:nil)
            Text(text).lineLimit(2).cardText(.note,tile.finish == .pearl ? TapeLabelLayout.quiet(.light):nil).multilineTextAlignment(.center)
        }.frame(width:TapeLabelLayout.width).position(x:WidgetSize.width/2,y:TapeLabelLayout.middle)
    }
    /// The source stands quietly at the left, the transport in the middle.
    private func controls<Middle:View>(@ViewBuilder _ middle:()->Middle)->some View {
        ZStack {
            middle()
            Group {if example {sourceLabel(.apple)} else {sourceMenu}}
                .padding(.leading,-DeckSource.room).frame(maxWidth:.infinity,alignment:.leading)
        }.frame(width:WidgetSize.width-2*CardLook.inset,height:36).position(x:WidgetSize.width/2,y:TapeLabelLayout.controls)
    }
    var body:some View {
        Group {
            if deck {cassette}
            else {record}
        }
        // Between two songs other buttons with the same meaning stand in these places.
        .keyboardPass($focused,when:player.link == .changing) {$0}
        .foregroundStyle(tile.finish == .pearl && tile.panel == nil ? Color.black:deck ? InkColor.white:Color.white)
            .background {
                if !example {
                    let workspace=NSWorkspace.shared.notificationCenter
                    MeterVisibility(visible:$visible)
                        .onReceive(workspace.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in unlocked=false}
                        .onReceive(workspace.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)){_ in unlocked=true}
                        .onReceive(workspace.publisher(for:NSWorkspace.screensDidSleepNotification)){_ in awake=false}
                        .onReceive(workspace.publisher(for:NSWorkspace.screensDidWakeNotification)){_ in awake=true}
                }
            }
            .onChange(of:active,initial:true) { _, next in if !example {player.display(client,visible:next)} }
            // The reels and the record turn for as long as a song plays.
            .onChange(of:track?.playing == true,initial:true) { _, playing in if !example {tile.motionAvailable=playing} }
            .onChange(of:tile.musicSource) { _,_ in if !example {player.display(client,visible:active)} }
            .onDisappear { if !example {player.display(client,visible:false)} }
    }
}

/// The player of the deck. Connected it is a quiet word. Without one it is the main action of the card.
private struct DeckSource:View {
    static let room:CGFloat=8
    let source:PersonalMusicSource?
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let ink=source == nil ? InkColor.hex(CardLook.onAccent):TapeLabelLayout.quiet(scheme)
        HStack(spacing:4) {
            Text(source?.rawValue ?? orbitText("Bağlan","Connect")).cardText(.label,ink)
            Image(systemName:"chevron.down").font(.system(size:8,weight:.semibold)).foregroundStyle(ink ?? InkColor.hex(CardLook.faint))
        }.padding(.horizontal,source == nil ? 12:Self.room).frame(height:28)
            .background(source == nil ? InkColor.hex(CardLook.accent):Color.clear,in:RoundedRectangle(cornerRadius:9,style:.continuous))
            .contentShape(Rectangle())
    }
}

/// The one step that brings a player back.
private struct DeckAction:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        configuration.label.cardText(.label,InkColor.hex(CardLook.onAccent)).padding(.horizontal,12).frame(height:28)
            .background(InkColor.hex(CardLook.accent),in:RoundedRectangle(cornerRadius:9,style:.continuous))
            .modifier(DeckTouch(pressed:configuration.isPressed))
    }
}
private struct TransportPress:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        configuration.label.modifier(DeckTouch(pressed:configuration.isPressed,plate:12))
    }
}
/// A control gives way at once. With a plate the surface under it rises with the pointer.
private struct DeckTouch:ViewModifier {
    var pressed=false
    /// The corner of the plate.
    var plate:CGFloat?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover=false
    func body(content:Content)->some View {
        content
            .background(Color.primary.opacity(plate != nil && hover && enabled ? 0.08:0),in:RoundedRectangle(cornerRadius:plate ?? 0,style:.continuous))
            .scaleEffect(pressed && !reduced ? 0.97:1).opacity(enabled ? pressed ? 0.8:1:0.5).onHover {hover=$0}
            .animation(CardLook.motion(.press,reduced:reduced),value:[hover,pressed])
            .animation(CardLook.motion(.change,reduced:reduced),value:enabled)
    }
}

/// A catalogue is allowed to supply values, never a player or a feed.
enum MusicPresentation:Equatable {
    case record, cassette, ink
    init?(_ entry:CatalogEntry) {
        switch entry {
        case .panel(.music):self = .record
        case .tool(.music):self = .cassette
        case .ink(.music):self = .ink
        default:return nil
        }
    }

    static var inkSample:InkState {
        .music(sample.title,sample.artist,playing:sample.playing,position:sample.fraction(at:sample.sampled),canSeek:false)
    }
    static let sample=PersonalMusicTrack(source:.apple,title:"Sunlit",artist:"Mira West",playing:true,
                                         elapsed:76,duration:209,sampled:.distantFuture)
}

/// A stopped turntable keeps its orientation. It turns only while it is visible and playing.
struct PlaybackWheel:View {
    let moving:Bool
    var cover:CGImage?=nil
    var example=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var phase:Double=0
    @State private var start:Date?
    private var active:Bool {moving && !reduced}
    private func degrees(_ time:Date) -> Double {
        (phase+(start.map{max(0,time.timeIntervalSince($0))} ?? 0)*TurningLabel.speed).truncatingRemainder(dividingBy:360)
    }

    var body:some View {
        ZStack {
            RecordPlate()
            if active,let start {
                TurningLabel(image:example ? nil:cover,phase:phase,start:start)
            } else {
                let angle=degrees(.now)
                RecordLabel().rotationEffect(.degrees(angle))
                if let cover,!example {
                    Image(decorative:cover,scale:2).resizable().scaledToFill()
                        .frame(width:TurningLabel.cover,height:TurningLabel.cover).clipShape(Circle()).rotationEffect(.degrees(angle))
                }
            }
            if example {SunlitSleeve().frame(width:TurningLabel.cover,height:TurningLabel.cover).clipShape(Circle())}
        }
        .onChange(of:active,initial:true){_,next in
            let now=Date.now
            phase=degrees(now)
            start=next ? now:nil
        }
        .accessibilityHidden(true)
    }
}

struct CatalogTrackPosition:View {
    let value:Double
    var accent:Color = .rgb(0xffaf91)
    var body:some View {
        GeometryReader { proxy in
            let width=proxy.size.width
            ZStack(alignment:.leading) {
                Capsule().fill(.white.opacity(0.28)).frame(width:width,height:4)
                Capsule().fill(accent).frame(width:width*value,height:4)
                Circle().fill(Color.white).frame(width:7,height:7).offset(x:width*value-3.5)
            }.frame(width:width,height:proxy.size.height)
        }.accessibilityHidden(true)
    }
}
