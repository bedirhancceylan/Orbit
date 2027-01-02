import AppKit
import Combine
import Darwin

/// This child has its own Codex home. It cannot log out the user's IDE or reuse
/// its API key. Codex owns the OAuth callback, refresh and Keychain entry.
enum LimitTransport {
    struct Response {
        var authenticated=false
        var reading:LimitReading?
        var failure:LimitFailure?
        var retryDelay:TimeInterval?
    }
    static let arguments=["app-server","-c","cli_auth_credentials_store=\"keyring\"","-c","analytics.enabled=false"]

    /// Security.framework resolves the login keychain under the macOS user
    /// home. Only CODEX_HOME and the working directory belong to Orbit.
    /// Build a fresh allowlist so login-shell keys, tokens and overrides stay out.
    static func environment(userHome:URL,sessionHome:URL,temporaryDirectory:URL) throws -> [String:String] {
        guard userHome.isFileURL,sessionHome.isFileURL,temporaryDirectory.isFileURL,
              sessionHome.lastPathComponent=="Orbit-Codex",
              userHome.standardizedFileURL.path != sessionHome.standardizedFileURL.path else{throw LimitFailure.storage}
        return ["PATH":"/usr/bin:/bin","HOME":userHome.path,"CODEX_HOME":sessionHome.path,
                "TMPDIR":temporaryDirectory.path,"LANG":"en_US.UTF-8"]
    }
    /// A private folder that belongs to Orbit, never the user's own tool home.
    static func sessionFolder(_ name:String) throws -> URL {
        let fm=FileManager.default
        guard let support=fm.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else {throw LimitFailure.storage}
        let folder=support.appendingPathComponent(name,isDirectory:true)
        do {
            try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        } catch {throw LimitFailure.storage}
        guard let attributes=try? fm.attributesOfItem(atPath:folder.path),
              attributes[.type] as? FileAttributeType == .typeDirectory,
              attributes[.ownerAccountID] as? UInt32 == getuid(),
              let permissions=attributes[.posixPermissions] as? Int,permissions & 0o077 == 0 else {throw LimitFailure.storage}
        return folder
    }
    static func run(_ action:LimitsRPC.Action, open:@escaping @MainActor (URL)->Bool, stream:LimitStream?=nil) -> Response {
        var rpc=LimitsRPC(action)
        do {
            guard let cli=CodexExecutable.locate() else {throw LimitFailure.missingCLI}
            guard !Task.isCancelled else {throw CancellationError()}
            let fm=FileManager.default
            let sessionHome=try sessionFolder("Orbit-Codex")
            let process=Process(), input=Pipe(), output=Pipe()
            process.executableURL=cli
            process.currentDirectoryURL=sessionHome
            process.environment=try environment(userHome:fm.homeDirectoryForCurrentUser,
                                                sessionHome:sessionHome,temporaryDirectory:fm.temporaryDirectory)
            process.arguments=arguments
            process.standardError=FileHandle.nullDevice
            process.standardInput=input
            process.standardOutput=output
            let writer=input.fileHandleForWriting,reader=output.fileHandleForReading
            _=fcntl(writer.fileDescriptor,F_SETNOSIGPIPE,1)
            try process.run()
            defer {
                try? writer.close()
                try? reader.close()
                // Allow the RPC process to exit on EOF and flush its local state.
                DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+0.45) {
                    if process.isRunning {process.terminate()}
                }
            }
            try exchange(rpc:&rpc,reader:reader,writer:writer,open:open,stream:stream)
            // The stream already published a merged result. Never replace it
            // with the original (possibly older) request on a clean EOF.
            return Response(authenticated:rpc.authenticated,reading:stream == nil ? rpc.reading : nil)
        } catch {
            return Response(authenticated:rpc.authenticated,failure:error as? LimitFailure ?? .service,retryDelay:rpc.retryDelay)
        }
    }

    // A single request at a time, bounded input and deadlines even on a stalled CLI.
    // Only call from a detached task. Do not log stdout, URLs or provider errors.
    static func exchange(rpc:inout LimitsRPC,reader:FileHandle,writer:FileHandle,
                         open:@escaping @MainActor (URL)->Bool, timeout:Double=20, stream:LimitStream?=nil) throws {
        func send(_ packet:LimitsRPC.Object) throws {
            var bytes=try JSONSerialization.data(withJSONObject:packet)
            bytes.append(10)
            try writer.write(contentsOf:bytes)
        }
        var deadline=Date().addingTimeInterval(timeout)
        var fd=pollfd(fd:reader.fileDescriptor,events:Int16(POLLIN),revents:0)
        var scratch=[UInt8](repeating:0,count:8192), pending=Data()
        try send(rpc.hello)
        var sync=LimitSync()
        while !rpc.finished || stream != nil {
            if Task.isCancelled || Date() >= deadline {
                if let id=rpc.loginID {try? send(["method":"account/login/cancel","id":4,"params":["loginId":id]])}
                throw LimitFailure.timeout
            }
            if rpc.finished,stream?.takeRequest()==true {
                try send(rpc.refreshRequest())
                deadline=Date().addingTimeInterval(timeout)
            }
            let ready=poll(&fd,1,200)
            if ready == 0 || (ready<0 && errno==EINTR) {continue}
            guard ready>0 else {throw LimitFailure.service}
            let length=Darwin.read(fd.fd,&scratch,scratch.count)
            if length < 0 && errno==EINTR {continue}
            // A CLI that closes stdio after a complete read can still
            // follow the shared minute cadence without a respawn loop.
            if length==0,rpc.finished,stream != nil,pending.isEmpty {return}
            guard length>0,pending.count+length<=1024*1024 else {throw LimitFailure.service}
            pending.append(contentsOf:scratch.prefix(length))
            while let at=pending.firstIndex(of:10) {
                let line=pending[..<at]
                pending.removeSubrange(...at)
                guard !line.isEmpty else {continue}
                guard let reply=try JSONSerialization.jsonObject(with:line) as? LimitsRPC.Object else {throw LimitFailure.service}
                if let stream,rpc.authenticated,let method=reply["method"] as? String {
                    let params=reply["params"] as? LimitsRPC.Object ?? [:]
                    if method=="account/updated" {
                        if params["authMode"] is NSNull {throw LimitFailure.signedOut}
                        if sync.latest != nil {
                            stream.publish(.accountChanged)
                            return
                        }
                    }
                    if method=="account/rateLimits/updated" {
                        switch sync.notification(params,duringRead:!rpc.finished,now:.now) {
                        case .unchanged: break
                        case .updated(let value): stream.publish(.reading(value,reply:false))
                        case .verify: stream.publish(.verify)
                        }
                        continue
                    }
                }
                if rpc.finished {continue}
                switch try rpc.receive(reply) {
                case .send(let packets):
                    for packet in packets {try send(packet)}
                    deadline=Date().addingTimeInterval(timeout)
                case .browse(let url):
                    guard !Task.isCancelled,DispatchQueue.main.sync(execute:{open(url)}) else {throw LimitFailure.browser}
                    deadline=Date().addingTimeInterval(180)
                case .wait:break
                case .end:
                    guard let stream,let reading=rpc.reading else{return}
                    stream.publish(.reading(sync.response(reading),reply:true))
                    deadline = .distantFuture
                }
            }
        }
    }
}

