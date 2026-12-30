import SwiftUI

private extension LimitProvider {
    var tint:Color {
        switch self {
        case .codex:return Color.rgb(0xe47793)
        case .claude:return Color.rgb(0xf6a47d)
        case .cursor:return Color.rgb(0xb1a6ff)
        case .copilot:return Color.rgb(0x73e9c6)
        }
    }
    var headline:String {
        switch self {
        case .codex:return orbitText("Codex limitlerin","Your Codex limits")
        case .claude:return orbitText("Oturum ve haftalık limitler","Session and weekly limits")
        case .cursor:return orbitText("Plan ve harcama limitleri","Plan and spending limits")
        case .copilot:return orbitText("Copilot kredileri","Copilot credits")
        }
    }
    var details:String {
        switch self {
        case .codex:return orbitText("Kalan yüzdeleri ve yenilenme saatlerini bu kartta takip et.","Track remaining percentages and reset times on this card.")
        case .claude:return orbitText("Claude hesabında Ayarlar → Kullanım sayfasını aç.","Open Settings → Usage in your Claude account.")
        case .cursor:return orbitText("Cursor panelinde plan kullanımını ve harcama sınırını kontrol et.","See plan usage and spending limits on your Cursor dashboard.")
        case .copilot:return orbitText("GitHub hesabında Copilot kullanımını ve plana dahil kredileri gör.","View Copilot usage and included credits on GitHub.")
        }
    }
}

struct LimitsFace:View {
    @ObservedObject var tile:Tile
    private let session:LimitSession?
    init(tile:Tile,session:LimitSession?=nil) {
        self.tile=tile
        self.session=session
    }

    // This instance is never registered for refresh and cannot reach the CLI.
    private static let illustration=LimitSession(runner:{_,_ in .init()})

    var body:some View {
        ActiveLimitsFace(tile:tile,session:tile.isPreview ? Self.illustration:(session ?? .shared))
            .allowsHitTesting(!tile.isPreview)
    }

    static func sample(at date:Date)->LimitReading {
        LimitReading(windows:[
            .init(minutes:300,remaining:68,reset:date+3*3600),
            .init(minutes:10080,remaining:42,reset:date+2*86400)
        ],date:date)
    }
}

