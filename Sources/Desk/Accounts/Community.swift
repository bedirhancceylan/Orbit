import SwiftUI
import Combine
import Engine
import UserNotifications

extension Desktop {
    func showCommunity(){
        if cardPanel != nil || window?.isVisible != true || catalogInMenuBar {
            showPeersPanel()
            return
        }
        if socialVisible,let window {NSApp.activate(ignoringOtherApps:true);window.makeKeyAndOrderFront(nil);return}
        show()
        socialVisible=true
    }
}

@MainActor final class Community:ObservableObject {
    private static let serverKey="OrbitCommunityOrigin"
    private static let restoreKey="OrbitCommunityResume"
    let circle:OrbitPeerCircle
    private let focus:FocusStore
    private let defaults:UserDefaults
    private var api:CommunityAPI?
    private var token:String?
    private var observer:AnyCancellable?
    private var listener:Task<Void,Never>?
    private var pulse:Task<Void,Never>?
    private var sender:Task<Void,Never>?
    private var cursor:String?
    private var asleep=false
    private var requestID=UUID()
    private let google=GoogleWindow()
    typealias OptionsReader = @MainActor (CommunityAPI) async throws -> CommunityResponse
    private let fetchOptions:OptionsReader
    private var methodsRequest=UUID()
    @Published private(set) var origin:URL?
    @Published private(set) var methods:CommunityMethods?
    @Published private(set) var methodsFailure:String?
    @Published private(set) var me:CommunityProfile?
    @Published private(set) var peers:[StudyPeer]=[]
    @Published private(set) var sharing=false
    @Published private(set) var offline=false
    @Published private(set) var busy=false
    @Published private(set) var notifications=false
    @Published var notice:String?
    @Published var challenge:String?
    @Published var verifiedReset=false
    let bundled:Bool
    /// Private cards are covered. A name in a notification would undo that.
    var hidesNames:()->Bool={false}
    var authenticated:Bool {token != nil}
    var friends:[StudyPeer]{peers.filter{$0.relation == .friend}}
    var incoming:Int{peers.filter{$0.relation == .received}.count}
    private var dailyCounters=PresenceDay()
    private var nextCounterTransition=Date.distantPast
    private var lastCounterSample=Date.distantPast
    private var resumeAfterSample=false
    @Published private(set) var currentCounter:PresenceActivity?
    var localState:FriendState {asleep ? .away:(currentCounter?.state ?? .idle)}
    var localSeconds:Int {dailyCounters.seconds(at:focus.now(),focus:focus)}
    var counterDay:[StudySpan]? {dailyCounters.snapshot(at:focus.now(),calendar:focus.archive.calendar)}

    // A stopwatch has no alarm ticker. A save can be the first event after
    // midnight, even after sleep() has already suspended the counters.
    func counterSnapshot(at date:Date)->[StudySpan]? {
        if let bounds=dailyCounters.interval,date>=bounds.end {beginCounterDay(at:date)}
        return dailyCounters.snapshot(at:date,calendar:focus.archive.calendar)
    }

    private func beginCounterDay(at date:Date,restoring:Bool=false,stored:[StudySpan]?=nil) {
        let cal=focus.archive.calendar
        guard let bounds=cal.dateInterval(of:.day,for:date) else{return}
        let previous=restoring ? (stored ?? []):dailyCounters.throughMidnight(bounds.start)
        let valid = !restoring || PresenceDay.valid(previous,calendar:cal)
        var ledger=focus.archive.ledger ?? StudyLedger(since:bounds.start)
        if valid,!previous.isEmpty {ledger.close(previous,before:bounds.start,calendar:cal)}
        dailyCounters.beginDay(bounds,at:date,restoring:restoring,stored:valid ? stored:nil)
        if focus.archive.ledger != ledger {focus.archive.ledger=ledger}
    }

