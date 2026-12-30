import SwiftUI

private extension FriendState {
    var tint:Color {
        switch self {case .study:return Metrics.mint;case .rest:return Metrics.amber;case .away:return .rgb(0xBBC2CF);case .idle:return Metrics.cyan}
    }
}
private struct PeerAvatar:View {
    var name:String
    var state:FriendState
    var body:some View {
        Text(String(name.prefix(1)).uppercased()).font(.system(size:16,weight:.bold,design:.rounded)).foregroundStyle(.white)
            .frame(width:33,height:33).background(.white.opacity(0.12),in:Circle())
            .overlay(alignment:.bottomTrailing){
                Circle().fill(state.tint).stroke(.black.opacity(0.7),lineWidth:1.5).frame(width:11,height:11)
                    .readingChange(state)
            }
            .accessibilityHidden(true)
    }
}
struct FriendsFace:View {
    @ObservedObject var tile:Tile
    /// A shape for the catalog only. The desktop card shows measured days.
    private static let example:[CGFloat]=[0.42,0.68,0.35,0.86,0.58,0.24,1]
    var body:some View {
        if !tile.isPreview,let desk=tile.desktop {
            CircleDashboard(model:desk.social,circle:desk.social.circle,focus:desk.focus,desk:desk)
        } else {
            VStack(alignment:.leading,spacing:16){
                Label(orbitText("Çalışıyorum","Study Status"),systemImage:"book.fill").font(.title3.bold())
                HStack(alignment:.bottom,spacing:9) {
                    ForEach(Self.example.indices,id:\.self) { day in
                        Capsule().fill(LinearGradient(colors:[Metrics.cyan,Metrics.blue.opacity(day == 6 ? 1:0.45)],startPoint:.top,endPoint:.bottom))
                            .frame(maxWidth:.infinity).frame(height:104*Self.example[day])
                    }
                }.frame(height:104,alignment:.bottom).accessibilityHidden(true)
                Text(orbitText("Sayaçların çalışırken günlük süreni takip et","Track your day as your timers run")).font(.system(size:21,weight:.semibold,design:.rounded))
                Label(orbitText("Sunucu gerekmez","No server needed"),systemImage:"lock.fill").opacity(0.72)
            }.padding(22).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white)
        }
    }
}
/// Keep the private-server list in first-seen order without retaining names
/// or statuses. Deleted and unconfirmed friends vanish on the same update.
enum CircleOrder {
    static func rows(_ people: [StudyPeer], after previous: [String]) -> [StudyPeer] {
        var active = [String: StudyPeer]()
        for person in people where person.relation == .friend { active[person.id] = person }
        var result = previous.compactMap { active.removeValue(forKey: $0) }
        for person in people {
            if let next = active.removeValue(forKey: person.id) { result.append(next) }
        }
        return result
    }
}