/// How often one provider may be asked. Codex pushes changes and is checked
/// once a minute. Claude Code answers from its own copy for a minute, so a
/// reading every two minutes is always a new one. Its reply does not separate
/// a rate limit from a lost connection, so every retry starts slowly.
struct LimitCadence {
    let refresh:TimeInterval
    let floor:TimeInterval
    let retry:TimeInterval
    let ceiling:TimeInterval
}
extension LimitProvider {
    /// Only these providers can supply a measured level.
    var live:Bool {self == .codex || self == .claude}
    var cadence:LimitCadence {
        self == .claude ? .init(refresh:120,floor:75,retry:75,ceiling:1800) : .init(refresh:60,floor:0,retry:5,ceiling:300)
    }
}

/// One connection per provider and local Orbit user, even with multiple cards
/// and profiles. A failure of one never touches the other's session.
/// Only the explicit opt-in survives restarts. Quotas stay in memory.
@MainActor final class LimitSession: ObservableObject {
    static let shared=LimitSession()
    static let claude=LimitSession(provider:.claude)
    let provider:LimitProvider
    private let optIn:String
    @Published private(set) var connected:Bool
    @Published private(set) var busy=false
    @Published private(set) var authorizing=false
    @Published private(set) var reading:LimitReading?
    @Published private(set) var failure:LimitFailure?
    @Published private(set) var retryAt:Date?
    var retryBlocked:Bool {retryAt.map{$0 > clock()} ?? false}
    private var failures=0
    private var lastAttempt:Date?
    private var visibleCards=Set<UUID>()
    private var wakeup:Task<Void,Never>?
    var refreshScheduled:Bool {wakeup != nil}
    private var job:Task<LimitTransport.Response,Never>?
    private var revision=0
    private var stream:LimitStream?
    private var wakeObserver:NSObjectProtocol?
    private var sleepObserver:NSObjectProtocol?
    private var sleeping=false
    /// From the click until the first answer. The browser usually covers the card meanwhile.
    private var signingIn=false
    private var verificationPending=false
    private var lastVerification:Date?
    private let defaults:UserDefaults
    typealias Runner = (LimitsRPC.Action, @escaping @MainActor (URL)->Bool) -> LimitTransport.Response
    typealias Transport = (LimitsRPC.Action, @escaping @MainActor (URL)->Bool,LimitStream?) -> LimitTransport.Response
    private let transport:Transport
    private let supportsStream:Bool
    private let clock:()->Date

