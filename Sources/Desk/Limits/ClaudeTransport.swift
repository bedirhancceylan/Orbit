import Foundation
import Darwin

/// Locate the signed Claude Code. Its identity is the one Anthropic publishes
/// for allowlists: https://code.claude.com/docs/en/setup
enum ClaudeExecutable {
    static func locate()->URL? {
        let home=FileManager.default.homeDirectoryForCurrentUser
        for candidate in candidates(home:home) {
            if let url=validated(candidate) {return url}
        }
        for editor in [".vscode",".vscode-insiders"] {
            let root=home.appendingPathComponent(editor+"/extensions",isDirectory:true)
            for candidate in extensionCandidates(in:root) {
                if let url=validated(candidate) {return url}
            }
        }
        return nil
    }

    static func candidates(home:URL)->[URL] {
        var urls=[home.appendingPathComponent(".local/bin/claude",isDirectory:false)]
        let native="@anthropic-ai/claude-code-darwin-"+CodexExecutable.architecture+"/claude"
        for prefix in [URL(fileURLWithPath:"/opt/homebrew",isDirectory:true),URL(fileURLWithPath:"/usr/local",isDirectory:true),
                       home.appendingPathComponent(".local",isDirectory:true)] {
            let modules="lib/node_modules/"
            for path in ["bin/claude",modules+"@anthropic-ai/claude-code/bin/claude.exe",
                         modules+"@anthropic-ai/claude-code/node_modules/"+native,modules+native] {
                let url=prefix.appendingPathComponent(path,isDirectory:false)
                if !urls.contains(url) {urls.append(url)}
            }
        }
        return urls
    }
    static func extensionCandidates(in root:URL)->[URL] {
        CodexExecutable.extensionCandidates(in:root,prefix:"anthropic.claude-code-",binary:"resources/native-binary/claude")
    }

    private struct Stamp:Equatable {
        let path:String
        let size:Int
        let modified:Date
    }
    private static let requirement=CodexExecutable.signature(identifier:"com.anthropic.claude-code",team:"Q6L2SF6YDW")
    private static let lock=NSLock()
    private static var verified:Stamp?

    /// The binary is several hundred megabytes. Hash an unchanged file once
    /// per launch of Orbit, not again for every reading.
    static func validated(_ candidate:URL)->URL? {
        let url=candidate.resolvingSymlinksInPath()
        guard let values=try? url.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey]),
              let size=values.fileSize,let modified=values.contentModificationDate else {return nil}
        let stamp=Stamp(path:url.path,size:size,modified:modified)
        if lock.withLock({verified==stamp}) {return url}
        guard let signed=CodexExecutable.signed(candidate,by:requirement) else {return nil}
        lock.withLock {verified=stamp}
        return signed
    }
}

/// Every step runs Anthropic's own program. It opens the browser, completes
/// the sign-in and keeps the session in Keychain. Orbit never receives a
/// password, cookie or token, and never sends a prompt to a model.
enum ClaudeTransport {
    static let folder="Orbit-Claude"
    static let usage=["-p","/usage","--output-format","stream-json","--verbose","--safe-mode",
                      "--no-session-persistence","--strict-mcp-config","--tools",""]
    static let signIn=["auth","login","--claudeai"]
    static let signOut=["auth","logout"]
    static let status=["auth","status","--json"]

    /// A fresh allowlist keeps API keys and overrides of a login shell out.
    static func environment(userHome:URL,sessionHome:URL,temporaryDirectory:URL,user:String=NSUserName()) throws->[String:String] {
        guard userHome.isFileURL,sessionHome.isFileURL,temporaryDirectory.isFileURL,
              sessionHome.lastPathComponent==folder,
              userHome.standardizedFileURL.path != sessionHome.standardizedFileURL.path else {throw LimitFailure.storage}
        return ["PATH":"/usr/bin:/bin","HOME":userHome.path,"USER":user,"LOGNAME":user,
                "CLAUDE_CONFIG_DIR":sessionHome.path,"TMPDIR":temporaryDirectory.path,"LANG":"en_US.UTF-8",
                "DISABLE_AUTOUPDATER":"1","DISABLE_TELEMETRY":"1","DISABLE_ERROR_REPORTING":"1"]
    }

    typealias Call=(_ arguments:[String],_ timeout:TimeInterval) throws->(status:Int32,output:Data)

