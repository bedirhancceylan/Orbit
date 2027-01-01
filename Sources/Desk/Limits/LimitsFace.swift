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
    private enum Control:Hashable {case retry,menu}
    @FocusState private var focused:Control?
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
    private var answered:Bool {warning==nil && !session.busy}

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                WorkTitleMenu(title:provider.name,label:orbitText("Sağlayıcı","Provider"),detail:orbitText("AI kullanım sınırları","AI usage limits"),
                              enabled:!(native && session.busy),commands:providers)
                WorkMenu(orbitText("Seçenekler","Options"),options).focused($focused,equals:.menu)
            }.frame(height:36)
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
          // A new reading needs no other try. The menu has the same command.
          .keyboardPass($focused,when:answered) {$0 == .retry && answered ? .menu:nil}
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

    private var providers:[WorkCommand] {
        LimitProvider.allCases.map {option in
            WorkCommand(option.name,checked:option == provider) {
                browserFailed=false
                tile.limitProvider=option
            }
        }
    }
    /// The card reads by itself. Reading again, the page of the provider and signing out are rare.
    private var options:[WorkCommand] {
        let connected=native && session.connected
        return [
            WorkCommand(orbitText("Yenile","Refresh"),"arrow.clockwise",enabled:connected && !session.busy && !session.retryBlocked) {session.perform(.refresh)},
            WorkCommand(orbitText("Kullanım sayfasını aç","Open usage page"),"arrow.up.right.square") {dashboard()}
        ] + (connected ? [WorkCommand(provider.signOut+"…","rectangle.portrait.and.arrow.right",destructive:true,enabled:!session.busy,separated:true) {confirmLogout=true}]:[])
    }

    private func gauges(_ reading:LimitReading,at now:Date)->some View {
        VStack(spacing:0) {
            LimitBars(windows:reading.featured(at:now),provider:provider,fresh:warning == nil && !reading.isStale(at:now),now:now)
                .help(reading.presentation(at:now).map{$0.label+" · "+(LimitWindowDisplay.left($0.remaining) ?? $0.percentage)}.joined(separator:"\n"))
            state(reading,at:now)
        }
    }
    /// How old the numbers are, or why they are. The time stands still until a new reading comes.
    private func state(_ reading:LimitReading,at now:Date)->some View {
        let stamp=LimitClock.stamp(reading.date,at:now),stale=reading.isStale(at:now)
        return HStack(alignment:.bottom,spacing:8) {
            if let warning {
                Text(LimitClock.retry(session.retryAt,at:now) ?? warning.message(for:provider)).font(.system(size:12,weight:.medium))
                    .foregroundStyle(WorkInk.gold).monospacedDigit().lineLimit(2).minimumScaleFactor(0.92).help(warning.message(for:provider)+"\n"+orbitText("Son ölçüm ","Last reading ")+stamp)
            } else {
                Text((stale ? orbitText("Son ölçüm ","Last reading "):orbitText("Güncellendi ","Updated "))+stamp)
                    .workType(11,stale ? WorkInk.gold:WorkInk.gray).monospacedDigit()
            }
            Spacer(minLength:0)
            let rest=session.busy || session.retryBlocked
            // It goes at once. Under the keyboard it waits for the answer, while the warning may already be gone.
            if native,rest ? focused == .retry && !answered:warning != nil {
                Button {if !rest {session.perform(.refresh)}} label:{
                    Text(orbitText("Tekrar dene","Retry")).workType(12,WorkInk.ice,.semibold).fixedSize().contentShape(Rectangle())
                }.focused($focused,equals:.retry).opacity(rest ? 0.42:1)
            }
            if session.busy {ProgressView().controlSize(.mini)}
        }.frame(height:warning == nil ? 16:30,alignment:.bottom)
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
        let title = waiting ? orbitText("Vazgeç","Cancel") : needsTool ? provider.helpAction : isWeb ? LimitProvider.usageAction :
            (keychain || (native && session.connected) ? orbitText("Tekrar dene","Retry"):provider.signIn)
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
                        // The button beside it holds a long name, so this one has a single word.
                        Label(orbitText("Tarayıcı","Browser"),systemImage:"safari").font(.system(size:12,weight:.medium))
                            .padding(.horizontal,14).frame(height:35).background(.white.opacity(0.10),in:Capsule())
                    }.help(orbitText("Tarayıcıda aç","Open in browser")).accessibilityLabel(orbitText("Tarayıcıda aç","Open in browser"))
                }
                if needsTool {
                    Button(orbitText("Tekrar dene","Retry")){session.perform(session.connected ? .refresh:.connect)}.font(.caption)
                }
            }
        }
    }
}

