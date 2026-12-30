import XCTest
@testable import Desk

/// Synthetic reports only. No test here starts Claude Code or reads an account.
final class ClaudeLimitsTests:XCTestCase {
    private let now=Date(timeIntervalSince1970:1_800_000_000)
    private typealias Object=[String:Any]

    private func row(_ kind:String,_ percent:Any,reset:Any?=nil,group:String="weekly",model:String?=nil)->Object {
        var value:Object=["kind":kind,"group":group,"percent":percent,"severity":"normal","is_active":false,"resets_at":reset ?? NSNull()]
        if let model {value["scope"]=["model":["display_name":model]]}
        return value
    }
    private func output(_ limits:Any)->Data {
        let lines:[Object]=[["type":"system","subtype":"init"],
            ["type":"assistant","message":["content":[["type":"text","text":"Current week: 77% used"]]],
             "usage_report":["session":["total_cost_usd":0],"rate_limits":limits]],
            ["type":"result","subtype":"success"]]
        return Data(lines.map{String(decoding:try! JSONSerialization.data(withJSONObject:$0),as:UTF8.self)}.joined(separator:"\n").utf8)
    }
    private func sample(week:Double=6)->Data {
        output(["limits":[row("weekly_scoped",12,reset:"2027-01-18T08:00:00Z",model:"Fable"),
                          row("weekly_all",week,reset:"2027-01-18T08:00:00.123456+00:00"),
                          row("session",31,reset:"2027-01-15T10:00:00.5Z",group:"session")]])
    }
    private func reading(_ data:Data) throws->LimitReading {
        guard case .reading(let value)=ClaudeReport.parse(data,now:now) else {throw LimitFailure.unavailable}
        return value
    }

    func testSixPercentUsedIsNinetyFourPercentLeft() throws {
        let value=try reading(sample())
        XCTAssertEqual(value.windows.map(\.remaining),[69,94,88])
        XCTAssertEqual(value.windows.map(\.scope),[.session,nil,.named("Fable")])
        XCTAssertEqual(value.weekly(at:now)?.remaining,94)
        XCTAssertEqual(value.weekly(at:now)?.reset,Date(timeIntervalSince1970:1_800_259_200))
        XCTAssertEqual(value.session(at:now)?.remaining,69)
        XCTAssertEqual(value.session(at:now)?.reset,Date(timeIntervalSince1970:1_800_007_200))
        XCTAssertNil(value.weekly(at:now+900))
        XCTAssertNil(value.session(at:now+900))
        XCTAssertEqual(value.ringPages,2)
    }

