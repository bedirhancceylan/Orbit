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

    init(tile: Tile) { self.tile = tile; player = tile.musicSession }

    private func button(_ symbol: String, _ title: String, _ command: PersonalMusicCommand) -> some View {
        let icon=Image(systemName:symbol).font(.system(size:command == .play ? 17:14,weight:.semibold))
            .frame(width:36,height:30).contentShape(Rectangle())
        return Group {
            if example {icon}
            else {
                Button {player.send(command)} label:{icon}
                    .buttonStyle(.plain).accessibilityLabel(title).help(title)
            }
        }
    }

    private func sourceLabel(_ source:PersonalMusicSource?)->some View {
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
            PlaybackWheel(reel:false,moving:moving,cover:example ? nil:player.cover,example:example)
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
            button(track.playing ? "pause.fill" : "play.fill",track.playing ? orbitText("Duraklat","Pause") : orbitText("Oynat","Play"),.play)
            Spacer(minLength:0)
            button("forward.fill",orbitText("Sonraki","Next"),.next)
        }.disabled(player.pending)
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
        }.disabled(player.pending)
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
    private var cassette:some View {
        ZStack {
            if let track {
                TapeDeck(track:track,player:player,example:example,active:active,motionPaused:tile.motionPaused)
                transport(example ? tapeSample?.track ?? track : track).frame(width:130).position(x:162,y:121)
                if example {
                    sourceLabel(.apple).position(x:42,y:121)
                } else {sourceMenu.position(x:42,y:121)}
            } else {
                TapeDrawing(frame:TapeFrame())
                if let issue=player.issue,let source=tile.musicSource {
                    VStack(spacing:4) {
                        Text(issue.title).font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        Text(issue.reason(source)).font(.system(size:12)).opacity(0.8).multilineTextAlignment(.center).lineLimit(2)
                    }.frame(width:142).position(x:162,y:43)
                    Button(issue.remedy(source)){player.resolve()}.lineLimit(1)
                        .disabled(player.pending).frame(maxWidth:150).position(x:228,y:121)
                } else if player.link == .changing {
                    Text(note ?? "").font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width:146).position(x:162,y:43)
                    skip.frame(width:130).position(x:162,y:121)
                } else {
                    VStack(spacing:5) {
                        Text(tile.musicSource==nil ? orbitText("Oynatıcı seç","Choose player"):orbitText("Bağlanıyor…","Connecting…"))
                            .font(.system(size:17,weight:.semibold)).lineLimit(2)
                        Text("Music · Spotify").font(.system(size:13)).opacity(0.8)
                    }.frame(width:146).position(x:162,y:43)
                }
                sourceMenu.position(x:player.link == .changing ? 42:player.issue==nil ? 162:79,y:121)
            }
        }.frame(width:324,height:148)
    }
    var body:some View {
        Group {
            if MusicPresentation(CatalogEntry(tile)) == .cassette {cassette}
            else {record}
        }.foregroundStyle(tile.finish == .pearl && tile.panel == nil ? Color.black:Color.white)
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
            .onChange(of:tile.musicSource) { _,_ in if !example {player.display(client,visible:active)} }
            .onDisappear { if !example {player.display(client,visible:false)} }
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

/// A stopped turntable keeps its orientation. Only the spinning layer samples
/// the display clock, and only while it is visible and playing.
private struct PlaybackWheel:View {
    let reel:Bool
    var right=false
    let moving:Bool
    var cover:CGImage?=nil
    var example=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.catalogTurn) private var turn
    @State private var phase:Double=0
    @State private var start:Date?
    private var active:Bool {moving && !reduced}
    private func degrees(_ time:Date) -> Double {
        (phase+(start.map{max(0,time.timeIntervalSince($0))} ?? 0)*(reel ? 57:31)).truncatingRemainder(dividingBy:360)
    }

    var body:some View {
        TimelineView(.animation(minimumInterval:1/30,paused:!active)) { clock in
            let angle=degrees(clock.date)+(reel ? turn*45:0)
            ZStack {
                Canvas { c,size in
                    let r=min(size.width,size.height)*0.5
                    c.translateBy(x:r,y:r)
                    c.scaleBy(x:r/65,y:r/65)
                    func disk(_ radius:CGFloat)->Path { Path(ellipseIn:CGRect(x:-radius,y:-radius,width:radius*2,height:radius*2)) }
                    if reel {
                        let tint=Color.rgb(right ? 0xff7369:0xbc4b50)
                        c.fill(disk(63),with:.radialGradient(.init(colors:[tint.opacity(0.36),tint]),
                            center:.zero,startRadius:10,endRadius:65))
                        for n in 0..<8 {
                            c.stroke(disk(32+CGFloat(n)*4),with:.color(.black.opacity(0.23)),lineWidth:1.1)
                        }
                        c.fill(disk(30),with:.color(.rgb(0x150d12)))
                        c.rotate(by:.degrees(angle))
                        for _ in 0..<8 {
                            c.fill(Path(roundedRect:.init(x:-2.3,y:-23,width:4.6,height:9.5),cornerRadius:2.3),
                                   with:.color(right ? .white:.rgb(0xffa098)))
                            c.rotate(by:.degrees(45))
                        }
                    } else {
                        let highlights:[Color]=[.rgb(0x191b27),.rgb(0x66647e),.rgb(0x1b1b28),.rgb(0x0b0c11),.rgb(0x49495a),.rgb(0x191b27)]
                        c.fill(disk(64),with:.conicGradient(.init(colors:highlights),center:.zero,angle:.degrees(-23)))
                        for j in 0..<27 {
                            c.stroke(disk(24+CGFloat(j)*1.49),with:.color(.white.opacity(j%6==0 ? 0.22:0.1)),lineWidth:0.57)
                        }
                        c.stroke(disk(64),with:.color(.white.opacity(0.24)),lineWidth:1)
                        c.rotate(by:.degrees(angle))
                        c.fill(disk(23),with:.linearGradient(.init(colors:[.rgb(0xffd787),.rgb(0xff8466),.rgb(0xb05cff)]),
                            startPoint:CGPoint(x:-16,y:-14),endPoint:CGPoint(x:16,y:20)))
                        for row in 0...3 {
                            let y=CGFloat(row)*3.4+4
                            c.fill(Path(roundedRect:.init(x:-13+CGFloat(row)*2,y:y,width:26-CGFloat(row)*4,height:1.5),cornerRadius:0.75),
                                   with:.color(.white.opacity(0.82)))
                        }
                        c.fill(disk(4),with:.color(Color.rgb(0x101219)))
                    }
                }
                if example {
                    SunlitSleeve().frame(width:52,height:52).clipShape(Circle())
                } else if let cover {
                    Image(decorative:cover,scale:2).resizable().scaledToFill()
                        .frame(width:52,height:52).clipShape(Circle()).rotationEffect(.degrees(angle))
                }
            }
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