/// The first period large, the longer ones below it. Nothing stands in a frame of its own.
struct LimitBars:View {
    let windows:[LimitWindowDisplay]
    let provider:LimitProvider
    let fresh:Bool
    let now:Date
    var body:some View {
        VStack(alignment:.leading,spacing:windows.count>2 ? 8:24) {
            ForEach(windows) {window in
                LimitGauge(window:window,tint:provider.tint,current:fresh,warm:provider == .claude,lead:window.id == windows.first?.id,now:now)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
    }
}

struct LimitGauge: View {
    let window: LimitWindowDisplay
    let tint: Color
    let current: Bool
    /// The provider's own hue is close to amber, so little left turns red instead.
    var warm = false
    /// The first period of a card, drawn large.
    var lead = false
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
        VStack(alignment: .leading, spacing: 0) {
            if lead {
                Text(window.label).workType(15, WorkInk.white, .semibold).frame(height: 18)
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Text(fraction == nil ? "—" : window.percentage).font(.system(size: 46, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.5).workReading(window.percentage)
                    if fraction != nil { Text(LimitWindowDisplay.leftWord).workType(17, WorkInk.gray) }
                }.frame(height: 46)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(window.label).workType(14, WorkInk.white, .semibold)
                    Spacer(minLength: 0)
                    Text(fraction == nil ? "—" : LimitWindowDisplay.left(window.remaining) ?? window.percentage)
                        .workType(15, WorkInk.white, .semibold).layoutPriority(1).workReading(window.percentage)
                }.frame(height: 20)
            }
            bar(fraction).frame(height: lead ? 10 : 6).padding(.top, lead ? 3 : 2).accessibilityHidden(true)
            Text(LimitClock.renewal(window, at: now)).workType(lead ? 13 : 12, WorkInk.gray).padding(.top, lead ? 6 : 4)
                .help(window.renewal ?? "").accessibilityLabel(window.renewal ?? LimitClock.renewal(window, at: now))
        }.monospacedDigit().frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    @ViewBuilder private func bar(_ fraction: Double?) -> some View {
        GeometryReader { geo in
            if let fraction {
                Capsule().fill(WorkInk.white.opacity(0.16)).overlay(alignment: .leading) {
                    Capsule().fill(Self.color(fraction, tint: tint, low: warm ? Color.rgb(0xff6b57) : Metrics.amber))
                        .frame(width: geo.size.width * fraction)
                        .animation(reduced || !current ? nil : .easeOut(duration: 0.18), value: fraction)
                }
            } else {
                Capsule().strokeBorder(WorkInk.white.opacity(0.5), style: .init(lineWidth: 1, dash: [3, 3]))
            }
        }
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
            Text(orbitText("Masaüstündeki karttan ChatGPT ile giriş yap. İmzalı Codex aracı, oturumu Orbit için ayrı olarak Anahtar Zinciri’nde saklar. Kart açıkken limitler bildirimle ve dakikalık kontrolle yenilenir.","Sign in with ChatGPT on the desktop card. The signed Codex tool stores a separate Orbit session in Keychain. Visible cards receive updates and check once a minute."))
        }
        if tile.limitProvider == .claude || (tile.inkDesign == .limits && tile.alternateLimit == .claude) {
            Text(orbitText("Masaüstündeki karttan Claude Code ile giriş yap. İmzalı Claude Code, girişi tarayıcıda tamamlar ve oturumu Orbit için ayrı olarak Anahtar Zinciri’nde saklar. Orbit parola, çerez veya erişim anahtarı almaz. Kart açıkken limitler iki dakikada bir okunur. Okuma, kullanım hakkından düşmez.","Sign in with Claude Code on the desktop card. The signed Claude Code completes sign-in in your browser and stores a separate Orbit session in Keychain. Orbit receives no password, cookie or token. Visible cards read the limits every two minutes, which uses none of your allowance."))
        }
        if !tile.limitProvider.live && tile.alternateLimit?.live != true {
            Text(orbitText("Kullanım bilgileri sağlayıcının kendi sayfasında açılır. Giriş tarayıcıda yapılır. Orbit bu hesaba erişmez.","Usage opens on the provider’s website. You sign in in the browser. Orbit has no access to this account."))
        }
        Link(orbitText("Kullanım sayfasını aç","Open usage page"),destination:tile.limitProvider.dashboard)
    }
}
