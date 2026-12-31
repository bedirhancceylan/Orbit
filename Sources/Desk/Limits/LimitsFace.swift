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
        case .claude:return orbitText("Claude Code ile bir kez giriş yap. Oturum ve haftalık limitlerin bu kartta görünsün.","Sign in once with Claude Code to see your session and weekly limits on this card.")
        case .cursor:return orbitText("Cursor panelinde plan kullanımını ve harcama sınırını kontrol et.","See plan usage and spending limits on your Cursor dashboard.")
        case .copilot:return orbitText("GitHub hesabında Copilot kullanımını ve plana dahil kredileri gör.","View Copilot usage and included credits on GitHub.")
        }
    }
}

struct LimitsFace:View {
    @ObservedObject var tile:Tile
    private let session:LimitSession?
    private let claude:LimitSession?
    init(tile:Tile,session:LimitSession?=nil,claude:LimitSession?=nil) {
        self.tile=tile
        self.session=session
        self.claude=claude
    }

    // This instance is never registered for refresh and cannot reach the CLI.
    private static let illustration=LimitSession(runner:{_,_ in .init()})

    var body:some View {
        // A separate identity ends one provider's visibility before the
        // other's begins. Their sessions never observe each other.
        let claudeCard=tile.limitProvider == .claude
        ActiveLimitsFace(tile:tile,session:tile.isPreview ? Self.illustration:claudeCard ? (claude ?? .claude):(session ?? .shared))
            .id(claudeCard)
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
    private var native:Bool {provider.live && !tile.isPreview}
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
                        .disabled(session.busy).help(provider.signOut)
                        .accessibilityLabel(provider.signOut)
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
        }.padding(.horizontal,WidgetSize.inset).padding(.vertical,WidgetSize.inset)
          .frame(width:WidgetSize.width,height:WidgetSize.width)
          .buttonStyle(.plain)
          .onChange(of:provider) { _,_ in browserFailed=false }
          .background {if native {MeterVisibility(visible:$visible).accessibilityHidden(true)}}
          .onChange(of:native && visible,initial:true) { _,active in
              if !tile.isPreview {session.setVisible(refreshID,active)}
          }
          // The provider has already changed here. Asking it whether it is live
          // would leave this session reading for a card that is gone.
          .onDisappear {if !tile.isPreview {session.setVisible(refreshID,false)}}
          .alert(provider.signOutQuestion,isPresented:$confirmLogout) {
              Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
              Button(orbitText("Çıkış yap","Sign out"),role:.destructive){session.perform(.logout)}
          } message:{
              Text(provider.signOutNote)
          }
    }

    private func gauges(_ reading:LimitReading,at now:Date)->some View {
        VStack(spacing:11) {
            VStack(spacing:8) {
                ForEach(reading.featured(at:now)) { window in
                    LimitGauge(window:window, tint:provider.tint,
                               current:warning == nil && !reading.isStale(at:now),warm:provider == .claude,now:now)
                        .id(window.label)
                }
            }.help(reading.presentation(at:now).map{$0.label+" · "+(LimitWindowDisplay.left($0.remaining) ?? $0.percentage)}.joined(separator:"\n"))
            HStack(spacing:6) {
                if session.busy {ProgressView().controlSize(.mini)}
                if let warning {
                    let message=warning.message(for:provider)
                    Text(LimitClock.retry(session.retryAt,at:now) ?? message).foregroundStyle(.orange).lineLimit(2).help(message)
                    Spacer(minLength:2)
                    Text(orbitText("Son ölçüm ","Last reading ")+LimitClock.age(reading.date,at:now)).monospacedDigit().fixedSize()
                } else {
                    Circle().fill(reading.isStale(at:now) ? Color.orange : Metrics.mint).frame(width:6,height:6)
                    Text(reading.isStale(at:now) ? orbitText("Son ölçüm","Last reading"):orbitText("Güncellendi","Updated"))
                    Text(LimitClock.age(reading.date,at:now)).monospacedDigit().help(OrbitFormat.current.time(reading.date))
                    Spacer()
                    Text(provider.name).fontWeight(.semibold)
                }
            }.font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.83))
        }
    }

    private func dashboard() {
        browserFailed = !NSWorkspace.shared.open(provider.dashboard)
    }
    private func intro(retry:String?)->some View {
        let needsTool = warning?.needsTool == true
        let isWeb = !provider.live || needsTool
        let waiting = native && session.busy
        let keychain = warning?.involvesKeychain == true
        let heading = warning == .missingKeychain ? orbitText("Anahtar zinciri bulunamadı","No default keychain") :
            keychain ? orbitText("Anahtar zincirine erişilemedi","Keychain unavailable"):provider.headline
        let label = waiting ? (session.authorizing ? orbitText("Tarayıcıda giriş yap","Sign in in your browser"):orbitText("Bağlanıyor…","Connecting…")) : heading
        let detail = waiting ? orbitText("Giriş tamamlanınca bu kart kendiliğinden güncellenir.","This card will update when sign-in is complete.") : warning?.message(for:provider) ?? provider.details
        let title = waiting ? orbitText("İptal","Cancel") : needsTool ? provider.helpAction : isWeb ? LimitProvider.usageAction :
            (keychain || (native && session.connected) ? orbitText("Tekrar dene","Try again"):provider.signIn)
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
            }.frame(minHeight:78,maxHeight:.infinity)
            HStack(spacing:8) {
                Button {
                    browserFailed=false
                    if waiting { session.cancel() }
                    else if needsTool { browserFailed = !NSWorkspace.shared.open(provider.helpPage) }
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
                if needsTool {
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
    /// The provider's own hue is close to amber, so little left turns red instead.
    var warm = false
    var now:Date = .now
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func fraction(_ window: LimitWindowDisplay) -> Double? {
        guard !window.refreshing, let number = window.remaining,
              number.isFinite, (0...100).contains(number) else { return nil }
        return number / 100
    }
    /// The color follows the value alone. Neither the place of a window nor its name changes it.
    static func color(_ fraction: Double?, tint: Color, low: Color) -> Color {
        (fraction ?? 1) < 0.15 ? low : tint
    }

    var body: some View {
        let fraction = Self.fraction(window)
        let color = Self.color(fraction, tint: tint, low: warm ? Color.rgb(0xff6b57) : Metrics.amber)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(window.label).font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                Text(fraction == nil ? "—" : window.percentage)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.58)
                if fraction != nil { Text(LimitWindowDisplay.leftWord).font(.system(size: 12, weight: .medium)) }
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
                    Label(LimitClock.remaining(until:window.reset,at:now) ?? renewal, systemImage:"clock")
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
        }
        if tile.limitProvider == .claude || (tile.inkDesign == .limits && tile.alternateLimit == .claude) {
            Text(orbitText("Masaüstündeki karttan Claude Code ile giriş yap. İmzalı Claude Code, girişi tarayıcıda tamamlar ve oturumu Orbit için ayrı olarak Anahtar Zinciri’nde saklar. Orbit parola, çerez veya erişim anahtarı almaz. Geri sayım saniyelik. Kart açıkken limitler iki dakikada bir okunur. Okuma, kullanım hakkından düşmez.","Sign in with Claude Code on the desktop card. The signed Claude Code completes sign-in in your browser and stores a separate Orbit session in Keychain. Orbit receives no password, cookie or token. The countdown ticks every second. Visible cards read the limits every two minutes, which uses none of your allowance."))
        }
        if !tile.limitProvider.live && tile.alternateLimit?.live != true {
            Text(orbitText("Kullanım bilgileri sağlayıcının kendi sayfasında açılır. Giriş tarayıcıda yapılır. Orbit bu hesaba erişmez.","Usage opens on the provider’s website. You sign in in the browser. Orbit has no access to this account."))
        }
        Link(orbitText("Kullanım sayfasını aç","Open usage page"),destination:tile.limitProvider.dashboard)
    }
}