    convenience init(provider:LimitProvider = .codex,defaults:UserDefaults = .standard,runner:Runner?=nil) {
        if let runner {
            self.init(defaults:defaults,streaming:false,clock:{ Date() },provider:provider,transport:{ action,open,_ in runner(action,open) })
        } else if provider == .claude {
            self.init(defaults:defaults,streaming:false,clock:{ Date() },provider:provider,transport:ClaudeTransport.run)
        } else {
            self.init(defaults:defaults,streaming:true,clock:{ Date() },transport:LimitTransport.run)
        }
    }
    init(defaults:UserDefaults,streaming:Bool,clock:@escaping ()->Date,provider:LimitProvider = .codex,transport:@escaping Transport) {
        self.provider=provider
        self.defaults=defaults
        optIn=provider == .claude ? "Orbit.ClaudeLimits.connected":"Orbit.CodexLimits.connected"
        self.clock=clock
        self.transport=transport
        self.supportsStream=streaming
        connected=defaults.bool(forKey:optIn)
    }
    deinit {
        wakeup?.cancel()
        job?.cancel()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
    }
    func setVisible(_ id:UUID,_ visible:Bool) {
        if visible {
            guard visibleCards.insert(id).inserted,visibleCards.count==1 else{return}
            if supportsStream || provider == .claude {
                let center=NSWorkspace.shared.notificationCenter
                wakeObserver=center.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main) { [weak self] _ in
                    Task { @MainActor in self?.resume() }
                }
                sleepObserver=center.addObserver(forName:NSWorkspace.willSleepNotification,object:nil,queue:.main) { [weak self] _ in
                    Task { @MainActor in self?.suspend() }
                }
                resume()
            } else {refreshIfDue()}
        } else if visibleCards.remove(id) != nil && visibleCards.isEmpty {
            if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
            if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
            wakeObserver=nil
            sleepObserver=nil
            cancelWakeup()
            if stream != nil,!signingIn {stop()}
        }
    }
    func suspend() {
        sleeping=true
        cancelWakeup()
        // A sign-in in the browser outlives the screen going to sleep.
        if !signingIn,stream != nil || (provider == .claude && busy) {stop()}
    }
    func resume() {
        sleeping=false
        guard supportsStream else {refreshIfDue();return}
        guard !visibleCards.isEmpty,connected,!busy else{return}
        perform(.refresh)
    }
    private func cancelWakeup() {
        wakeup?.cancel()
        wakeup=nil
    }
    private func schedule(_ deadline:Date) {
        cancelWakeup()
        guard connected,!visibleCards.isEmpty,!sleeping,!busy else{return}
        let delay=max(0,deadline.timeIntervalSince(clock()))
        wakeup=Task { [weak self] in
            do {try await Task.sleep(for:.seconds(min(delay,86_400)))} catch {return}
            guard !Task.isCancelled,let self else{return}
            self.wakeup=nil
            self.refreshIfDue()
        }
    }
    private func nextRead(_ now:Date) -> Date {
        if let retryAt {return retryAt}
        guard let start=lastAttempt,now>=start else{return now}
        let regular=start+provider.cadence.refresh
        // Never retry an already-expired period repeatedly. Its one check
        // shares the first eligible read with all other visible cards.
        let resets=(reading?.windows.compactMap(\.reset) ?? []) + [reading?.unmeasured?.reset].compactMap{$0}
        return min(regular,resets.filter{$0>start}.min() ?? regular)
    }
    func refreshIfDue(now supplied:Date?=nil) {
        guard connected,!busy,!sleeping else{return}
        let now=supplied ?? clock()
        let due=nextRead(now)
        if due<=now {perform(.refresh,now:now)} else {schedule(due)}
    }
    private func stop() {
        revision+=1
        job?.cancel()
        stream=nil
        busy=false
        authorizing=false
        signingIn=false
        verificationPending=false
        lastVerification=nil
        cancelWakeup()
    }
    func cancel() {stop()}
    /// Forget a missing tool once its download page is open, so that the next
    /// click looks for it again.
    func dismissMissingTool() {
        guard !busy,failure == .missingCLI || failure == .outdatedCLI else {return}
        failure=nil
    }
    private func authenticate() {
        guard !connected else{return}
        connected=true
        defaults.set(true,forKey:optIn)
    }
    private func clearAccount() {
        connected=false
        defaults.removeObject(forKey:optIn)
        reading=nil
        retryAt=nil
        lastAttempt=nil
        failures=0
    }
    private func receive(_ event:LimitStream.Event, revision expected:Int) {
        guard expected==revision,stream != nil,signingIn || (!sleeping && !visibleCards.isEmpty) else{return}
        let now=clock()
        switch event {
        case .accountChanged:
            stop()
            reading=nil
            retryAt=nil
            lastAttempt=nil
            if connected {perform(.refresh)}
        case .verify:
            guard lastVerification.map({now.timeIntervalSince($0)>=5}) ?? true else{return}
            lastVerification=now
            if busy {verificationPending=true} else {perform(.refresh)}
        case let .reading(fresh,reply):
            if authorizing || !connected {lastAttempt=now}
            authenticate()
            authorizing=false
            reading=fresh
            failure=nil
            failures=0
            retryAt=nil
            // A notification can arrive after a refresh click but before
            // the child sees the mailbox. Only the reply releases busy.
            if !reply {
                if !busy {refreshIfDue()}
                return
            }
            busy=false
            signingIn=false
            // Nobody sees the card yet. It reads again as soon as it is in sight.
            if sleeping || visibleCards.isEmpty {stop();return}
            if verificationPending {
                verificationPending=false
                perform(.refresh)
            } else {refreshIfDue()}
        }
    }
    func perform(_ action:LimitsRPC.Action,now supplied:Date?=nil) {
        let now=supplied ?? clock()
        guard !sleeping,action == .connect || connected else{return}
        if action == .refresh {
            guard !busy else{return}
            if let retryAt,retryAt>now {schedule(retryAt);return}
            retryAt=nil
            if let last=lastAttempt,now>=last,now.timeIntervalSince(last)<provider.cadence.floor {
                schedule(last+provider.cadence.floor)
                return
            }
            if let stream {
                cancelWakeup()
                busy=true
                lastAttempt=now
                stream.request()
                return
            }
        } else {
            guard !authorizing || action == .logout else{return}
            if busy && action == .connect {return}
            stop()
            if action == .logout {clearAccount()}
            reading=nil
            retryAt=nil
            failures=0
        }
        cancelWakeup()
        busy=true
        failure=nil
        lastAttempt=now
        // Claude Code opens the browser on its own, without a callback.
        authorizing=provider == .claude && action == .connect
        signingIn=action == .connect
        revision+=1
        let expected=revision
        let channel:LimitStream? = supportsStream && action != .logout && !visibleCards.isEmpty ?
            LimitStream { [weak self] event in self?.receive(event,revision:expected) } : nil
        stream=channel
        let previous=job
        let task=Task.detached(priority:.utility) { [transport,weak self] () -> LimitTransport.Response in
            // Serialize shutdown and replacement so even a rapid hide/show
            // cannot let two readers race over the same Orbit-owned account.
            if let previous {_=await previous.value}
            guard !Task.isCancelled else{return .init(failure:.timeout)}
            return transport(action,{ [weak self] url in
                guard let self,self.revision==expected,self.job?.isCancelled==false else{return false}
                self.authorizing=true
                return NSWorkspace.shared.open(url)
            },channel)
        }
        job=task
        Task { [weak self] in
            let result=await task.value
            guard let self,self.revision==expected,!task.isCancelled else{return}
            self.complete(result,action:action)
        }
    }
    private func complete(_ result:LimitTransport.Response,action:LimitsRPC.Action) {
        job=nil
        stream=nil
        busy=false
        authorizing=false
        signingIn=false
        verificationPending=false
        let now=clock()
        if (action == .logout && result.failure==nil) || result.failure == .signedOut {
            clearAccount()
        } else if action != .logout,result.authenticated {
            if action == .connect {lastAttempt=now}
            authenticate()
        }
        if connected,result.authenticated,let fresh=result.reading {reading=fresh}
        if result.failure == .unavailable || result.failure == .unsupported || result.failure?.involvesKeychain==true {reading=nil}
        failure=result.failure
        if connected,let error=result.failure,(error == .service || error == .timeout || result.retryDelay != nil) {
            failures=min(failures+1,7)
            let seconds=min(provider.cadence.ceiling,provider.cadence.retry*pow(2.0,Double(failures-1)))
            retryAt=now+max(seconds,result.retryDelay ?? 0)
        } else {
            retryAt=nil
            failures=0
        }
        if connected,!visibleCards.isEmpty {refreshIfDue()}
    }
}
