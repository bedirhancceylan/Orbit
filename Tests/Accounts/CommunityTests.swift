import XCTest
@testable import Desk

private final class CommunityTestDefaults:UserDefaults {
    var memory:[String:String]=[:]
    override func string(forKey key:String) -> String? {memory[key]}
    override func set(_ value:Any?,forKey key:String) {memory[key]=value as? String}
    override func removeObject(forKey key:String) {memory[key]=nil}
}

/// These fixtures exercise parsing and outgoing field selection without
/// creating an account, starting a browser, opening a connection or using Keychain.
final class CommunityTests:XCTestCase {
    private let marker = String(repeating:"A",count:40)+"_-A"
    private let profile = CommunityProfile(name:"Çağla",code:"0FA11234A567",email:"local@example.invalid",sharing:false)

    private func view(_ peers:[StudyPeer]) -> CommunityResponse {
        CommunityResponse(me:profile,friends:peers,cursor:marker)
    }
    private func peer(_ state:FriendState = .away, _ seconds:Int? = nil, relation:StudyPeer.Relation = .friend,
                      code:String = "ABCD012300F0", name:String = "Deniz") -> StudyPeer {
        StudyPeer(code:code,name:name,relation:relation,state:state,seconds:seconds)
    }

    func testAuthenticationRequiresAnExplicitlyEnabledMethod() throws {
        for email in [true,false] {
            for google in [true,false] {
                let reply=CommunityResponse(version:1,emailEnabled:email,googleEnabled:google)
                if !email && !google {
                    XCTAssertThrowsError(try CommunityMethods(reply))
                    continue
                }
                let options=try CommunityMethods(reply)
                XCTAssertEqual(options.allows("google"),google)
                for action in ["login","signup","reset"] {XCTAssertEqual(options.allows(action),email)}
                XCTAssertFalse(options.allows("unknown"))
            }
        }
        XCTAssertThrowsError(try CommunityMethods(CommunityResponse(version:2,emailEnabled:true)))
        XCTAssertThrowsError(try CommunityMethods(CommunityResponse(version:1,googleEnabled:true,error:"server")))
        XCTAssertThrowsError(try CommunityMethods(CommunityResponse(version:1)))
        XCTAssertFalse(try CommunityMethods(CommunityResponse(version:1,emailEnabled:true)).google)
        XCTAssertFalse(try CommunityMethods(CommunityResponse(version:1,googleEnabled:true)).email)
    }

    func testPrivateAccountRegistrationWithoutExternalProviders() throws {
        let reply=try JSONDecoder().decode(CommunityResponse.self,from:Data("""
            {"version":1,"emailEnabled":false,"googleEnabled":false,"inviteEnabled":true}
            """.utf8))
        let options=try CommunityMethods(reply)
        XCTAssertTrue(options.invitation)
        XCTAssertTrue(options.email)
        XCTAssertFalse(options.google)
        for action in ["login","signup","reset"] {XCTAssertTrue(options.allows(action))}
        XCTAssertThrowsError(try CommunityMethods(CommunityResponse(version:1,emailEnabled:true,inviteEnabled:true)))
        XCTAssertThrowsError(try CommunityMethods(CommunityResponse(version:1,googleEnabled:true,inviteEnabled:true)))
        XCTAssertEqual(CommunityProfile.name(first:"  Çağla  ",last:"  İpek "),"Çağla İpek")
        XCTAssertNil(CommunityProfile.name(first:"",last:"İpek"))
        XCTAssertNil(CommunityProfile.name(first:"Bir",last:" "))
        XCTAssertNil(CommunityProfile.name(first:"Bir",last:"Ad\nSoyad"))
        XCTAssertNil(CommunityProfile.name(first:String(repeating:"x",count:48),last:"Soyad"))
    }