    func testNoPercentageIsInventedFromMissingOrInvalidRows() throws {
        for bad:Any in ["6",true,-1,NSNull()] {
            XCTAssertEqual(ClaudeReport.parse(output(["limits":[row("weekly_all",bad)]]),now:now),.noMeters)
        }
        XCTAssertEqual(ClaudeReport.parse(output(["limits":[row("weekly_scoped",4)]]),now:now),.noMeters)
        XCTAssertEqual(ClaudeReport.parse(output(["limits":[Object]()]),now:now),.noMeters)
        // The text twin still says 77%. It may be an old snapshot.
        XCTAssertEqual(ClaudeReport.parse(output(["limits":NSNull()]),now:now),.failed)
        XCTAssertEqual(ClaudeReport.parse(output(NSNull()),now:now),.failed)
        XCTAssertEqual(ClaudeReport.parse(Data(#"{"type":"assistant","message":{}}"#.utf8),now:now),.absent)
        XCTAssertEqual(ClaudeReport.parse(Data("not json\n{".utf8),now:now),.absent)
        XCTAssertEqual(try reading(output(["limits":[row("weekly_all",130)]])).windows.map(\.remaining),[0])
        let open=try reading(output(["limits":[row("weekly_all",0,reset:"soon")]]))
        XCTAssertEqual(open.windows,[LimitWindow(minutes:10080,remaining:100,reset:nil)])
    }

    func testAccountAndVersionReplies() {
        func account(_ text:String)->ClaudeReport.Account? {ClaudeReport.account(Data(text.utf8))}
        XCTAssertEqual(account(#"{"loggedIn":true,"authMethod":"claude.ai"}"#),.subscription)
        XCTAssertEqual(account(#"{"loggedIn":true,"authMethod":"api_key"}"#),.other)
        XCTAssertEqual(account(#"{"loggedIn":false,"authMethod":"none"}"#),.signedOut)
        XCTAssertNil(account("{}"))
        for (text,ok) in [("2.1.273 (Claude Code)\n",true),("2.1.358 (Claude Code)",true),("3.0.0",true),("2.1.272",false),
                          ("1.9.999",false),("",false),("2.1",false),("latest",false)] {
            XCTAssertEqual(ClaudeReport.supported(Data(text.utf8)),ok,text)
        }
    }

    // MARK: Transactions

    private final class Script {
        var loggedIn=false
        var signInWorks=true
        var usage=Data()
        var calls=[[String]]()
        var version="2.1.358 (Claude Code)"
        func call(_ arguments:[String],_ timeout:TimeInterval) throws->(status:Int32,output:Data) {
            calls.append(arguments)
            switch arguments {
            case ["--version"]:return (0,Data(version.utf8))
            case ClaudeTransport.signIn:
                loggedIn=signInWorks
                return (signInWorks ? 0:1,Data())
            case ClaudeTransport.signOut:
                loggedIn=false
                return (0,Data())
            case ClaudeTransport.status:
                return (loggedIn ? 0:1,Data(#"{"loggedIn":\#(loggedIn),"authMethod":"\#(loggedIn ? "claude.ai":"none")"}"#.utf8))
            case ClaudeTransport.usage:return (0,loggedIn ? usage:Data(#"{"type":"assistant","message":{}}"#.utf8))
            default:throw LimitFailure.service
            }
        }
    }

    func testSignInHappensOnceAndRefreshNeverOpensABrowser() {
        let script=Script()
        script.usage=sample()
        let first=ClaudeTransport.perform(.connect,call:script.call)
        XCTAssertTrue(first.authenticated)
        XCTAssertEqual(first.reading?.windows.map(\.remaining),[69,94,88])
        XCTAssertEqual(script.calls.filter{$0==ClaudeTransport.signIn}.count,1)
        script.calls=[]
        XCTAssertNotNil(ClaudeTransport.perform(.refresh,call:script.call).reading)
        XCTAssertEqual(script.calls,[["--version"],ClaudeTransport.usage])
        XCTAssertNotNil(ClaudeTransport.perform(.connect,call:script.call).reading)
        XCTAssertFalse(script.calls.contains(ClaudeTransport.signIn))
        let out=ClaudeTransport.perform(.logout,call:script.call)
        XCTAssertNil(out.failure)
        XCTAssertFalse(out.authenticated)
        XCTAssertEqual(ClaudeTransport.perform(.refresh,call:script.call).failure,.signedOut)
    }

    func testFailuresKeepTheirCause() {
        let script=Script()
        script.signInWorks=false
        XCTAssertEqual(ClaudeTransport.perform(.connect,call:script.call).failure,.signedOut)
        script.loggedIn=true
        script.usage=output(["limits":NSNull()])
        let lost=ClaudeTransport.perform(.refresh,call:script.call)
        XCTAssertEqual(lost.failure,.service)
        XCTAssertTrue(lost.authenticated)
        XCTAssertNil(lost.reading)
        script.usage=output(["limits":[Object]()])
        XCTAssertEqual(ClaudeTransport.perform(.refresh,call:script.call).failure,.unavailable)
        script.usage=sample()
        script.version="2.1.200"
        XCTAssertEqual(ClaudeTransport.perform(.refresh,call:script.call).failure,.outdatedCLI)
        XCTAssertEqual(ClaudeTransport.perform(.refresh,call:{_,_ in throw LimitFailure.timeout}).failure,.timeout)
    }

    func testASessionOutsideKeychainIsEndedAndNotUsed() {
        let script=Script()
        script.loggedIn=true
        script.usage=sample()
        let result=ClaudeTransport.perform(.refresh,exposed:{true},call:script.call)
        XCTAssertEqual(result.failure,.keychain)
        XCTAssertNil(result.reading)
        XCTAssertTrue(script.calls.contains(ClaudeTransport.signOut))
        XCTAssertFalse(script.calls.contains(ClaudeTransport.usage))
    }

    func testEnvironmentIsPrivateAndTheCommandHasNoTools() throws {
        let home=URL(fileURLWithPath:"/Users/example"),temp=URL(fileURLWithPath:"/tmp")
        let session=home.appendingPathComponent("Orbit-Claude")
        let values=try ClaudeTransport.environment(userHome:home,sessionHome:session,temporaryDirectory:temp,user:"example")
        XCTAssertEqual(values["CLAUDE_CONFIG_DIR"],session.path)
        XCTAssertEqual(values["HOME"],home.path)
        XCTAssertNil(values.keys.first{$0.contains("KEY") || $0.contains("TOKEN")})
        XCTAssertThrowsError(try ClaudeTransport.environment(userHome:home,sessionHome:home.appendingPathComponent(".claude"),temporaryDirectory:temp))
        XCTAssertEqual(Array(ClaudeTransport.usage.suffix(2)),["--tools",""])
        XCTAssertTrue(ClaudeTransport.usage.contains("--safe-mode"))
    }

    func testOutputIsBoundedAndASlowChildIsStopped() async throws {
        try await Task.detached {
            let shell=URL(fileURLWithPath:"/bin/sh"),folder=FileManager.default.temporaryDirectory
            func run(_ script:String,_ timeout:TimeInterval=10,limit:Int=1024) throws->(status:Int32,output:Data) {
                try ClaudeTransport.capture(shell,["-c",script],environment:["PATH":"/usr/bin:/bin"],folder:folder,timeout:timeout,limit:limit)
            }
            let done=try run("printf ready; exit 3")
            XCTAssertEqual(done.status,3)
            XCTAssertEqual(done.output,Data("ready".utf8))
            let start=Date()
            XCTAssertThrowsError(try run("sleep 30",0.3)) {XCTAssertEqual($0 as? LimitFailure,.timeout)}
            XCTAssertThrowsError(try run("while :; do printf 0123456789; done",10)) {XCTAssertEqual($0 as? LimitFailure,.service)}
            XCTAssertLessThan(Date().timeIntervalSince(start),8)
        }.value
    }

    // MARK: Sessions

    @MainActor private func settle(_ session:LimitSession) async throws {
        for _ in 0..<400 {
            if !session.busy {return}
            try await Task.sleep(for:.milliseconds(10))
        }
        XCTFail("Fixture did not finish")
    }

    @MainActor func testOneProviderNeverChangesTheOther() async throws {
        let suite="Orbit.Pair."+UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        let chat=LimitReading(windows:[.init(minutes:10080,remaining:42,reset:now+600)],date:now)
        let claudeReading=try reading(sample())
        let codex=LimitSession(defaults:defaults) {action,_ in action == .refresh ? .init(authenticated:true,failure:.service):.init(authenticated:true,reading:chat)}
        let claude=LimitSession(provider:.claude,defaults:defaults) {action,_ in action == .logout ? .init():.init(authenticated:true,reading:claudeReading)}
        codex.perform(.connect)
        claude.perform(.connect)
        XCTAssertTrue(claude.authorizing)
        XCTAssertFalse(codex.authorizing)
        try await settle(codex)
        try await settle(claude)
        XCTAssertEqual(codex.reading,chat)
        XCTAssertEqual(claude.reading,claudeReading)
        codex.perform(.refresh)
        try await settle(codex)
        XCTAssertEqual(codex.failure,.service)
        XCTAssertNil(claude.failure)
        XCTAssertNil(claude.retryAt)
        XCTAssertEqual(claude.reading,claudeReading)
        // Reopening Orbit keeps both connections, without a stored percentage.
        for provider in [LimitProvider.codex,.claude] {
            let reopened=LimitSession(provider:provider,defaults:defaults) {_,_ in .init()}
            XCTAssertTrue(reopened.connected)
            XCTAssertNil(reopened.reading)
        }
        claude.perform(.logout)
        try await settle(claude)
        XCTAssertFalse(claude.connected)
        XCTAssertTrue(codex.connected)
        XCTAssertFalse(LimitSession(provider:.claude,defaults:defaults).connected)
        XCTAssertTrue(LimitSession(defaults:defaults).connected)
    }

    @MainActor func testClaudeCadenceBackoffAndRecovery() async throws {
        let suite="Orbit.Cadence."+UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        defaults.set(true,forKey:"Orbit.ClaudeLimits.connected")
        var clock=now
        let lock=NSLock()
        var count=0,failing=false
        let value=try reading(sample())
        let session=LimitSession(defaults:defaults,streaming:false,clock:{clock},provider:.claude) {_,_,_ in
            lock.withLock {
                count+=1
                return failing ? .init(authenticated:true,failure:.service):.init(authenticated:true,reading:value)
            }
        }
        func reads()->Int {lock.withLock {count}}
        let card=UUID()
        session.setVisible(card,true)
        defer {session.setVisible(card,false)}
        try await settle(session)
        XCTAssertEqual(reads(),1)
        // Claude Code repeats its own copy for a minute. Do not ask for it.
        clock=now+74
        session.perform(.refresh)
        XCTAssertFalse(session.busy)
        clock=now+119
        session.refreshIfDue()
        XCTAssertFalse(session.busy)
        clock=now+120
        lock.withLock {failing=true}
        session.refreshIfDue()
        try await settle(session)
        XCTAssertEqual(reads(),2)
        XCTAssertEqual(session.retryAt,now+195)
        XCTAssertEqual(session.reading,value)
        XCTAssertTrue(session.connected)
        clock=now+194
        session.perform(.refresh)
        XCTAssertEqual(reads(),2)
        clock=now+195
        session.refreshIfDue()
        try await settle(session)
        XCTAssertEqual(session.retryAt,now+345)
        // Sleep stops the schedule. Waking up reads only when a reading is due.
        session.suspend()
        XCTAssertFalse(session.refreshScheduled)
        lock.withLock {failing=false}
        clock=now+4000
        session.resume()
        try await settle(session)
        XCTAssertEqual(reads(),4)
        XCTAssertNil(session.failure)
        XCTAssertNil(session.retryAt)
    }

    // MARK: Presentation

    @MainActor func testBothRingsUseTheirOwnReadingAndFailure() throws {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        let value=try reading(sample())
        for english in [false,true] {
            OrbitLanguage.english=english
            let claude=LimitRingData(weekly:value.weekly(at:now),session:value.session(at:now),measured:now)
            let face=PairedLimits(providers:[.claude,.codex],data:[.claude:claude,.codex:.init(actionTitle:"Connect")],
                                  live:true,select:{_ in},date:now)
            XCTAssertEqual(face.rings.map(\.provider),[.codex,.claude])
            XCTAssertEqual(face.rings.map(\.level),[nil,0.94])
            XCTAssertEqual(face.rings[1].period.reset,Date(timeIntervalSince1970:1_800_259_200))
            XCTAssertEqual(value.windows[0].title(0),english ? "Session":"Oturum")
            XCTAssertEqual(value.windows[2].title(2),english ? "Fable · weekly":"Fable · haftalık")
            XCTAssertNotEqual(LimitFailure.service.message(for:.claude),LimitFailure.service.message(for:.codex))
        }
    }

    func testTheTabbedCardKeepsTheMostUsedModelLimit() throws {
        let many=try reading(output(["limits":[row("session",10,group:"session"),row("weekly_all",20),
                                               row("weekly_scoped",5,model:"Fable"),row("weekly_scoped",70,model:"Opus")]]))
        XCTAssertEqual(many.featured(at:now).map(\.remaining),[90,80,30])
        XCTAssertEqual(many.presentation(at:now).count,4)
        guard case .limits(let second)=many.ink(at:now,provider:.claude,page:1) else {return XCTFail()}
        XCTAssertEqual(second.map(\.remaining),[95,30])
        XCTAssertEqual(second.map(\.provider),[.claude,.claude])
    }

    func testKnownInstallLocations() {
        let home=URL(fileURLWithPath:"/Users/example",isDirectory:true)
        let paths=ClaudeExecutable.candidates(home:home).map(\.path)
        XCTAssertEqual(paths.first,"/Users/example/.local/bin/claude")
        XCTAssertTrue(paths.contains("/opt/homebrew/bin/claude"))
        XCTAssertEqual(Set(paths).count,paths.count)
        XCTAssertFalse(paths.contains{$0.contains("/.claude/")})
        XCTAssertNil(ClaudeExecutable.validated(URL(fileURLWithPath:"/bin/sh")))
        XCTAssertNil(ClaudeExecutable.validated(URL(fileURLWithPath:"/nonexistent/claude")))
    }
}
