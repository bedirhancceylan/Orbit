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
                        Text(player.issue?.title ?? (player.track == nil ? orbitText("Bekleniyor","Waiting") : orbitText("Bağlı","Connected")))
                            .font(.callout)
                        Spacer()
                        Button(orbitText("Bağlantıyı kes","Disconnect")) { player.disconnect() }
                    }
                    if player.issue == .denied {
                        Text(orbitText("Sistem Ayarları → Gizlilik ve Güvenlik → Otomasyon içinde Orbit için \(source.rawValue) erişimini kontrol et.",
                                       "Check Orbit’s access to \(source.rawValue) in System Settings → Privacy & Security → Automation."))
                            .font(.caption).fixedSize(horizontal:false,vertical:true)
                    }
                    if source == .spotify {
                        Toggle(orbitText("Spotify kapaklarını internetten al","Load artwork from Spotify online"),
                               isOn: Binding(get: { player.spotifyCovers },set: player.setSpotifyCovers))
                            .toggleStyle(.switch).controlSize(.small)
                        Text(orbitText("Yalnızca Spotify’ın verdiği kapak adresi i.scdn.co üzerinden açılır. Orbit görseli diske kaydetmez.",
                                       "Only Spotify’s cover URL on i.scdn.co is requested. Orbit keeps the image in memory."))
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
        Button { player.send(command) } label: {
            Image(systemName: symbol).font(.system(size: command == .play ? 17 : 14, weight: .semibold))
                .frame(width: 36, height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).help(title)
    }

    private var sourceMenu: some View {
        Menu {
            Text(orbitText("Açık oynatıcıya bağlan · Otomasyon","Connect to an open player · Automation"))
            Button("Apple Music") { player.connect(.apple) }
            Button(orbitText("Spotify ve çevrimiçi kapaklar","Spotify with online covers")) {
                player.connect(.spotify, covers:true)
            }
            Button(orbitText("Spotify · yalnızca yerel","Spotify · local only")) { player.connect(.spotify, covers:false) }
            if tile.musicSource != nil {
                Divider()
                if tile.musicSource == .spotify {
                    Toggle(orbitText("Kapakları i.scdn.co’dan al","Load covers from i.scdn.co"),
                           isOn: Binding(get:{ player.spotifyCovers },set:player.setSpotifyCovers))
                }
                Button(orbitText("Yenile","Refresh")) { player.send(.info) }.disabled(player.pending)
                Button(orbitText("Bağlantıyı kes","Disconnect")) { player.disconnect() }
            }
        } label: {
            HStack(spacing:4) {
                Text(tile.musicSource?.rawValue ?? orbitText("Bağlan","Connect"))
                Image(systemName:"chevron.down").font(.system(size:8,weight:.bold))
            }.font(.system(size:tile.musicSource == nil ? 13 : 11.5,weight:.semibold))
                .padding(.horizontal,9).frame(height:tile.musicSource == nil ? 29 : 23)
                .background(tile.musicSource == nil ? Color.rgb(0x91f5d2) : Color.black.opacity(0.78),in:Capsule())
                .foregroundStyle(tile.musicSource == nil ? Color.black : Color.white)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help(orbitText("Oynatıcı seç. macOS Otomasyon izni isteyebilir.","Select a player. macOS may ask for Automation permission."))
    }

    @ViewBuilder private var artwork: some View {
        let wantsCover = tile.musicSource == .spotify && !player.spotifyCovers && player.track != nil
        ZStack(alignment:.bottom) {
            if let image = player.cover, !tile.isPreview {
                Image(decorative:image,scale:2).resizable().aspectRatio(contentMode:.fill)
                    .frame(width:102,height:102).clipped()
            } else {
                ZStack {
                    PlayerSleeve()
                    if wantsCover {
                        Button { player.setSpotifyCovers(true) } label: {
                            VStack(spacing:4) {
                                Image(systemName:"photo.badge.arrow.down").font(.system(size:20))
                                Text(orbitText("Kapakları al","Get covers")).font(.system(size:11,weight:.semibold))
                                Text("i.scdn.co").font(.system(size:9)).opacity(0.8)
                            }.frame(width:96,height:64).contentShape(Rectangle())
                        }.buttonStyle(.plain).background(.black.opacity(0.82),in:RoundedRectangle(cornerRadius:10)).offset(y:-13)
                            .help(orbitText("Kapakları Spotify’dan internet üzerinden al","Get cover art online from Spotify"))
                    }
                }.frame(width:102,height:102)
            }
            if tile.musicSource != nil { sourceMenu.padding(.bottom,5) }
        }.frame(width:102,height:102)
            .clipShape(RoundedRectangle(cornerRadius:14,style:.continuous))
            .overlay { RoundedRectangle(cornerRadius:14,style:.continuous).strokeBorder(.white.opacity(0.2),lineWidth:0.8).allowsHitTesting(false) }
    }

    @ViewBuilder private func controls(_ track: PersonalMusicTrack, _ source: PersonalMusicSource) -> some View {
        let title = track.title.isEmpty ? orbitText("Parça yok","No track") : track.title
        let artist = track.artist.isEmpty ? (track.identity.album.isEmpty ? source.rawValue : track.identity.album) : track.artist
        VStack(alignment:.leading, spacing:0) {
            Text(title).font(.system(size:15.5,weight:.bold)).lineLimit(1)
                .frame(maxWidth:.infinity,alignment:.leading).help(title)
            Text(artist).font(.system(size:12.5,weight:.medium)).lineLimit(1)
                .opacity(0.78).frame(maxWidth:.infinity,alignment:.leading)
                .help([artist,track.identity.album].filter { !$0.isEmpty }.joined(separator:" · "))
            Spacer(minLength:0)
            PlaybackPosition(track:track,player:player)
            Spacer(minLength:0)
            HStack(spacing:0) {
                button("backward.fill",orbitText("Önceki","Previous"),.back)
                Spacer(minLength:0)
                button(track.playing ? "pause.fill" : "play.fill",track.playing ? orbitText("Duraklat","Pause") : orbitText("Oynat","Play"),.play)
                Spacer(minLength:0)
                button("forward.fill",orbitText("Sonraki","Next"),.next)
            }.disabled(player.pending)
        }
    }
    private var connect: some View {
        VStack(alignment:.leading,spacing:6) {
            Text(player.issue?.title ?? (tile.musicSource == nil ? orbitText("Oynatıcı seç","Choose player") : orbitText("Bağlanıyor…","Connecting…")))
                .font(.system(size:15.5,weight:.bold)).minimumScaleFactor(0.77)
            if let issue = player.issue, let source = tile.musicSource {
                Text(issue == .inactive ? orbitText("\(source.rawValue) uygulamasını aç","Open \(source.rawValue)") :
                     issue == .unavailable ? orbitText("Oynatıcıyı kontrol et","Check the player") :
                     orbitText("Otomasyon iznini kontrol et","Check Automation access"))
                    .font(.system(size:11.5)).opacity(0.8).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                Button { player.send(.info) } label: {
                    Text(orbitText("Yeniden dene","Retry")).font(.system(size:11.5,weight:.semibold))
                        .padding(.horizontal,10).frame(height:23).background(.white.opacity(0.13),in:Capsule())
                }.buttonStyle(.plain).disabled(player.pending)
            } else if tile.musicSource == nil {
                Text("Music · Spotify").font(.system(size:12,weight:.medium)).opacity(0.86)
                sourceMenu
            } else { ProgressView().controlSize(.small) }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    var body: some View {
        HStack(spacing:10) {
            artwork
            Group {
                if tile.isPreview {
                    VStack(alignment:.leading,spacing:4) {
                        Text("Sunlit").font(.system(size:20,weight:.bold))
                        Text("Mira West").font(.system(size:13,weight:.medium)).foregroundStyle(.white.opacity(0.78))
                        ZStack(alignment:.leading) {
                            Capsule().fill(.white.opacity(0.2))
                            Capsule().fill(Color.rgb(0xffad84)).frame(width:110*76/209)
                        }.frame(width:110,height:4).padding(.top,7)
                        HStack { Text("1:16"); Spacer(); Text("3:29") }
                            .font(.system(size:11,weight:.medium)).monospacedDigit().frame(width:110)
                    }.frame(maxWidth:.infinity,alignment:.leading).allowsHitTesting(false)
                } else if let track = player.track, let source = tile.musicSource {
                    controls(track,source)
                } else { connect }
            }.frame(width:121,height:101)
        }.foregroundStyle(.white).frame(width:252,height:118)
            .background { if !tile.isPreview { MeterVisibility(visible:$visible) } }
            .onChange(of:visible,initial:true) { _, next in player.display(client,visible:next) }
            .onChange(of:tile.musicSource) { _,_ in player.display(client,visible:visible) }
            .onDisappear { player.display(client,visible:false) }
    }
}