    func testFriendCodeAndOwnerInvitationAreDistinct() {
        XCTAssertEqual(CommunityProfile.canonicalCode("  0fa1-1234-a567\n"),profile.code)
        XCTAssertEqual(CommunityProfile.canonicalCode("0fa1 1234 a567"),profile.code)
        XCTAssertEqual(CommunityProfile.display(profile.code),"0FA1-1234-A567")
        XCTAssertNil(CommunityProfile.canonicalCode(profile.code,length:32))
        let registration="01234567-89abcdef-01234567-89ABCDEF"
        XCTAssertNil(CommunityProfile.canonicalCode(registration))
        XCTAssertEqual(CommunityProfile.canonicalCode(registration,length:32),"0123456789ABCDEF0123456789ABCDEF")
        for malformed in ["","1234","0FA1-1234-A56Z","0FA1-1234-A56１","0FA1-1234-A56\u{0}7"] {
            XCTAssertNil(CommunityProfile.canonicalCode(malformed))
        }
    }

    @MainActor func testOnlySupportedMethodsAppearWhenConnectingAndRestoring() async throws {
        let prefs=try XCTUnwrap(CommunityTestDefaults(suiteName:UUID().uuidString))
        var calls=0
        let address="https://orbit.example.invalid"
        let read:Community.OptionsReader = { service in
            XCTAssertEqual(service.base.absoluteString,address)
            calls+=1
            return CommunityResponse(version:1,emailEnabled:calls==1,googleEnabled:calls>1)
        }
        let local=Community(focus:FocusStore(),defaults:prefs,serviceURL:nil,fetchOptions:read)
        await local.loadMethods()
        XCTAssertEqual(calls,0)
        XCTAssertNil(local.origin)
        await local.connect(address)
        XCTAssertEqual(local.methods?.email,true)
        XCTAssertEqual(local.methods?.google,false)
        let restored=Community(focus:FocusStore(),defaults:prefs,serviceURL:nil,fetchOptions:read)
        XCTAssertEqual(restored.origin?.absoluteString,address)
        XCTAssertNil(restored.methods)
        XCTAssertEqual(calls,1)
        await restored.loadMethods()
        XCTAssertEqual(restored.methods?.email,false)
        XCTAssertEqual(restored.methods?.google,true)
        await restored.loadMethods()
        XCTAssertEqual(calls,2)
        restored.closeAccountSheet()
        XCTAssertNil(restored.methods)
        restored.changeServer()
        XCTAssertTrue(prefs.memory.isEmpty)
    }

    @MainActor func testUnavailableAndDelayedOptionsCannotEnableSignIn() async throws {
        let prefs=try XCTUnwrap(CommunityTestDefaults(suiteName:UUID().uuidString))
        let address="https://orbit.example.invalid"
        var retries=0
        let bundled=Community(focus:FocusStore(),defaults:prefs,serviceURL:address,fetchOptions:{ _ in
            retries+=1
            return CommunityResponse(version:1,emailEnabled:retries>1,googleEnabled:false)
        })
        await bundled.loadMethods()
        XCTAssertNil(bundled.methods)
        XCTAssertNotNil(bundled.methodsFailure)
        await bundled.loadMethods()
        XCTAssertNil(bundled.methodsFailure)
        XCTAssertEqual(bundled.methods?.email,true)
        weak var pending:Community?
        let local=Community(focus:FocusStore(),defaults:prefs,serviceURL:nil,fetchOptions:{ _ in
            pending?.closeAccountSheet()
            return CommunityResponse(version:1,googleEnabled:true)
        })
        pending=local
        await local.connect(address)
        XCTAssertFalse(local.busy)
        XCTAssertNil(local.origin)
        XCTAssertNil(local.methods)
        XCTAssertTrue(prefs.memory.isEmpty)
    }

    func testServerOriginAllowsOnlyHTTPSRoot() {
        XCTAssertEqual(CommunityAPI.origin("  https://orbit.example.invalid/\n")?.absoluteString,"https://orbit.example.invalid")
        XCTAssertEqual(CommunityAPI.origin("https://orbit.example.invalid:8443")?.port,8443)
        for input in ["", "localhost", "https://", "file:///test", "http://localhost:8000", "orbitstudy://auth",
                      "https://user@example.invalid", "https://user:secret@example.invalid",
                      "https://example.invalid:0", "https://example.invalid:65536", "https://example.invalid/v1",
                      "https://example.invalid/?q=1", "https://example.invalid#local",
                      "https://example.invalid/%2F", "https://example.invalid\\test"] {
            XCTAssertNil(CommunityAPI.origin(input),input)
        }
    }