private struct ActiveLimitsFace:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:LimitSession
    @State private var browserFailed=false
    @State private var confirmLogout=false
    @State private var refreshID=UUID()
    @State private var visible=false
    @Environment(\.catalogSampleTime) private var sampleTime
    private var sample:Bool { tile.isPreview && provider == .codex }
    private var reading:LimitReading? {
        if sample {return LimitsFace.sample(at:sampleTime ?? .now)}
        guard native && session.connected && warning?.involvesKeychain != true else{return nil}
        return session.reading
    }
    private var provider:LimitProvider {tile.limitProvider}
    private var native:Bool {provider == .codex && !tile.isPreview}
    private var warning:LimitFailure? {browserFailed ? .browser : native ? session.failure : nil}

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Image(systemName:"gauge.with.dots.needle.50percent").foregroundStyle(provider.tint)
                Text(orbitText("AI kullanım sınırları","AI Usage Limits")).font(.system(size:17,weight:.bold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                if sample || (native && session.connected) {
                    Button {session.perform(.refresh)} label:{Image(systemName:"arrow.clockwise").frame(width:28,height:28).contentShape(Rectangle())}
                        .disabled(session.busy || session.retryBlocked).help(orbitText("Yenile","Refresh"))
                        .accessibilityLabel(orbitText("Yenile","Refresh"))
                    Button {confirmLogout=true} label:{Image(systemName:"rectangle.portrait.and.arrow.right").frame(width:28,height:28).contentShape(Rectangle())}
                        .disabled(session.busy).help(orbitText("Orbit’teki Codex oturumunu kapat","Sign out of Codex in Orbit"))
                        .accessibilityLabel(orbitText("Orbit’teki Codex oturumunu kapat","Sign out of Codex in Orbit"))
                }
                Button {dashboard()} label:{Image(systemName:"arrow.up.right.square").frame(width:28,height:28).contentShape(Rectangle())}
                    .help(orbitText("Kullanım sayfasını aç","Open usage page"))
                        .accessibilityLabel(orbitText("Kullanım sayfasını aç","Open usage page"))
            }.font(.system(size:15,weight:.medium))
            HStack(spacing:2) {
                ForEach(LimitProvider.allCases) { option in
                    Button {
                        browserFailed=false
                        tile.limitProvider=option
                    } label:{
                        Text(option == .copilot ? "Copilot":option.name)
                            .font(.system(size:12,weight:.semibold,design:.rounded))
                            .foregroundStyle(option == provider ? Color.rgb(0x0A0C10) : Color.white.opacity(0.83))
                            .frame(maxWidth:.infinity).frame(height:28).contentShape(Rectangle())
                            .background(option == provider ? option.tint:Color.clear,in:Capsule())
                    }.accessibilityAddTraits(option == provider ? .isSelected:[])
                }
            }.padding(3).background(.white.opacity(0.08),in:Capsule()).disabled(native && session.busy)
            if let reading {
                if sample {
                    gauges(reading,at:reading.date)
                } else {
                    InkReadings(minimumInterval:1,paused:!visible) { date in
                        gauges(reading,at:date)
                    }
                }
            } else {
                if native,let retry=session.retryAt {
                    InkReadings(minimumInterval:1,paused:!visible) { date in
                        intro(retry:LimitClock.retry(retry,at:date))
                    }
                } else {intro(retry:nil)}
            }
        }.padding(.horizontal,18).padding(.vertical,16).frame(width:386,height:252)
          .buttonStyle(.plain)
          .onChange(of:provider) { _,_ in browserFailed=false }
          .background {if native {MeterVisibility(visible:$visible).accessibilityHidden(true)}}
          .onChange(of:native && visible,initial:true) { _,active in
              if !tile.isPreview {session.setVisible(refreshID,active)}
          }
          .onDisappear {if native {session.setVisible(refreshID,false)}}
          .alert(orbitText("Codex oturumu kapatılsın mı?","Sign out of Codex?"),isPresented:$confirmLogout) {
              Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
              Button(orbitText("Çıkış yap","Sign out"),role:.destructive){session.perform(.logout)}
          } message:{
              Text(orbitText("Bu Mac’teki tüm Orbit kartları bağlantıyı kesecek. Editöründeki oturum açık kalır.","Disconnect all Orbit widgets on this Mac. Your editor stays signed in."))
          }
    }

    private func gauges(_ reading:LimitReading,at now:Date)->some View {
        VStack(spacing:11) {
            HStack(spacing:9) {
                ForEach(reading.presentation(at:now)) { window in
                    LimitGauge(window:window, tint:provider.tint,
                               current:warning == nil && !reading.isStale(at:now),now:now)
                        .id(window.label)
                }
            }
            HStack(spacing:6) {
                if session.busy {ProgressView().controlSize(.mini)}
                if let warning {
                    Text(LimitClock.retry(session.retryAt,at:now) ?? warning.message).foregroundStyle(.orange).lineLimit(2).help(warning.message)
                    Spacer(minLength:2)
                    Text(orbitText("Son ölçüm ","Last reading ")+LimitClock.age(reading.date,at:now)).monospacedDigit().fixedSize()
                } else {
                    Circle().fill(reading.isStale(at:now) ? Color.orange : Metrics.mint).frame(width:6,height:6)
                    Text(reading.isStale(at:now) ? orbitText("Son ölçüm","Last reading"):orbitText("Güncellendi","Updated"))
                    Text(LimitClock.age(reading.date,at:now)).monospacedDigit().help(OrbitFormat.current.time(reading.date))
                    Spacer()
                    Text("Codex").fontWeight(.semibold)
                }
            }.font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.83))
        }
    }

    private func dashboard() {
        browserFailed = !NSWorkspace.shared.open(provider.dashboard)
    }
    private func intro(retry:String?)->some View {
        let isWeb = provider != .codex || warning == .missingCLI
        let waiting = native && session.busy
        let keychain = warning?.involvesKeychain == true
        let heading = warning == .missingKeychain ? orbitText("Anahtar zinciri bulunamadı","No default keychain") :
            keychain ? orbitText("Anahtar zincirine erişilemedi","Keychain unavailable"):provider.headline
        let label = waiting ? (session.authorizing ? orbitText("Tarayıcıda giriş yap","Sign in in your browser"):orbitText("Bağlanıyor…","Connecting…")) : heading
        let detail = waiting ? orbitText("Giriş tamamlanınca bu kart kendiliğinden güncellenir.","This card will update when sign-in is complete.") : warning?.message ?? provider.details
        let title = waiting ? orbitText("İptal","Cancel") : isWeb ? LimitProvider.usageAction :
            (keychain || (native && session.connected) ? orbitText("Tekrar dene","Try again"):orbitText("ChatGPT ile giriş yap","Sign in with ChatGPT"))
        return VStack(alignment:.leading,spacing:12) {
            HStack(spacing:14) {
                ZStack {
                    Circle().fill(provider.tint.opacity(0.12))
                    Circle().strokeBorder(provider.tint.opacity(0.6),lineWidth:1.5)
                    if waiting {ProgressView().controlSize(.small)}
                    else {Image(systemName:isWeb ? "safari":keychain ? "key.fill":"person.crop.circle.badge.checkmark").font(.system(size:26)).foregroundStyle(keychain ? Metrics.amber:provider.tint)}
                }.frame(width:60,height:60).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:5) {
                    Text(label).font(.system(size:16,weight:.bold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.85)
                    Text(detail).font(.system(size:12)).foregroundStyle(.white.opacity(0.83)).lineLimit(3).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(height:78)
            HStack(spacing:8) {
                Button {
                    browserFailed=false
                    if waiting { session.cancel() }
                    else if isWeb { dashboard() }
                    else { session.perform(session.connected ? .refresh:.connect) }
                } label:{
                    HStack(spacing:7){
                        Image(systemName:waiting ? "xmark":isWeb ? "arrow.up.right":"lock.fill")
                        Text(retry ?? title)
                    }.font(.system(size:12,weight:.bold)).frame(maxWidth:.infinity).frame(height:35)
                        .foregroundStyle(Color.rgb(0x0A0C10)).background(provider.tint,in:Capsule())
                }.disabled(retry != nil)
                if !isWeb && !waiting {
                    Button {dashboard()} label:{
                        Label(orbitText("Web’de aç","Open web"),systemImage:"safari").font(.system(size:12,weight:.medium))
                            .padding(.horizontal,14).frame(height:35).background(.white.opacity(0.10),in:Capsule())
                    }
                }
                if warning == .missingCLI {
                    Button(orbitText("Tekrar dene","Retry")){session.perform(session.connected ? .refresh:.connect)}.font(.caption)
                }
            }
        }
    }
}

struct LimitGauge: View {
    let window: LimitWindowDisplay
    let tint: Color
    let current: Bool
    var now:Date = .now
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func fraction(_ window: LimitWindowDisplay) -> Double? {
        guard !window.refreshing, let number = window.remaining,
              number.isFinite, (0...100).contains(number) else { return nil }
        return number / 100
    }

    var body: some View {
        let fraction = Self.fraction(window)
        let color = (fraction ?? 1) < 0.15 ? Metrics.amber : window.id == 0 ? tint : Metrics.mint
        VStack(alignment: .leading, spacing: 6) {
            Text(window.label).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(fraction == nil ? "—" : window.percentage)
                    .font(.system(size: 29, weight: .bold, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.58)
                if fraction != nil { Text(orbitText("kaldı","left")).font(.system(size: 12, weight: .medium)) }
            }
            GeometryReader { geo in
                if let fraction {
                    Capsule().fill(.white.opacity(0.16)).overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: geo.size.width * fraction)
                            .animation(reduced || !current ? nil : .easeOut(duration: 0.18), value: fraction)
                    }
                } else {
                    Capsule().strokeBorder(.white.opacity(0.5), style: .init(lineWidth: 1, dash: [3, 3]))
                }
            }.frame(height: 8).accessibilityHidden(true)
            Group {
                if let renewal = window.renewal {
                    Label(LimitClock.remaining(until:window.reset,at:now) ?? renewal, systemImage:"arrow.clockwise")
                        .monospacedDigit().help(renewal).accessibilityLabel(renewal)
                } else { Text(orbitText("Zaman belirtilmedi","No reset time")) }
            }.font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(.white.opacity(0.82))
        }.frame(maxWidth: .infinity, alignment: .leading).padding(11)
            .background(.white.opacity(0.075), in:RoundedRectangle(cornerRadius: 15))
            .accessibilityElement(children: .combine)
    }
}

