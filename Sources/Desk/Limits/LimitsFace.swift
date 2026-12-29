import SwiftUI

private extension LimitProvider {
    var tint:Color {
        switch self {
        case .codex:return Color.rgb(0x81b6ff)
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

    var body:some View {
        if tile.isPreview {
            // A gallery example must not instantiate the shared session.
            VStack(alignment:.leading,spacing:24) {
                Text(orbitText("AI kullanım sınırları","AI Usage Limits")).font(.headline)
                example(orbitText("5 saatlik","5 hours"),68,Metrics.cyan)
                example(orbitText("Haftalık","Weekly"),42,Metrics.mint)
            }.padding(22).allowsHitTesting(false).accessibilityHidden(true)
        } else {
            ActiveLimitsFace(tile:tile,session:session ?? .shared)
        }
    }

    private func example(_ label:String,_ number:Double,_ tint:Color)->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {Text(label);Spacer();Text(LimitWindowDisplay.percentage(number)).bold()}
            ProgressView(value:number,total:100).tint(tint)
        }
    }
}

private struct ActiveLimitsFace:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:LimitSession
    @State private var browserFailed=false
    @State private var confirmLogout=false
    @State private var refreshID=UUID()
    private var provider:LimitProvider {tile.limitProvider}
    private var native:Bool {provider == .codex && !tile.isPreview}
    private var warning:LimitFailure? {browserFailed ? .browser : native ? session.failure : nil}

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Image(systemName:"gauge.with.dots.needle.50percent").foregroundStyle(provider.tint)
                Text(orbitText("AI kullanım sınırları","AI Usage Limits")).font(.system(size:17,weight:.bold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                if native && session.connected {
                    Button {session.perform(.refresh)} label:{Image(systemName:"arrow.clockwise").frame(width:24,height:24)}
                        .disabled(session.busy).help(orbitText("Yenile","Refresh"))
                        .accessibilityLabel(orbitText("Yenile","Refresh"))
                    Button {confirmLogout=true} label:{Image(systemName:"rectangle.portrait.and.arrow.right").frame(width:24,height:24)}
                        .disabled(session.busy).help(orbitText("Orbit’teki Codex oturumunu kapat","Sign out of Codex in Orbit"))
                        .accessibilityLabel(orbitText("Orbit’teki Codex oturumunu kapat","Sign out of Codex in Orbit"))
                }
                Button {dashboard()} label:{Image(systemName:"arrow.up.right.square").frame(width:24,height:24)}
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
                            .foregroundStyle(option == provider ? .white : .white.opacity(0.74))
                            .frame(maxWidth:.infinity).frame(height:27).contentShape(Rectangle())
                            .background(option == provider ? option.tint.opacity(0.27):Color.clear,in:Capsule())
                    }.accessibilityAddTraits(option == provider ? .isSelected:[])
                }
            }.padding(3).background(.black.opacity(0.16),in:Capsule()).disabled(native && session.busy)
            if native,let reading=session.reading,session.connected,warning?.involvesKeychain != true {
                TimelineView(.explicit(reading.displayDates())) { context in
                    VStack(spacing:11) {
                        HStack(spacing:9) {
                            ForEach(reading.presentation(at:context.date)) { window in
                                gauge(window)
                            }
                        }
                        HStack(spacing:6) {
                            if session.busy {ProgressView().controlSize(.mini)}
                            if let warning {
                                Text(warning.message).foregroundStyle(.orange).lineLimit(2)
                            } else {
                                Circle().fill(reading.isStale(at:context.date) ? Color.orange : Metrics.mint).frame(width:6,height:6)
                                Text(reading.isStale(at:context.date) ? orbitText("Son ölçüm","Last reading"):orbitText("Güncellendi","Updated"))
                                Text(OrbitFormat.current.time(reading.date))
                                Spacer()
                                Text("Codex").fontWeight(.semibold)
                            }
                        }.font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.8))
                    }
                }
            } else {
                intro
            }
        }.padding(.horizontal,18).padding(.vertical,16).frame(width:386,height:252)
          .buttonStyle(.plain).disabled(tile.isPreview)
          .onChange(of:provider) { _,_ in browserFailed=false }
          .onAppear {session.setVisible(refreshID,native)}
          .onChange(of:native) { _,visible in session.setVisible(refreshID,visible) }
          .onDisappear {session.setVisible(refreshID,false)}
          .alert(orbitText("Codex oturumu kapatılsın mı?","Sign out of Codex?"),isPresented:$confirmLogout) {
              Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
              Button(orbitText("Çıkış yap","Sign out"),role:.destructive){session.perform(.logout)}
          } message:{
              Text(orbitText("Bu Mac’teki tüm Orbit kartları bağlantıyı kesecek. Editöründeki oturum açık kalır.","Disconnect all Orbit widgets on this Mac. Your editor stays signed in."))
          }
    }

    private func dashboard() {
        browserFailed = !NSWorkspace.shared.open(provider.dashboard)
    }
    private var intro:some View {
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
                    Circle().stroke(provider.tint.opacity(0.22),lineWidth:5)
                    Circle().trim(from:0.08,to:0.67).stroke(AngularGradient(colors:[.white,provider.tint,provider.tint.opacity(0.32)],center:.center),
                                                            style:StrokeStyle(lineWidth:5,lineCap:.round)).rotationEffect(.degrees(128))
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
                        Text(title)
                    }.font(.system(size:12,weight:.bold)).frame(maxWidth:.infinity).frame(height:35)
                        .background(LinearGradient(colors:[.rgb(0x4276e9),.rgb(0x7053d8)],startPoint:.leading,endPoint:.trailing),in:Capsule())
                }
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
    private func gauge(_ w:LimitWindowDisplay)->some View {
        let color=(w.remaining ?? 100)<15 ? Metrics.amber:w.id==0 ? provider.tint:Metrics.mint
        return VStack(alignment:.leading,spacing:7) {
            Text(w.label).font(.system(size:12,weight:.semibold)).foregroundStyle(.white.opacity(0.85))
            HStack(alignment:.firstTextBaseline,spacing:5) {
                Text(w.percentage)
                    .font(.system(size:26,weight:.bold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.67)
                if w.remaining != nil {Text(orbitText("kaldı","left")).font(.caption)}
            }
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.13)).overlay(alignment:.leading) {
                    Capsule().fill(color).frame(width:geo.size.width * (w.remaining ?? 0)/100)
                }
            }.frame(height:5)
            Group {
                if let renewal=w.renewal {
                    Label(renewal,systemImage:"arrow.clockwise")
                } else {Text(orbitText("Zaman belirtilmedi","No reset time"))}
            }.font(.system(size:11,weight:.medium)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.white.opacity(0.78))
        }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
            .background(.white.opacity(0.085),in:RoundedRectangle(cornerRadius:15))
            .accessibilityElement(children:.combine)
    }
}

struct LimitSettings:View {
    @ObservedObject var tile:Tile
    var body:some View {
        Picker(orbitText("Sağlayıcı","Provider"),selection:$tile.limitProvider) {
            ForEach(LimitProvider.allCases){ provider in Text(provider.name).tag(provider) }
        }
        if tile.limitProvider == .codex {
            Text(orbitText("Masaüstündeki karttan ChatGPT ile giriş yap. İmzalı Codex aracı, oturumu Orbit için ayrı olarak Anahtar Zinciri’nde saklar. Kart görünürken dakikada bir yenilenir.","Sign in with ChatGPT on the desktop card. The signed Codex tool stores a separate Orbit session in Keychain. Refreshes every minute while visible."))
        } else {
            Text(orbitText("Kullanım bilgileri sağlayıcının kendi sayfasında açılır. Giriş tarayıcıda yapılır. Orbit bu hesaba erişmez.","Usage opens on the provider’s website. You sign in in the browser. Orbit has no access to this account."))
        }
        Link(orbitText("Kullanım sayfasını aç","Open usage page"),destination:tile.limitProvider.dashboard)
    }
}
