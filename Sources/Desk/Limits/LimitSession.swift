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
    static func run(_ action:LimitsRPC.Action, open:@escaping @MainActor (URL)->Bool) -> Response {
        var rpc=LimitsRPC(action)
        do {
            guard let cli=CodexExecutable.locate() else {throw LimitFailure.missingCLI}
            guard !Task.isCancelled else {throw CancellationError()}
            let fm=FileManager.default
            guard let support=fm.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else {throw LimitFailure.storage}
            let sessionHome=support.appendingPathComponent("Orbit-Codex",isDirectory:true)
            do {
                try fm.createDirectory(at:sessionHome,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            } catch {throw LimitFailure.storage}
            guard let attributes=try? fm.attributesOfItem(atPath:sessionHome.path),
                  attributes[.type] as? FileAttributeType == .typeDirectory,
                  attributes[.ownerAccountID] as? UInt32 == getuid(),
                  let permissions=attributes[.posixPermissions] as? Int,permissions & 0o077 == 0 else {throw LimitFailure.storage}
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
            try exchange(rpc:&rpc,reader:reader,writer:writer,open:open)
            return Response(authenticated:rpc.authenticated,reading:rpc.reading)
        } catch {
            return Response(authenticated:rpc.authenticated,failure:error as? LimitFailure ?? .service)
        }
    }

    // A single request at a time, bounded input and deadlines even on a stalled CLI.
    // Only call from a detached task. Do not log stdout, URLs or provider errors.
    static func exchange(rpc:inout LimitsRPC,reader:FileHandle,writer:FileHandle,
                         open:@escaping @MainActor (URL)->Bool, timeout:Double=20) throws {
        func send(_ packet:LimitsRPC.Object) throws {
            var bytes=try JSONSerialization.data(withJSONObject:packet)
            bytes.append(10)
            try writer.write(contentsOf:bytes)
        }
        var deadline=Date().addingTimeInterval(timeout)
        var fd=pollfd(fd:reader.fileDescriptor,events:Int16(POLLIN),revents:0)
        var scratch=[UInt8](repeating:0,count:8192), pending=Data()
        try send(rpc.hello)
        while !rpc.finished {
            if Task.isCancelled || Date() >= deadline {
                if let id=rpc.loginID {try? send(["method":"account/login/cancel","id":4,"params":["loginId":id]])}
                throw LimitFailure.timeout
            }
            let ready=poll(&fd,1,200)
            if ready == 0 || (ready<0 && errno==EINTR) {continue}
            guard ready>0 else {throw LimitFailure.service}
            let length=Darwin.read(fd.fd,&scratch,scratch.count)
            if length < 0 && errno==EINTR {continue}
            guard length>0,pending.count+length<=1024*1024 else {throw LimitFailure.service}
            pending.append(contentsOf:scratch.prefix(length))
            while let at=pending.firstIndex(of:10) {
                let line=pending[..<at]
                pending.removeSubrange(...at)
                guard !line.isEmpty else {continue}
                guard let reply=try JSONSerialization.jsonObject(with:line) as? LimitsRPC.Object else {throw LimitFailure.service}
                switch try rpc.receive(reply) {
                case .send(let packets):
                    for packet in packets {try send(packet)}
                    deadline=Date().addingTimeInterval(timeout)
                case .browse(let url):
                    guard !Task.isCancelled,DispatchQueue.main.sync(execute:{open(url)}) else {throw LimitFailure.browser}
                    deadline=Date().addingTimeInterval(180)
                case .wait:break
                case .end:return
                }
            }
        }
    }
}

/// One connection per local Orbit user, even with multiple cards and profiles.
/// Only the explicit opt-in survives restarts. Quotas stay in memory.
@MainActor final class LimitSession: ObservableObject {
    static let shared=LimitSession()
    private static let refreshInterval:TimeInterval=60
    private static let optIn="Orbit.CodexLimits.connected"
    @Published private(set) var connected:Bool
    @Published private(set) var busy=false
    @Published private(set) var authorizing=false
    @Published private(set) var reading:LimitReading?
    @Published private(set) var failure:LimitFailure?
    private var lastAttempt:Date?
    private var visibleCards=Set<UUID>()
    private var wakeup:Task<Void,Never>?
    var refreshScheduled:Bool {wakeup != nil}
    private var job:Task<LimitTransport.Response,Never>?
    private let defaults:UserDefaults
    typealias Runner = (LimitsRPC.Action, @escaping @MainActor (URL)->Bool) -> LimitTransport.Response
    private let runner:Runner
    init(defaults:UserDefaults = .standard,runner:@escaping Runner=LimitTransport.run) {
        self.defaults=defaults
        self.runner=runner
        connected=defaults.bool(forKey:Self.optIn)
    }
    /// Each rendered card registers independently, including a second view of
    /// the same tile. The last one leaving suspends the single refresh timer.
    func setVisible(_ id:UUID,_ visible:Bool) {
        if visible {
            if visibleCards.insert(id).inserted && visibleCards.count==1 {refreshIfDue()}
        } else if visibleCards.remove(id) != nil && visibleCards.isEmpty {
            cancelWakeup()
        }
    }
    private func cancelWakeup() {
        wakeup?.cancel()
        wakeup=nil
    }
    func refreshIfDue(now:Date = .now) {
        guard connected,!busy else{return}
        let elapsed=lastAttempt.map {now.timeIntervalSince($0)} ?? Self.refreshInterval
        guard (0..<Self.refreshInterval).contains(elapsed) else {
            perform(.refresh,now:now)
            return
        }
        guard !visibleCards.isEmpty,wakeup==nil else{return}
        let delay=Self.refreshInterval-elapsed
        wakeup=Task { [weak self] in
            do {try await Task.sleep(for:.seconds(delay))} catch {return}
            guard !Task.isCancelled,let self else{return}
            self.wakeup=nil
            self.refreshIfDue()
        }
    }
    func cancel() {job?.cancel()}
    func perform(_ action:LimitsRPC.Action,now:Date = .now) {
        guard !busy,action == .connect || connected else{return}
        cancelWakeup()
        // Clear the prior account snapshot before a newly visible request
        // can hide a credential error or surface another session.
        if action == .connect || action == .logout || failure?.involvesKeychain==true {reading=nil}
        busy=true
        failure=nil
        lastAttempt=now
        let task=Task.detached(priority:.utility) { [runner, weak self] in
            runner(action) { [weak self] url in
                guard let self,self.job?.isCancelled==false else{return false}
                self.authorizing=true
                return NSWorkspace.shared.open(url)
            }
        }
        job=task
        Task {
            let result=await task.value
            busy=false
            authorizing=false
            job=nil
            defer {
                if !visibleCards.isEmpty {refreshIfDue()}
            }
            guard !task.isCancelled else{return}
            if (action == .logout && result.failure==nil) || result.failure == .signedOut {
                connected=false
                defaults.removeObject(forKey:Self.optIn)
                reading=nil
            } else if result.authenticated {
                // Browser sign-in can take longer than one polling interval.
                if action == .connect {lastAttempt = .now}
                if !connected {
                    connected=true
                    defaults.set(true,forKey:Self.optIn)
                }
            }
            if connected,result.authenticated,let fresh=result.reading {reading=fresh}
            if result.failure == .unavailable || result.failure == .unsupported || result.failure?.involvesKeychain==true {reading=nil}
            failure=result.failure
        }
    }
}