struct LimitSettings:View {
    @ObservedObject var tile:Tile
    var body:some View {
        if tile.inkDesign == .limits {
            RingSelection(tile:tile)
        } else {
            Picker(orbitText("Sağlayıcı","Provider"),selection:$tile.limitProvider) {
                ForEach(LimitProvider.allCases){ provider in Text(provider.name).tag(provider) }
            }
        }
        if tile.limitProvider == .codex || (tile.inkDesign == .limits && tile.alternateLimit == .codex) {
            Text(orbitText("Masaüstündeki karttan ChatGPT ile giriş yap. İmzalı Codex aracı, oturumu Orbit için ayrı olarak Anahtar Zinciri’nde saklar. Geri sayım saniyelik. Kart açıkken limitler bildirimle ve dakikalık kontrolle yenilenir.","Sign in with ChatGPT on the desktop card. The signed Codex tool stores a separate Orbit session in Keychain. The countdown ticks every second. Visible cards receive updates and check once a minute."))
        } else {
            Text(orbitText("Kullanım bilgileri sağlayıcının kendi sayfasında açılır. Giriş tarayıcıda yapılır. Orbit bu hesaba erişmez.","Usage opens on the provider’s website. You sign in in the browser. Orbit has no access to this account."))
        }
        Link(orbitText("Kullanım sayfasını aç","Open usage page"),destination:tile.limitProvider.dashboard)
    }
}