    func updateCounters<S:Sequence>(_ tiles:S, at date:Date, restoring:Bool=false, stored:[StudySpan]?=nil,
                                    periodic:Bool=false)
    where S.Element==Tile {
        guard !asleep else{return}
        // User actions, restores and wake always force a sample. Between
        // phase boundaries the desktop alarm ticker has no social work.
        if periodic,!restoring,!circle.needsSample,date>=lastCounterSample,date<nextCounterTransition {return}
        let sample=PresenceSample(tiles,at:date)
        if restoring || dailyCounters.interval.map({date < $0.start || date >= $0.end}) != false {
            beginCounterDay(at:date,restoring:restoring,stored:stored)
        }
        lastCounterSample=date
        nextCounterTransition=min(sample.nextTransition,dailyCounters.interval?.end ?? .distantFuture)
        dailyCounters.observe(sample,at:date)
        let old=localState
        if currentCounter != sample.activity {
            currentCounter=sample.activity
            dailyCounters.invalidate()
        }
        circle.observe(localState == .study ? .study : localState == .rest ? .rest : .clear)
        if resumeAfterSample {
            resumeAfterSample=false
            begin(resuming:true)
        } else if old != localState {publish()}
    }
    init(focus:FocusStore,defaults:UserDefaults = .standard,serviceURL:String?=Bundle.main.object(forInfoDictionaryKey:"OrbitServiceURL") as? String,
         circle:OrbitPeerCircle?=nil, fetchOptions:@escaping OptionsReader = { try await $0.post("options") }) {
        self.circle=circle ?? OrbitPeerCircle(vault:StudyAlerts.available ? .local:nil)
        self.focus=focus;self.defaults=defaults
        self.fetchOptions=fetchOptions
        let fixed=serviceURL.flatMap(CommunityAPI.origin)
        bundled=fixed != nil
        if let url=fixed ?? defaults.string(forKey:Self.serverKey).flatMap(CommunityAPI.origin) {
            origin=url;api=CommunityAPI(base:url)
        }
        observer=focus.$archive.dropFirst().sink{[weak self] _ in
            self?.dailyCounters.invalidate()
        }
    }
    func connect(_ input:String) async {
        guard origin==nil,!authenticated,!busy,!bundled else{return}
        guard let url=CommunityAPI.origin(input) else{notice=orbitText("Sunucunun HTTPS adresini gir.","Enter the service HTTPS address.");return}
        busy=true;defer{busy=false}
        let service=CommunityAPI(base:url)
        let request=UUID();methodsRequest=request
        do {
            let available=try CommunityMethods(await fetchOptions(service))
            guard methodsRequest==request,!Task.isCancelled else{return}
            methods=available
        } catch {
            if methodsRequest==request,!Task.isCancelled {
                notice=(error as? CommunityIssue ?? CommunityIssue("server")).localizedDescription
            }
            return
        }
        origin=url;api=service;methodsFailure=nil
        defaults.set(url.absoluteString,forKey:Self.serverKey)
        challenge=nil;notice=nil
    }
    /// Never contacts a saved or bundled host just to draw a widget. The
    /// sign-in sheet requests its capabilities when the user opens it.
    func loadMethods() async {
        guard let service=api,!authenticated,methods==nil else{return}
        let request=UUID();methodsRequest=request
        methodsFailure=nil
        do {
            let available=try CommunityMethods(await fetchOptions(service))
            guard methodsRequest==request,!Task.isCancelled,api===service,!authenticated else{return}
            methods=available
        } catch {
            guard methodsRequest==request,!Task.isCancelled,api===service,!authenticated else{return}
            methodsFailure=(error as? CommunityIssue ?? CommunityIssue("server")).localizedDescription
        }
    }
    func changeServer(){
        guard !authenticated,!busy,!bundled else{return}
        defaults.removeObject(forKey:Self.serverKey)
        origin=nil;api=nil;challenge=nil;notice=nil;methods=nil;methodsFailure=nil
    }
    func resume() {
        guard let origin,defaults.string(forKey:Self.restoreKey)==origin.absoluteString else{return}
        switch OrbitSessionVault.fetch(origin) {
        case .found(let value):
            token=value
            watch()
        case .locked:notice=CommunityIssue("locked").localizedDescription
        case .missing:break
        }
    }
    /// The session that an update may carry to the next build. Only one that
    /// the person asked Orbit to keep.
    var travelingSession:Data? {
        guard let token,let origin,defaults.string(forKey:Self.restoreKey)==origin.absoluteString else{return nil}
        return Data(token.utf8)
    }
    /// Runs once after an update, before anything reads the saved session.
    func adoptSession(){
        guard let path=defaults.string(forKey:SessionRelay.key) else{return}
        defaults.removeObject(forKey:SessionRelay.key)
        guard let origin,defaults.string(forKey:Self.restoreKey)==origin.absoluteString,
              let folder=SessionRelay.trusted(path),let bytes=SessionRelay.collect(from:folder),
              let value=String(data:bytes,encoding:.utf8),CommunityResponse.validToken(value) else{return}
        _=OrbitSessionVault.put(value,for:origin)
    }
    func closeAccountSheet(){
        google.cancel()
        methodsRequest=UUID();methods=nil;methodsFailure=nil;challenge=nil
    }
    func emailCode(email:String,purpose:String) async {
        guard methods?.email==true,methods?.invitation==false,purpose=="signup" || purpose=="reset",!authenticated else{return}
        await perform {api in
            let reply=try await api.post("email",["email":email,"purpose":purpose])
            guard let code=reply.challenge,CommunityResponse.validToken(code) else{throw CommunityIssue("server")}
            self.challenge=code
        }
    }
    func signIn(method:String,email:String="",firstName:String="",lastName:String="",password:String="",code:String="") async {
        guard let methods,methods.allows(method),!authenticated else{return}
        await perform { api in
            let reply:CommunityResponse
            if method=="google" {reply=try await self.google.authenticate(api)}
            else {
                var body=["email":email,"password":password]
                if method != "login" {
                    if methods.invitation {
                        guard let invite=CommunityProfile.canonicalCode(code,length:32) else{throw CommunityIssue("invite")}
                        body["code"]=invite
                    } else {
                        guard let challenge=self.challenge else{throw CommunityIssue("code")}
                        body["challenge"]=challenge;body["code"]=code
                    }
                    if method=="signup" {
                        guard let name=CommunityProfile.name(first:firstName,last:lastName) else{throw CommunityIssue("name")}
                        body["name"]=name
                        body["firstName"]=firstName.trimmingCharacters(in:.whitespacesAndNewlines)
                        body["lastName"]=lastName.trimmingCharacters(in:.whitespacesAndNewlines)
                    }
                }
                reply=try await api.post(method,body)
            }
            if method=="reset",reply.ok==true {
                self.challenge=nil;self.verifiedReset=true
                return
            }
            guard let value=reply.token,CommunityResponse.validToken(value),reply.validView else{throw CommunityIssue("server")}
            self.token=value;self.challenge=nil;self.methods=nil
            if OrbitSessionVault.put(value,for:api.base){
                self.defaults.set(api.base.absoluteString,forKey:Self.restoreKey)
            } else {self.notice=CommunityIssue("vault").localizedDescription}
            self.receive(reply)
            self.watch()
        }
    }
    func friend(_ action:String,_ code:String) async {
        guard let token else{return}
        await perform {api in
            let reply=try await api.post("friend",["action":action,"code":code],token:token)
            guard self.token==token,reply.validView else{throw CommunityIssue("session")}
            self.receive(reply)
            self.watch()
        }
    }
    private func perform(_ operation:(CommunityAPI) async throws->Void) async {
        guard let api,!busy else{return}
        busy=true;notice=nil;defer{busy=false}
        do {try await operation(api)}
        catch is CancellationError {}
        catch {problem(error)}
    }
    private func problem(_ error:Error) {
        if let failure=error as? CommunityIssue {
            if failure.code=="session" {forget()}
            notice=failure.localizedDescription
        } else {notice=CommunityIssue("server").localizedDescription}
    }
    func logout() async {
        guard let token,let api,!busy else{return}
        busy=true;forget();notice=nil
        defer{busy=false}
        do {_=try await api.post("logout",token:token)}
        catch {notice=orbitText("Bu Mac’ten çıkış yapıldı. Sunucuya ulaşılamadı. Paylaşım en geç 60 sn içinde durur.","Signed out locally. Could not revoke the server session. Sharing expires within 60 seconds.")}
    }
    private func forget(){
        if let origin {OrbitSessionVault.remove(origin)}
        defaults.removeObject(forKey:Self.restoreKey)
        suspendSession()
    }
    // Device-owner unlock grants local access only. Keep Keychain intact for the next launch.
    func suspendSession(){
        listener?.cancel();stopPublishing()
        token=nil;cursor=nil;me=nil;peers=[];offline=false;notifications=false;challenge=nil;methods=nil
    }
    private func watch() {
        listener?.cancel()
        guard let api,let token,!asleep else{return}
        listener=Task{[weak self] in
            var retries=0
            while !Task.isCancelled {
                let previous=self?.cursor
                do {
                    let reply=try await api.post("view",previous.map{["cursor":$0]} ?? [:],token:token)
                    guard let self,!Task.isCancelled,token==self.token else{return}
                    guard reply.validView else{throw CommunityIssue("server")}
                    self.receive(reply)
                    retries=0
                    try await Task.sleep(for:.milliseconds(300))
                } catch {
                    guard let self,!Task.isCancelled,token==self.token else{return}
                    if (error as? CommunityIssue)?.code=="session" {self.problem(error);return}
                    self.offline=true;self.cursor=nil
                    retries=min(5,retries+1)
                    try? await Task.sleep(for:.seconds(1<<retries))
                }
            }
        }
    }
    private func receive(_ reply:CommunityResponse) {
        guard let next=reply.friends,let profile=reply.me else{return}
        if notifications,!offline,me != nil {notify(next)}
        if offline {offline=false}
        if me != profile {me=profile}
        if peers != next {peers=next}
        cursor=reply.cursor
    }
    func setNotifications(_ enabled:Bool) async {
        if !enabled {notifications=false;return}
        guard StudyAlerts.available else {notice=orbitText("Bildirimler bu derlemede kullanılamıyor.","Notifications are unavailable in this build.");return}
        let permitted=(try? await UNUserNotificationCenter.current().requestAuthorization(options:[.alert])) ?? false
        notifications=permitted && authenticated
        if !permitted {notice=orbitText("Orbit’in bildirim izni kapalı.","Notifications for Orbit are disabled.")}
    }
    private func notify(_ next:[StudyPeer]) {
        let existing=Dictionary(uniqueKeysWithValues:peers.map{($0.code,$0)})
        for peer in next {
            guard let words=Self.alert(peer,since:existing[peer.code],nameless:hidesNames()) else{continue}
            let content=UNMutableNotificationContent()
            (content.title,content.body)=words
            UNUserNotificationCenter.current().add(.init(identifier:"orbit.friends."+peer.code,content:content,trigger:nil))
        }
    }
    /// Without its name a request still says that it is there. A changed state would say nothing.
    static func alert(_ peer:StudyPeer,since old:StudyPeer?,nameless:Bool)->(String,String)? {
        if peer.relation == .received && old==nil {
            return (nameless ? "Orbit":peer.name,orbitText("Arkadaşlık isteği","Friend request"))
        }
        guard !nameless,peer.relation == .friend,old?.relation == .friend,old?.state != peer.state,
              peer.state == .study || peer.state == .rest else{return nil}
        return (peer.name,peer.state.label)
    }
    /// Those in Notification Center carry names. The people and requests stay on the card.
    static func removeAlerts() {
        guard StudyAlerts.available else{return}
        Task {
            let center=UNUserNotificationCenter.current()
            let own=await center.deliveredNotifications().map(\.request.identifier).filter{$0.hasPrefix("orbit.friends.")}
            center.removeDeliveredNotifications(withIdentifiers:own)
        }
    }
    private func stopPublishing(){
        sharing=false
        resumeAfterSample=false
        pulse?.cancel();sender?.cancel()
        requestID=UUID()
    }
    func share(_ enabled:Bool) {
        guard authenticated,me != nil else{return}
        notice=nil;stopPublishing()
        if !enabled {publish(away:true);return}
        sharing=true;begin()
    }
    private func begin(resuming:Bool=false){
        guard sharing,!asleep else{return}
        pulse?.cancel()
        publish(enable:true,resuming:resuming)
        pulse=Task{[weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for:.seconds(20))
                guard !Task.isCancelled else{return}
                self?.publish()
            }
        }
    }
    // Serialize presence writes so that a delayed heartbeat cannot undo Away.
    private func publish(enable:Bool=false,away:Bool=false,resuming:Bool=false) {
        guard let token,let api,away || (sharing && !asleep) else{return}
        let old=sender
        let id=UUID();requestID=id
        sender=Task{[weak self] in
            await old?.value
            guard let self,!Task.isCancelled,token==self.token,api===self.api,
                  away || (self.sharing && !self.asleep),enable || away || self.requestID==id else{return}
            let state=away ? FriendState.away:self.localState
            var body=CommunityAPI.presence(state,seconds:away ? 0:self.localSeconds,enable:enable)
            if resuming {body["resume"]=true}
            do {
                _=try await api.post("presence",body,token:token)
            } catch {
                guard self.requestID==id,!Task.isCancelled,self.token==token else{return}
                if away {self.notice=orbitText("Bağlantı yok. Paylaşım en geç 60 sn içinde durur.","Offline. Sharing expires within 60 seconds.")}
                else {
                    self.stopPublishing()
                    self.problem(error)
                }
            }
        }
    }
    func sleep(){
        guard !asleep else{return}
        circle.sleep()
        dailyCounters.suspend(at:focus.now())
        asleep=true;listener?.cancel();pulse?.cancel()
        nextCounterTransition = .distantPast
        resumeAfterSample=false
        currentCounter=nil
        if sharing {publish(away:true)}
    }
    func wake(){
        guard asleep else{return}
        asleep=false
        cursor=nil
        // The next desktop sample reconciles expired timers and breaks before
        // the first resume heartbeat, avoiding a spurious "Online" transition.
        resumeAfterSample=sharing
        watch()
    }
    func finish() async {
        sleep()
        await circle.finish()
        await sender?.value
    }
}