struct CircleDashboard:View {
    @ObservedObject var model:Community
    @ObservedObject var circle:OrbitPeerCircle
    private enum PeerOrigin:Hashable {case summary,strip}
    @State private var peerOrigin=PeerOrigin.summary
    @FocusState private var focused:PeerOrigin?
    @State private var showingPeers=false
    @State private var previousOrder: [String] = []
    @ObservedObject var focus:FocusStore
    var desk:Desktop
    private var state:FriendState{model.localState}
    private var inviting: Bool { circle.people.isEmpty && model.origin == nil }
    private var status:String {
        if model.offline {return orbitText("Bağlantı yok","Offline")}
        return model.sharing ? orbitText("Paylaşılıyor","Sharing"):orbitText("Özel","Private")
    }
    var body:some View {
        VStack(spacing:12){
            HStack {
                VStack(alignment:.leading,spacing:2) {
                    Label(orbitText("Çalışıyorum","Study Status"),systemImage:model.origin==nil ? "book.fill":"person.2.fill")
                        .font(.system(size:16,weight:.semibold))
                    if inviting {
                        Text(circle.permissionSummary).font(.system(size:12,weight:.medium))
                            .foregroundStyle(Color.rgb(0xBBC2CF))
                    }
                }
                Spacer()
                Button {peerOrigin = .summary;showingPeers=true} label:{
                    Label(inviting ? orbitText("Arkadaş ekle","Add friend") : circle.permissionSummary,
                          systemImage:circle.people.isEmpty ? "person.badge.plus" :
                            circle.allowed == 0 ? "lock.fill" : "person.2.fill")
                        .font(.system(size:12,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.85)
                        .padding(.horizontal,10).frame(height:28)
                        .foregroundStyle(circle.allowed == 0 ? Color.white : Metrics.mint)
                        .background(circle.allowed == 0 ? Color.white.opacity(0.12) : Metrics.mint.opacity(0.14),in:Capsule())
                }.help(orbitText("Arkadaşlarını yönet","Manage friends"))
                 .focused($focused,equals:.summary)
                 .onChange(of:showingPeers) {wasOpen,open in
                     if wasOpen && !open {focused=peerOrigin}
                 }
                 .popover(isPresented:$showingPeers) {
                    OrbitPeerPane(circle:circle){showingPeers=false}
                 }
                if model.origin != nil {
                    Button{desk.showCommunity()}label:{
                        Label(status,systemImage:model.sharing ? "dot.radiowaves.left.and.right":"lock.fill")
                            .labelStyle(.iconOnly).frame(width:28,height:28).background(.white.opacity(0.12),in:Circle())
                    }.help(orbitText("Özel sunucu ve hesap","Private server and account")+" · "+status)
                        .accessibilityLabel(orbitText("Özel sunucu ve hesap","Private server and account")+" · "+status)
                }
            }
            HStack {
                Button {desk.showFocusHistory()} label:{
                  VStack(alignment:.leading,spacing:0){
                    Label(orbitText("Bugün · Tüm sayaçlar","Today · All timers"),systemImage:"chart.bar.xaxis")
                        .font(.system(size:12,weight:.medium)).foregroundStyle(Color.rgb(0xBBC2CF))
                    TimelineView(.periodic(from:.now,by:state == .study ? 1:60)){ _ in
                        Text(FriendState.duration(model.localSeconds)).monospacedDigit()
                            .font(.system(size:30,weight:.bold,design:.rounded))
                            .lineLimit(1).minimumScaleFactor(0.76)
                    }
                  }.contentShape(Rectangle())
                }.buttonStyle(.plain).help(orbitText("Günlük çalışma","Study history"))
                Spacer()
                if let active=model.currentCounter,let existing=desk.item(active.id) {
                    Button {desk.show(existing)} label:{
                        Label(state == .study ? orbitText("Çalışıyorsun","Studying") :
                                state == .rest ? orbitText("Moladasın","On break"):orbitText("Duraklatıldı","Paused"),
                              systemImage:state == .study ? "timer" : state == .rest ? "cup.and.saucer.fill":"pause.circle.fill")
                            .font(.system(size:13,weight:.semibold)).foregroundStyle(state.tint)
                            .padding(.horizontal,12).frame(height:31).background(state.tint.opacity(0.14),in:Capsule())
                    }.help(orbitText("Sayacı aç","Open timer"))
                } else {
                    Label(orbitText("Sayaç bekleniyor","Waiting for a timer"),systemImage:"timer")
                        .font(.system(size:12,weight:.medium)).opacity(0.75)
                        .help(orbitText("Bir sayaç başlattığında durumun burada görünür.","Start a timer to show your status here."))
                }
            }
            Divider().overlay(.white.opacity(0.2))
            if !circle.people.isEmpty && model.friends.isEmpty {
                OrbitPeerStrip(circle:circle){peerOrigin = .strip;showingPeers=true}
                    .focused($focused,equals:.strip)
            } else if model.origin==nil {
                localSummary
            } else if model.friends.isEmpty || model.offline {
                VStack(spacing:10) {
                    Text(model.offline ? orbitText("Güncel durumlar bekleniyor","Waiting for updates"):orbitText("Birlikte odaklan","Focus together")).font(.system(size:16,weight:.semibold))
                    Button{desk.showCommunity()}label:{
                        Label(model.incoming>0 ? orbitText("İstekleri gör","View requests"):orbitText("Arkadaşlar ve hesap","Friends and account"),systemImage:"person.badge.plus")
                            .padding(.horizontal,16).frame(height:31).background(.white.opacity(0.14),in:Capsule())
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing:10){
                        ForEach(CircleOrder.rows(model.friends, after: previousOrder)){p in
                            HStack(spacing:10){
                                PeerAvatar(name:p.name,state:p.state)
                                Text(p.name).fontWeight(.semibold).lineLimit(1).help(p.name)
                                Spacer()
                                Text(p.state.label).foregroundStyle(p.state.tint)
                                if let seconds=p.seconds {Text(FriendState.duration(seconds)).monospacedDigit()}
                            }.font(.system(size:13))
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }.padding(18).foregroundStyle(.white).buttonStyle(.plain)
            .onChange(of: model.friends.map(\.id), initial: true) { _, _ in
                previousOrder = CircleOrder.rows(model.friends, after: previousOrder).map(\.id)
            }
            .onDisappear { previousOrder.removeAll() }
    }
    private var localSummary:some View {
        Button {desk.showFocusHistory()} label:{
            TimelineView(.periodic(from:.now,by:60)){_ in
                let totals=focus.summary().week
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Label(orbitText("Ders Odak · Son 7 gün","Study Focus · Last 7 days"),systemImage:"calendar")
                            .font(.caption).opacity(0.8)
                        Text(weeklyDuration(Int(totals.values.reduce(0,+))))
                            .font(.system(size:20,weight:.bold,design:.rounded)).monospacedDigit()
                    }
                    Spacer()
                    Label(orbitText("Günlük çalışma","Study history"),systemImage:"chart.bar.fill")
                        .font(.callout.weight(.medium)).padding(.horizontal,12).frame(height:31)
                        .background(.white.opacity(0.14),in:Capsule())
                }.frame(maxHeight:.infinity).contentShape(Rectangle())
            }
        }
    }
}

private func weeklyDuration(_ seconds:Int)->String {
    if seconds<=90000 {return FriendState.duration(seconds)}
    return OrbitFormat.current.duration(minutes:seconds/60)
}

struct CommunitySheet:View {
    let desk:Desktop
    @ObservedObject var model:Community
    var required=false
    var onBack:(()->Void)?=nil
    @Environment(\.colorScheme) private var scheme
    var standalone=false
    private func dismissSheet(){
        if standalone {desk.closeCardPanel()}
        else {desk.socialVisible=false}
    }
    @State private var privateAccount=false
    @State private var address=""
    @State private var attempt=0
    @State private var invite=""
    @State private var copied=false
    @State private var sentCode:String?
    @State private var candidate:StudyPeer?
    @State private var confirmShare=false
    private var size:CGFloat {min(model.authenticated || model.challenge != nil ? 650:588,(NSScreen.main?.visibleFrame.height ?? 800)-96)}
    private var colors:AdmissionColors {AdmissionColors(scheme:scheme)}
    private var subtitle:String {
        if model.offline {return orbitText("Bağlantı kesildi · Yeniden deneniyor","Disconnected · Retrying")}
        if let me=model.me {return me.email}
        return model.origin?.absoluteString ?? orbitText("Özel Orbit sunucusu","Private Orbit server")
    }
    private var title:String {
        if let me=model.me {return me.name}
        if model.origin==nil {return orbitText("Sunucuya katıl","Join a server")}
        return orbitText("Orbit’e giriş","Sign in to Orbit")
    }
    var body:some View {
        if !required && !privateAccount {
            OrbitPeerPane(circle:model.circle,account:{privateAccount=true}){dismissSheet()}
        } else {
            accountSheet
        }
    }
    private var accountSheet:some View {
        VStack(spacing:0){
            HStack(alignment:.top,spacing:12) {
                OrbitSymbol().frame(width:36,height:36).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:5) {
                    Text(title).font(.system(size:24,weight:.bold)).accessibilityAddTraits(.isHeader)
                        .lineLimit(model.me == nil ? 2:1).help(title)
                    Text(subtitle).font(.system(size:13)).foregroundStyle(colors.secondary)
                        .lineLimit(model.offline ? 2:1).truncationMode(.middle).help(subtitle)
                }
                Spacer(minLength:0)
                if !required || (onBack != nil && !model.authenticated) {
                    Button{if required {onBack?()} else {dismissSheet()}}label:{
                        Text(required ? orbitText("Geri","Back"):orbitText("Bitti","Done"))
                            .font(.system(size:13,weight:.semibold)).fixedSize().padding(.horizontal,13).frame(height:30)
                            .background(colors.primary.opacity(0.08),in:Capsule())
                    }.buttonStyle(.plain).keyboardShortcut(.cancelAction).disabled(required && model.busy)
                }
            }.padding(.horizontal,24).padding(.top,required ? 32:24).padding(.bottom,8)
            if model.busy {ProgressView().progressViewStyle(.linear).controlSize(.small)}
            if let message=model.notice {
                HStack {
                    Image(systemName:"exclamationmark.circle").accessibilityHidden(true)
                    Text(message).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    Button{model.notice=nil}label:{Image(systemName:"xmark").frame(width:24,height:24)}
                        .buttonStyle(.plain).accessibilityLabel(orbitText("Kapat","Close"))
                }
                    .font(.callout).padding(12).background(.orange.opacity(0.12))
            }
            ScrollView {
                VStack(alignment:.leading,spacing:18){
                    if !required {
                        Button {privateAccount=false} label:{
                            Label(orbitText("Yakınlar · Hesapsız eşleş","Close friends · Pair without an account"),systemImage:"person.2.fill")
                        }.buttonStyle(.borderless)
                    }
                    if let me=model.me {account(me)}
                    else if model.authenticated {
                        Label(orbitText("Oturum geri yükleniyor","Restoring session"),systemImage:"arrow.clockwise")
                        Button(orbitText("Çıkış yap","Sign out")){Task{await model.logout()}}
                    } else if model.origin==nil {setup}
                    else if let methods=model.methods {AccountForm(model:model,methods:methods)}
                    else {methodCheck}
                }.padding(.horizontal,24).padding(.vertical,required ? 8:24)
                    .frame(maxWidth:.infinity,alignment:.leading).disabled(model.busy)
            }
        }.frame(width:required ? nil:510,height:required ? nil:size).frame(maxWidth:510)
        .interactiveDismissDisabled(required)
        .background(colors.background).tint(colors.accent)
        .onDisappear{model.closeAccountSheet()}
        .alert(orbitText("Durumunu paylaşmak istiyor musun?","Share your status?"),isPresented:$confirmShare) {
            Button(orbitText("Paylaş","Share")){model.share(true)}
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
        } message:{
            Text(orbitText("Onayladığın arkadaşların bugünkü toplam süreni ve çalışma veya mola durumunu görür. Sayaç, kum saati, kronometre, Ders Odak ve Pomodoro’nun çalışan süreleri paylaşılır. Konu adların gizli kalır. Orbit’ten çıkınca paylaşım durur.","Approved friends see your daily total and live study or break status. Time from Timer, Hourglass, Stopwatch, Study Focus and Pomodoro counts while running. Topic names stay private. Sharing stops on quit."))
        }
        .alert(orbitText("Arkadaşlıktan çıkarılsın mı?","Remove friend?"),isPresented:Binding(get:{candidate != nil},set:{if !$0 {candidate=nil}}),presenting:candidate){p in
            Button(orbitText("Çıkar","Remove"),role:.destructive){Task{await model.friend("remove",p.code)}}
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
        }message:{p in Text(p.name)}
    }
    private var methodCheck:some View {
        VStack(alignment:.leading,spacing:16) {
            if let failure=model.methodsFailure {
                Label(failure,systemImage:"exclamationmark.triangle")
                Button(orbitText("Yeniden dene","Retry")){attempt+=1}.buttonStyle(.borderedProminent)
            } else {
                ProgressView(orbitText("Giriş seçenekleri kontrol ediliyor…","Checking sign-in options…"))
            }
            if !model.bundled {
                Button(orbitText("Sunucuyu değiştir","Change server")){model.changeServer()}.buttonStyle(.borderless)
            }
        }.task(id:attempt) {await model.loadMethods()}
    }
    private var setup:some View {
        VStack(alignment:.leading,spacing:19){
            if !required {TimelineView(.periodic(from:.now,by:30)){_ in
                let totals=desk.focus.summary()
                HStack(spacing:18){
                    Image(systemName:"clock.badge.checkmark").font(.system(size:27)).foregroundStyle(.indigo)
                    summary(orbitText("Bugün","Today"),Int(totals.today.values.reduce(0,+)))
                    Divider().frame(height:38)
                    summary(orbitText("Son 7 gün","Last 7 days"),Int(totals.week.values.reduce(0,+)))
                }.frame(maxWidth:.infinity,alignment:.leading).padding(15)
                .background(Color.indigo.opacity(0.1),in:RoundedRectangle(cornerRadius:16))
            }}
            Text(orbitText("Sunucu adresini gir","Enter the server address")).font(.title2.bold())
            Text(orbitText("Arkadaşlarınla aynı Orbit sunucusuna bağlan. Sunucu sahibinden aldığın HTTPS adresini buraya yapıştır.","Use the same Orbit server as your friends. Paste the HTTPS address you received from the server owner.")).fixedSize(horizontal:false,vertical:true)
            VStack(alignment:.leading,spacing:12){
                Label(orbitText("Orbit sunucusu","Orbit server"),systemImage:"server.rack").font(.headline)
                HStack {
                    TextField("https://",text:$address).textFieldStyle(.roundedBorder)
                        .accessibilityLabel(orbitText("Orbit sunucusu","Orbit server"))
                    Button(orbitText("Bağla","Connect")){Task{await model.connect(address)}}
                        .buttonStyle(.borderedProminent).tint(colors.accent).disabled(address.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }.controlSize(.large)
                Text(orbitText("Yalnızca güvendiğin bir sunucuya bağlan. Giriş yaptığında hesap bilgilerin bu sunucuya gönderilir.","Connect only to a server you trust. Signing in sends your account details to that server."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }.padding(17).frame(maxWidth:.infinity,alignment:.leading).background(Color.accentColor.opacity(0.07),in:RoundedRectangle(cornerRadius:16))
        }
    }
    private func summary(_ title:String,_ seconds:Int)->some View {
        VStack(alignment:.leading,spacing:1){
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(weeklyDuration(seconds))
                .font(.system(size:20,weight:.semibold,design:.rounded)).monospacedDigit()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    @ViewBuilder private func account(_ me:CommunityProfile)->some View {
        VStack(alignment:.leading,spacing:12){
            Toggle(orbitText("Durumumu ve bugünkü süremi paylaş","Share my status and time today"),isOn:Binding(get:{model.sharing},set:{if $0 {confirmShare=true} else {model.share(false)}}))
                .toggleStyle(.switch).font(.headline)
            Text(orbitText("Arkadaş eklemek paylaşımı açmaz. Konuların, ekranın ve belgelerin bu Mac’te kalır.","Adding a friend does not start sharing. Topics, screen and files stay on this Mac.")).font(.callout).foregroundStyle(.secondary)
            Toggle(orbitText("İstekleri, çalışma ve mola başlangıçlarını bildir","Notify me of requests, focus and break starts"),isOn:Binding(get:{model.notifications},set:{value in Task{await model.setNotifications(value)}}))
        }.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:16))
        HStack {
            VStack(alignment:.leading,spacing:3){
                Text(orbitText("Arkadaş kodun","Your friend code")).font(.caption).foregroundStyle(.secondary)
                Text(me.readableCode).monospaced().font(.title3.bold()).textSelection(.enabled)
            }
            Spacer()
            Button(copied ? orbitText("Kopyalandı","Copied"):orbitText("Kodu kopyala","Copy code")){
                NSPasteboard.general.clearContents();NSPasteboard.general.setString(me.readableCode,forType:.string)
                copied=true;DispatchQueue.main.asyncAfter(deadline:.now()+2){copied=false}
            }
        }
        VStack(alignment:.leading,spacing:9){
            Label(orbitText("Arkadaş ekle","Add a friend"),systemImage:"person.badge.plus").font(.headline)
            Text(orbitText("Aynı sunucudaki arkadaşının 12 karakterli kodunu gir. İsteği kabul ettiğinde arkadaş listende görünür.","Enter a friend’s 12-character code from this server. They appear in your list after accepting."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack{
                TextField("XXXX-XXXX-XXXX",text:$invite).textFieldStyle(.roundedBorder).monospaced()
                    .onSubmit{sendInvite()}.accessibilityLabel(orbitText("Arkadaş kodu","Friend code"))
                Button(orbitText("İstek gönder","Send request")){sendInvite()}.buttonStyle(.borderedProminent)
                    .disabled(invite.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.controlSize(.large)
            if let sentCode,invite.isEmpty,let peer=model.peers.first(where:{$0.relation == .sent && $0.code==sentCode}) {
                Label(orbitText("İstek gönderildi","Request sent")+" · "+peer.name,systemImage:"checkmark.circle.fill")
                    .font(.callout).foregroundStyle(.green).lineLimit(1)
            }
        }
        ForEach([StudyPeer.Relation.received,.friend,.sent],id:\.self){relation in
            let list=model.peers.filter{$0.relation==relation}
            if !list.isEmpty {
                Divider()
                Text(relation == .friend ? orbitText("Arkadaşlar","Friends"):relation == .sent ? orbitText("Gönderilenler","Sent"):orbitText("Gelen istekler","Requests")).font(.headline)
                ForEach(list){p in row(p)}
            }
        }
        Divider()
        HStack{Text(model.origin?.host ?? "").foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(model.origin?.host ?? "");Spacer(minLength:0);Button(orbitText("Çıkış yap","Sign out")){Task{await model.logout()}}}
    }
    private func sendInvite(){
        guard !model.busy else{return}
        sentCode=nil
        guard let code=CommunityProfile.canonicalCode(invite) else {
            model.notice=orbitText("Arkadaş kodu A–F harfleri ve rakamlardan oluşan 12 karakter olmalı.","A friend code contains 12 characters using A–F and digits.")
            return
        }
        guard code != model.me?.code else {model.notice=orbitText("Kendi kodunu girdin. Arkadaşının kodunu kullan.","That’s your own code. Enter your friend’s code.");return}
        if let peer=model.peers.first(where:{$0.code==code}) {
            switch peer.relation {
            case .received:model.notice=orbitText("Bu kişiden zaten bir istek aldın. Gelen istekler bölümüne bak.","You already have a request from this person. Check Requests.")
            case .sent:model.notice=orbitText("Bu kişiye zaten bir istek gönderdin.","You already sent a request to this person.")
            case .friend:model.notice=orbitText("Bu kişi zaten arkadaşın.","This person is already a friend.")
            }
            return
        }
        Task{
            await model.friend("invite",code)
            if model.notice==nil,model.peers.contains(where:{$0.code==code}) {invite="";sentCode=code}
        }
    }
    private func row(_ p:StudyPeer)->some View {
        HStack(spacing:10){
            PeerAvatar(name:p.name,state:model.offline ? .away:p.state)
            VStack(alignment:.leading,spacing:3){
                Text(p.name).fontWeight(.semibold).lineLimit(1).help(p.name)
                if p.relation == .friend {
                    Text(model.offline ? orbitText("Güncel değil","Out of date"):p.state.label+(p.seconds.map{"  ·  "+FriendState.duration($0)} ?? "")).font(.callout).foregroundStyle(.secondary)
                } else {Text(CommunityProfile.display(p.code)).monospaced().font(.caption).foregroundStyle(.secondary)}
            }
            Spacer()
            if p.relation == .received {
                Button(orbitText("Reddet","Decline")){Task{await model.friend("decline",p.code)}}
                Button(orbitText("Kabul et","Accept")){Task{await model.friend("accept",p.code)}}.buttonStyle(.borderedProminent)
            } else if p.relation == .sent {
                Button(orbitText("Geri al","Cancel")){Task{await model.friend("cancel",p.code)}}
            } else {Button(orbitText("Çıkar","Remove")){candidate=p}.buttonStyle(.borderless)}
        }
    }
}
