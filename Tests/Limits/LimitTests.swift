import XCTest
@testable import Desk

final class LimitTests:XCTestCase {
    private typealias Object=LimitsRPC.Object
    private let result:Object=["rateLimits":["primary":["usedPercent":23,"windowDurationMins":300,"resetsAt":2_000_000_000],
                                            "secondary":["usedPercent":100,"windowDurationMins":10080]]]
    private func response(_ id:Int,_ value:Object)->Object {["id":id,"result":value]}
    private func ready(_ action:LimitsRPC.Action = .connect) throws -> LimitsRPC {
        var rpc=LimitsRPC(action)
        XCTAssertEqual(rpc.hello["method"] as? String,"initialize")
        guard case .send(let packets)=try rpc.receive(response(0,[:])) else {throw LimitFailure.service}
        XCTAssertEqual(packets.compactMap{$0["method"] as? String},["initialized",action == .logout ? "account/logout":"account/read"])
        return rpc
    }
    func testCodexHomeIsSeparateFromTheLoginKeychainHome() throws {
        let user=URL(fileURLWithPath:"/Users/Orbit Test",isDirectory:true)
        let session=user.appendingPathComponent("Library/Application Support/Orbit-Codex",isDirectory:true)
        let tmp=URL(fileURLWithPath:"/tmp",isDirectory:true)
        let values=try LimitTransport.environment(userHome:user,sessionHome:session,temporaryDirectory:tmp)
        XCTAssertEqual(values["HOME"],user.path)
        XCTAssertEqual(values["CODEX_HOME"],session.path)
        XCTAssertEqual(Set(values.keys),["HOME","CODEX_HOME","TMPDIR","PATH","LANG"])
        XCTAssertEqual(LimitTransport.arguments.filter{$0.contains("cli_auth_credentials_store")},
                       ["cli_auth_credentials_store=\"keyring\""])
        XCTAssertThrowsError(try LimitTransport.environment(userHome:session,sessionHome:session,temporaryDirectory:tmp))
        XCTAssertThrowsError(try LimitTransport.environment(userHome:user,sessionHome:user.appendingPathComponent(".codex"),temporaryDirectory:tmp))
    }