    func testFocusStatesAndDailyDurationAcrossBoundaries() {
        XCTAssertEqual(FriendState(.work),.study)
        XCTAssertEqual(FriendState(.rest),.rest)
        XCTAssertEqual(FriendState(.idle),.idle)
        XCTAssertEqual(FriendState.rest.rawValue,"break")
        XCTAssertEqual(Set([FriendState.study.label,FriendState.rest.label,FriendState.idle.label,FriendState.away.label]).count,4)
        XCTAssertEqual(FriendState.duration(Int.min),FriendState.duration(0))
        XCTAssertEqual(FriendState.duration(59),"59 "+orbitText("sn","s"))
        XCTAssertEqual(FriendState.duration(60),"1 "+orbitText("dk","min"))
        XCTAssertEqual(FriendState.duration(3599),"59 "+orbitText("dk","min"))
        XCTAssertEqual(FriendState.duration(3661),"1 "+orbitText("sa","h")+" 1 "+orbitText("dk","min"))
        XCTAssertEqual(FriendState.duration(Int.max),FriendState.duration(90000))
    }

    func testPresenceUsesOnlyPermittedFieldsAndAwayDropsDailyDuration() throws {
        let away = CommunityAPI.presence(.away,seconds:7200,enable:true)
        XCTAssertEqual(away as? [String:String],["state":"away"])
        for state in [FriendState.idle,.study,.rest] {
            for (provided,expected) in [(Int.min,0),(0,0),(3600,3600),(90000,90000),(Int.max,90000)] {
                let body = CommunityAPI.presence(state,seconds:provided)
                XCTAssertEqual(Set(body.keys),["state","seconds","enable"])
                XCTAssertEqual(body["state"] as? String,state.rawValue)
                XCTAssertEqual(body["seconds"] as? Int,expected)
                XCTAssertEqual(body["enable"] as? Bool,false)
                XCTAssertTrue(JSONSerialization.isValidJSONObject(body))
            }
            XCTAssertEqual(CommunityAPI.presence(state,seconds:0,enable:true)["enable"] as? Bool,true)
        }
    }

    func testProfileAndFriendResponsesDecodeWithoutConflatingRequestsAndFriends() throws {
        let data = Data("""
        {"me":{"name":"Çağla","code":"0FA11234A567","email":"local@example.invalid","sharing":false},
         "friends":[{"code":"ABCD012300F0","name":"Deniz","relation":"friend","state":"break","seconds":367},
                    {"code":"ABCD012300F1","name":"Elif","relation":"sent","state":"away"},
                    {"code":"ABCD012300F2","name":"Can","relation":"received","state":"away"}],
         "cursor":"\(marker)"}
        """.utf8)
        let response = try JSONDecoder().decode(CommunityResponse.self,from:data)
        XCTAssertTrue(response.validView)
        XCTAssertEqual(response.me,profile)
        XCTAssertEqual(response.me?.readableCode,"0FA1-1234-A567")
        let friends = try XCTUnwrap(response.friends)
        XCTAssertEqual(friends.map(\.relation),[.friend,.sent,.received])
        XCTAssertEqual(friends[0],peer(.rest,367))
        XCTAssertEqual(friends.map(\.seconds),[367,nil,nil])
        for (key,bad) in [("break","unknown"),("received","unknown"),("367","\"367\"")] {
            let malformed = String(decoding:data,as:UTF8.self).replacingOccurrences(of:key,with:bad)
            XCTAssertThrowsError(try JSONDecoder().decode(CommunityResponse.self,from:Data(malformed.utf8)))
        }
    }