    static func run(_ action:LimitsRPC.Action,open:@escaping @MainActor (URL)->Bool,stream:LimitStream?=nil)->LimitTransport.Response {
        do {
            guard let cli=ClaudeExecutable.locate() else {throw LimitFailure.missingCLI}
            guard !Task.isCancelled else {throw LimitFailure.timeout}
            let home=try LimitTransport.sessionFolder(folder)
            let fm=FileManager.default
            let variables=try environment(userHome:fm.homeDirectoryForCurrentUser,sessionHome:home,temporaryDirectory:fm.temporaryDirectory)
            return perform(action,exposed:{fm.fileExists(atPath:home.appendingPathComponent(".credentials.json").path)}) {
                try capture(cli,$0,environment:variables,folder:home,timeout:$1)
            }
        } catch {
            return .init(failure:error as? LimitFailure ?? .service)
        }
    }

    /// Sign in at most once per request. A failed reading asks for the account
    /// state, so an ended session is not reported as a lost connection.
    static func perform(_ action:LimitsRPC.Action,exposed:()->Bool={false},call:Call)->LimitTransport.Response {
        var authenticated=false
        func account() throws->ClaudeReport.Account {
            guard let value=ClaudeReport.account(try call(status,20).output) else {throw LimitFailure.service}
            return value
        }
        /// Claude Code falls back to a file when Keychain refuses the entry.
        func requireKeychain() throws {
            guard exposed() else {return}
            _=try? call(signOut,20)
            throw LimitFailure.keychain
        }
        do {
            guard ClaudeReport.supported(try call(["--version"],20).output) else {throw LimitFailure.outdatedCLI}
            if action == .logout {
                _=try call(signOut,20)
                guard try account() == .signedOut else {throw LimitFailure.service}
                return .init()
            }
            if action == .connect,try account() != .subscription {
                guard try call(signIn,300).status==0 else {throw LimitFailure.signedOut}
                guard try account() == .subscription else {throw LimitFailure.unsupported}
            }
            try requireKeychain()
            authenticated=true
            let outcome=ClaudeReport.parse(try call(usage,45).output)
            try requireKeychain()
            switch outcome {
            case .reading(let value):return .init(authenticated:true,reading:value)
            case .noMeters:throw LimitFailure.unavailable
            case .failed,.absent:
                switch try account() {
                case .signedOut:
                    authenticated=false
                    throw LimitFailure.signedOut
                case .other:throw LimitFailure.unsupported
                case .subscription:throw outcome == .failed ? LimitFailure.service:.unavailable
                }
            }
        } catch {
            return .init(authenticated:authenticated,failure:error as? LimitFailure ?? .service)
        }
    }

    /// Only call from a detached task. Output is bounded, never logged, and
    /// the child ends on cancellation, at the deadline or on oversized output.
    static func capture(_ executable:URL,_ arguments:[String],environment:[String:String],folder:URL,
                        timeout:TimeInterval,limit:Int=1024*1024) throws->(status:Int32,output:Data) {
        let process=Process(),pipe=Pipe()
        process.executableURL=executable
        process.arguments=arguments
        process.environment=environment
        process.currentDirectoryURL=folder
        process.standardInput=FileHandle.nullDevice
        process.standardError=FileHandle.nullDevice
        process.standardOutput=pipe
        try process.run()
        let reader=pipe.fileHandleForReading
        defer {
            try? reader.close()
            if process.isRunning {
                process.terminate()
                DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+1) {
                    if process.isRunning {kill(process.processIdentifier,SIGKILL)}
                }
            }
        }
        let deadline=Date().addingTimeInterval(timeout)
        var fd=pollfd(fd:reader.fileDescriptor,events:Int16(POLLIN),revents:0)
        var scratch=[UInt8](repeating:0,count:16384),output=Data(),open=true
        while open || process.isRunning {
            guard !Task.isCancelled,Date()<deadline else {throw LimitFailure.timeout}
            guard open else {usleep(20_000);continue}
            let ready=poll(&fd,1,200)
            if ready<0 && errno==EINTR {continue}
            guard ready>=0 else {throw LimitFailure.service}
            if ready==0 {
                // A helper of the child can keep the pipe open after it exits.
                if !process.isRunning {open=false}
                continue
            }
            let count=Darwin.read(fd.fd,&scratch,scratch.count)
            if count<0 && errno==EINTR {continue}
            guard count>0 else {open=false;continue}
            guard output.count+count<=limit else {throw LimitFailure.service}
            output.append(contentsOf:scratch.prefix(count))
        }
        return (process.terminationStatus,output)
    }
}