    func testKeychainFailureNeverBecomesSignedInOrLeaksProviderDetails() throws {
        let missing="persist_failed: failed to write OAuth tokens to keyring: A default keychain could not be found."
        let failures:[(Any,LimitFailure)]=[
            (missing,.missingKeychain),
            (["code":"persist_failed","message":"Keyring unavailable"],.keychain),
            (["code":"persist_failed","data":["message":missing]] as Object,.missingKeychain),
            (["code":-25307],.missingKeychain),
            ("cancelled",.signedOut)
        ]
        for (error,expected) in failures {
            var rpc=try ready()
            _=try rpc.receive(response(1,["account":NSNull()]))
            _=try rpc.receive(response(2,["loginId":"id","authUrl":"https://auth.openai.com/authorize"]))
            let failure:Object=["loginId":"id","success":false,"error":error]
            XCTAssertThrowsError(try rpc.receive(["method":"account/login/completed","params":failure])) {
                XCTAssertEqual($0 as? LimitFailure,expected)
            }
            XCTAssertFalse(rpc.authenticated)
            XCTAssertNil(rpc.reading)
            XCTAssertNil(rpc.loginID)
        }
        var refresh=try ready(.refresh)
        let problem:Object=["message":"Keychain locked · private-details"]
        XCTAssertThrowsError(try refresh.receive(["id":1,"error":problem])) {
            XCTAssertEqual($0 as? LimitFailure,.keychain)
        }
        XCTAssertFalse(LimitFailure.keychain.message.contains("private-details"))
        XCTAssertEqual(LimitFailure.classify(["message":"request failed"],fallback:.service),.service)
    }
    func testNewCatalogAndProviderRoundTrip() throws {
        XCTAssertNil(Kind(rawValue:"ai"))
        XCTAssertNil(PanelID(rawValue:24))
        XCTAssertEqual(PanelID.limits.rawValue,28)
        XCTAssertTrue(OrbitTab.code.kinds.contains(.limits))
        XCTAssertFalse(PanelID.galleryOrder.contains{$0.matches("Ders Masam") || $0.matches("Yaşayan Masa")})
        let tile=Tile(PanelID.limits.record())
        for choice in LimitProvider.allCases {
            tile.limitProvider=choice
            let record=try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(tile.record))
            XCTAssertEqual(Tile(record).limitProvider,choice)
            XCTAssertEqual(choice.dashboard.scheme,"https")
            XCTAssertTrue(PanelID.limits.matches(choice.name))
        }
        tile.options["limitsProvider"]="https://invalid.example/"
        XCTAssertEqual(tile.limitProvider,.codex)
    }
    func testResponseLimitsAndReset() throws {
        let data=try JSONSerialization.data(withJSONObject:result)
        let raw=try XCTUnwrap(try JSONSerialization.jsonObject(with:data) as? Object)
        let time=Date(timeIntervalSince1970:1_999_998_000)
        let reading=try LimitReading.parse(raw,now:time)
        XCTAssertEqual(reading.windows.map(\.remaining),[77,0])
        XCTAssertEqual(reading.windows.map(\.minutes),[300,10080])
        XCTAssertFalse(reading.isStale(at:time+899))
        XCTAssertTrue(reading.isStale(at:time+900))
        XCTAssertFalse(reading.isStale(at:time-1),"The clock of a card is up to one second late")
        XCTAssertTrue(reading.isStale(at:time-6))
        XCTAssertFalse(reading.windows[0].expired(at:time))
        XCTAssertTrue(reading.windows[0].expired(at:time+2000))
        XCTAssertFalse(reading.windows[1].expired(at:time+2000))
    }
    func testSpecificBucketAndMissingValuesNeverShowFakeQuota() throws {
        var raw=result
        raw["rateLimitsByLimitId"]=["codex":["primary":["usedPercent":2.5]],"other":["primary":["usedPercent":41]]]
        XCTAssertEqual(try LimitReading.parse(raw).windows.map(\.remaining),[97.5])
        for invalid in [true,"10",NSNull(),Double.nan,-1] as [Any] {
            XCTAssertThrowsError(try LimitReading.parse(["rateLimits":["primary":["usedPercent":invalid]]]))
        }
        XCTAssertThrowsError(try LimitReading.parse(["rateLimits":["limitId":"other","primary":["usedPercent":57]]]))
        XCTAssertThrowsError(try LimitReading.parse(["rateLimits":["primary":NSNull()]]))
        let secondary=try LimitReading.parse(["rateLimits":["secondary":["usedPercent":102,"windowDurationMins":10080]]])
        XCTAssertEqual(secondary.windows.map(\.remaining),[0])
    }
    func testNormalLoginOnlyRequestsDocumentedQuota() throws {
        var rpc=try ready()
        guard case .send(let start)=try rpc.receive(response(1,["account":NSNull()])) else {return XCTFail()}
        XCTAssertEqual(start.first?["method"] as? String,"account/login/start")
        let location="https://auth.openai.com/authorize"
        guard case .browse(let url)=try rpc.receive(response(2,["loginId":"test","authUrl":location])) else {return XCTFail()}
        XCTAssertEqual(url.absoluteString,location)
        guard case .wait=try rpc.receive(["method":"account/login/completed","params":["success":true,"loginId":"unrelated"]]) else{return XCTFail()}
        guard case .send(let request)=try rpc.receive(["method":"account/login/completed","params":["success":true,"loginId":"test"]]) else{return XCTFail()}
        XCTAssertEqual(request.first?["method"] as? String,"account/rateLimits/read")
        guard case .end=try rpc.receive(response(3,result)) else {return XCTFail()}
        XCTAssertEqual(rpc.reading?.windows.first?.remaining,77)
        XCTAssertTrue(rpc.finished && rpc.authenticated)
    }
    func testRefreshNeverStartsLoginAndNoImplicitLogout() throws {
        var rpc=try ready(.refresh)
        XCTAssertThrowsError(try rpc.receive(response(1,["account":NSNull()]))) {XCTAssertEqual($0 as? LimitFailure,.signedOut)}
        var api=try ready()
        XCTAssertThrowsError(try api.receive(response(1,["account":["type":"apiKey"]]))) {XCTAssertEqual($0 as? LimitFailure,.unsupported)}
        var active=try ready(.refresh)
        guard case .send(let packets)=try active.receive(response(1,["account":["type":"chatgpt"]])) else {return XCTFail()}
        XCTAssertEqual(packets[0]["method"] as? String,"account/rateLimits/read")
        XCTAssertThrowsError(try active.receive(["id":2,"error":["code":-1]]))
        var exit=try ready(.logout)
        guard case .end=try exit.receive(response(1,[:])) else {return XCTFail()}
        XCTAssertFalse(exit.authenticated)
    }
    func testSignInURLAllowlist() {
        for invalid in ["file:///Applications","http://chatgpt.com","https://chatgpt.com.other.org","https://chatgpt.com@other.org",
                        "https://other.org@chatgpt.com","https://chatgpt.com:8080/path","https://127.0.0.1"] {
            XCTAssertNil(LimitsRPC.loginURL(invalid))
        }
        XCTAssertNotNil(LimitsRPC.loginURL("https://chatgpt.com/codex/login?state=test"))
    }
    func testStdioBoundariesTimeoutAndExit() async throws {
        let packets:[Object]=[response(0,[:]),["method":"account/updated"],response(1,["account":["type":"chatgpt"]]),response(2,result)]
        let stream=try packets.reduce(into:Data()) { dst,packet in dst.append(try JSONSerialization.data(withJSONObject:packet));dst.append(10) }
        try await Task.detached {
            let input=Pipe(), output=Pipe()
            try input.fileHandleForWriting.write(contentsOf:stream)
            var rpc=LimitsRPC(.refresh)
            try LimitTransport.exchange(rpc:&rpc,reader:input.fileHandleForReading,writer:output.fileHandleForWriting,open:{_ in false},timeout:0.5)
            XCTAssertEqual(rpc.reading?.windows.map(\.remaining),[77,0])
            var stalled=LimitsRPC(.connect)
            XCTAssertThrowsError(try LimitTransport.exchange(rpc:&stalled,reader:input.fileHandleForReading,writer:output.fileHandleForWriting,open:{_ in false},timeout:0.01)) {XCTAssertEqual($0 as? LimitFailure,.timeout)}
            try input.fileHandleForWriting.close()
            XCTAssertThrowsError(try LimitTransport.exchange(rpc:&stalled,reader:input.fileHandleForReading,writer:output.fileHandleForWriting,open:{_ in false},timeout:0.5)) {XCTAssertEqual($0 as? LimitFailure,.service)}
        }.value
    }
    @MainActor func testNoImplicitConnectionAndSharedRefresh() async throws {
        let name=scratchSuite("limits.qa.")
        let defaults=try XCTUnwrap(UserDefaults(suiteName:name))
        defer {defaults.removePersistentDomain(forName:name)}
        let value=try LimitReading.parse(result)
        let session=LimitSession(defaults:defaults) { action,_ in
            action == .logout ? .init() : .init(authenticated:true,reading:value)
        }
        let first=UUID(),second=UUID()
        session.setVisible(first,true)
        session.setVisible(second,true)
        session.refreshIfDue()
        XCTAssertFalse(session.connected || session.busy)
        XCTAssertFalse(session.refreshScheduled)
        session.perform(.connect)
        while session.busy {try await Task.sleep(for:.milliseconds(10))}
        XCTAssertTrue(session.connected)
        XCTAssertEqual(session.reading,value)
        XCTAssertTrue(session.refreshScheduled)
        session.setVisible(first,false)
        XCTAssertTrue(session.refreshScheduled)
        session.setVisible(second,false)
        XCTAssertFalse(session.refreshScheduled)
        session.setVisible(first,true)
        XCTAssertTrue(session.refreshScheduled)
        let restored=LimitSession(defaults:defaults,runner:{_,_ in .init(failure:.signedOut)})
        XCTAssertTrue(restored.connected)
        XCTAssertNil(restored.reading)
        session.refreshIfDue()
        XCTAssertFalse(session.busy)
        session.perform(.logout)
        while session.busy {try await Task.sleep(for:.milliseconds(10))}
        XCTAssertFalse(session.connected)
        XCTAssertNil(session.reading)
        XCTAssertFalse(session.refreshScheduled)
        XCTAssertFalse(LimitSession(defaults:defaults).connected)
    }

    @MainActor func testMinuteRefreshBoundaryAndBusyGuard() async throws {
        let name=scratchSuite("limits.qa.")
        let defaults=try XCTUnwrap(UserDefaults(suiteName:name))
        defer {defaults.removePersistentDomain(forName:name)}
        let value=try LimitReading.parse(result)
        let requests=expectation(description:"Manual refresh and two automatic refreshes")
        requests.expectedFulfillmentCount=3
        requests.assertForOverFulfill=true
        let session=LimitSession(defaults:defaults) { action,_ in
            if action == .refresh {requests.fulfill()}
            return .init(authenticated:true,reading:value)
        }
        session.perform(.connect)
        while session.busy {try await Task.sleep(for:.milliseconds(10))}
        let start=Date()
        session.perform(.refresh,now:start)
        while session.busy {try await Task.sleep(for:.milliseconds(10))}
        for offset in [60.0,120.0] {
            session.refreshIfDue(now:start+offset-0.01)
            XCTAssertFalse(session.busy)
            session.refreshIfDue(now:start+offset)
            XCTAssertTrue(session.busy)
            // A second caller cannot start another request while this one is pending.
            session.refreshIfDue(now:start+offset+60)
            while session.busy {try await Task.sleep(for:.milliseconds(10))}
        }
        await fulfillment(of:[requests],timeout:1)
    }

    func testCancelledSignInAndRejectedCallbackDoNotReadUsage() throws {
        for success in [false,true] {
            var rpc=try ready()
            _=try rpc.receive(response(1,["account":NSNull()]))
            if success {
                XCTAssertThrowsError(try rpc.receive(response(2,["authUrl":"https://invalid.example/","loginId":"abc"]))) {
                    XCTAssertEqual($0 as? LimitFailure,.browser)
                }
            } else {
                _=try rpc.receive(response(2,["authUrl":"https://auth.openai.com/authorize","loginId":"abc"]))
                XCTAssertThrowsError(try rpc.receive(["method":"account/login/completed","params":["loginId":"abc","success":false]])) {
                    XCTAssertEqual($0 as? LimitFailure,.signedOut)
                }
            }
            XCTAssertNil(rpc.reading)
            XCTAssertFalse(rpc.authenticated)
        }
    }

    /// Optional on-device check, with a clean CLI home and a system-enforced network denial.
    func testInstalledCodexOffline() async throws {
        guard let path=ProcessInfo.processInfo.environment["ORBIT_TEST_CODEX"] else {throw XCTSkip("Use ORBIT_TEST_CODEX to test an installed signed tool offline.")}
        let executable=try XCTUnwrap(CodexExecutable.validated(URL(fileURLWithPath:path)))
        try await Task.detached {
            let fm=FileManager.default
            let temp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
            try fm.createDirectory(at:temp,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            defer {try? fm.removeItem(at:temp)}
            let child=Process(),input=Pipe(),output=Pipe()
            child.executableURL=URL(fileURLWithPath:"/usr/bin/sandbox-exec")
            child.arguments=["-p","(version 1)(allow default)(deny network*)",executable.path,
                             "app-server","-c","cli_auth_credentials_store=\"ephemeral\"","-c","analytics.enabled=false"]
            let session=temp.appendingPathComponent("Orbit-Codex",isDirectory:true)
            try fm.createDirectory(at:session,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            child.currentDirectoryURL=session
            child.environment=try LimitTransport.environment(userHome:temp,sessionHome:session,temporaryDirectory:temp)
            child.standardError=FileHandle.nullDevice
            child.standardInput=input
            child.standardOutput=output
            try child.run()
            defer {
                try? input.fileHandleForWriting.close()
                if child.isRunning {child.terminate()}
                child.waitUntilExit()
            }
            var client=LimitsRPC(.refresh)
            XCTAssertThrowsError(try LimitTransport.exchange(rpc:&client,reader:output.fileHandleForReading,writer:input.fileHandleForWriting,open:{_ in false},timeout:10)) {
                XCTAssertEqual($0 as? LimitFailure,.signedOut)
            }
            XCTAssertFalse(client.authenticated)
            XCTAssertNil(client.loginID)
            XCTAssertNil(client.reading)
        }.value
    }
}