    func testInvalidFriendsAndMissingViewFieldsFailClosed() {
        XCTAssertTrue(view([]).validView)
        XCTAssertTrue(view([peer()]).validView)
        for state in [FriendState.idle,.study,.rest] {
            XCTAssertTrue(view([peer(state,0)]).validView)
            XCTAssertTrue(view([peer(state,90000)]).validView)
            for duration:Int? in [nil,-1,90001] { XCTAssertFalse(view([peer(state,duration)]).validView) }
            for relation in [StudyPeer.Relation.received,.sent] {
                XCTAssertFalse(view([peer(state,100,relation:relation)]).validView)
            }
        }
        XCTAssertFalse(view([peer(.away,0)]).validView)
        XCTAssertFalse(view([peer(),peer()]).validView)
        XCTAssertFalse(view([peer(code:"123")]).validView)
        XCTAssertFalse(view([peer(name:String(repeating:"X",count:49))]).validView)
        let maxPeers = (0..<150).map { peer(code:String(format:"%012X",$0)) }
        XCTAssertTrue(view(maxPeers).validView)
        XCTAssertFalse(view(maxPeers+[peer()]).validView)
        var incomplete = view([])
        incomplete.me = nil
        XCTAssertFalse(incomplete.validView)
        incomplete = view([])
        incomplete.cursor = ""
        XCTAssertFalse(incomplete.validView)
        incomplete = view([])
        incomplete.friends = nil
        XCTAssertFalse(incomplete.validView)
    }

    func testRejectSelfReferencesInvalidCodesNamesAndCursor() {
        XCTAssertFalse(view([peer(code:profile.code)]).validView)
        for code in ["123", "ABCDEF01234Z", "abcdef012345", "0123 4567890", "0123456789ABC"] {
            XCTAssertFalse(view([peer(code:code)]).validView)
            var bad = view([])
            bad.me = CommunityProfile(name:"Çağla",code:code,email:profile.email,sharing:false)
            XCTAssertFalse(bad.validView)
        }
        for name in ["","Line\nBreak","Tab\tName","\u{2028}Name",String(repeating:"🌿",count:25)] {
            XCTAssertFalse(view([peer(name:name)]).validView)
            var bad = view([])
            bad.me = CommunityProfile(name:name,code:profile.code,email:profile.email,sharing:false)
            XCTAssertFalse(bad.validView)
        }
        XCTAssertTrue(view([peer(name:String(repeating:"🌿",count:24))]).validView)
        for invalid in [String(marker.dropLast()),marker+"A",String(repeating:"+",count:43),String(repeating:" ",count:43)] {
            var bad = view([])
            bad.cursor = invalid
            XCTAssertFalse(bad.validView)
        }
    }

    @MainActor func testGoogleAuthorizationAndCallbackBoundaries() async {
        let endpoint = "accounts.google.com/o/oauth2/v2/auth"
        XCTAssertNotNil(GoogleWindow.validatedURL("https://"+endpoint+"?response_type=code"))
        for bad in ["http://"+endpoint,"https://other.example.invalid/o/oauth2/v2/auth",
                    "https://accounts.google.com.example.invalid/o/oauth2/v2/auth",
                    "https://accounts.google.com:8443/o/oauth2/v2/auth",
                    "https://user@"+endpoint,"https://"+endpoint+"/extra",
                    "https://"+endpoint+"#fragment"] {
            XCTAssertNil(GoogleWindow.validatedURL(bad))
        }
        let callback = "orbitstudy://auth/complete?ticket="
        XCTAssertEqual(GoogleWindow.ticket(URL(string:callback+marker)),marker)
        XCTAssertNil(GoogleWindow.ticket(nil))
        for bad in ["https://auth/complete?ticket="+marker,"orbitstudy://other/complete?ticket="+marker,
                    "orbitstudy://auth/wrong?ticket="+marker, "orbitstudy://auth/complete?code="+marker,
                    callback,callback+String(marker.dropLast()),callback+marker+"x",
                    "orbitstudy://user@auth/complete?ticket="+marker,
                    "orbitstudy://auth:443/complete?ticket="+marker,
                    "orbitstudy://auth/%63omplete?ticket="+marker,
                    callback+marker+"#fragment",callback+marker+"&ticket="+marker,
                    callback+marker+"&other=value",callback+String(repeating:"+",count:43)] {
            XCTAssertNil(GoogleWindow.ticket(URL(string:bad)))
        }
    }

    func testUnknownServerMessagesAreNotDisplayedAsLocalInstructions() {
        let message = "fixture.example.invalid/unsupported"
        XCTAssertEqual(CommunityIssue(message).errorDescription,CommunityIssue("server").errorDescription)
        XCTAssertFalse(CommunityIssue(message).localizedDescription.contains(message))
    }
}
