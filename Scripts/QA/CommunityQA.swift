import Foundation

/// Black-box client/server compatibility test. No AppKit startup or vault use.
/// Run via Scripts/community.sh. The parent process delivers local mail on stdin.
@main
struct CommunityQA {
    struct Failure: Error { let step: String }
    struct Mail: Decodable { let email, purpose, code: String }
    struct Account { let profile: CommunityProfile; let token: String }

    static func check(_ condition: Bool, _ step: String) throws {
        guard condition else { throw Failure(step: step) }
    }
    static func main() async {
        do {
            try await run()
        } catch {
            let step = (error as? Failure)?.step ?? (error as? CommunityIssue)?.code ?? "transport or decoding"
            FileHandle.standardError.write(Data("Community QA failed — \(step)\n".utf8))
            exit(1)
        }
    }

    static func run() async throws {
        guard CommandLine.arguments.count == 2, let port = UInt16(CommandLine.arguments[1]), port > 0,
              let base = URL(string: "http://127.0.0.1:\(port)") else { throw Failure(step:"loopback port") }
        // Test-only injection. User-entered service addresses still require HTTPS.
        try check(CommunityAPI.origin(base.absoluteString) == nil, "production HTTPS validation")
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        let api = CommunityAPI(base: base, configuration: config)
        let password = "only for local integration"
        let replacement = "new local integration passphrase"

        func expect(_ code: String, _ path: String, _ body: [String:Any], _ token: String? = nil) async throws {
            do {
                _ = try await api.post(path, body, token: token)
                throw Failure(step: "expected rejection of " + path)
            } catch let problem as CommunityIssue {
                try check(problem.code == code, path + " error response")
            }
        }
        func verified(_ email: String, _ purpose: String) async throws -> [String:Any] {
            let response = try await api.post("email", ["email":email, "purpose":purpose])
            guard let challenge = response.challenge, challenge.count == 43, let line = readLine() else {
                throw Failure(step:"email challenge")
            }
            let mail = try JSONDecoder().decode(Mail.self, from: Data(line.utf8))
            try check(mail.email == email && mail.purpose == purpose && mail.code.count == 8, "matching email delivery")
            return ["email":email, "challenge":challenge, "code":mail.code]
        }
        func account(_ response: CommunityResponse) throws -> Account {
            guard response.validView, let me = response.me, let token = response.token, token.utf8.count == 43,
                  !me.sharing, me.readableCode.count == 14 else { throw Failure(step:"account response") }
            return Account(profile:me, token:token)
        }
        func signup(_ email: String, _ name: String) async throws -> Account {
            var data = try await verified(email, "signup")
            data["name"] = name
            data["password"] = password
            let response = try await api.post("signup", data)
            let created = try account(response)
            try check(created.profile.email == email && created.profile.name == name && response.friends == [], "new user")
            return created
        }
        func assertPeer(_ response: CommunityResponse, _ other: Account, _ relation: StudyPeer.Relation,
                        _ state: FriendState, _ seconds: Int? = nil) throws {
            guard response.validView, let list = response.friends, list.count == 1, let peer = list.first,
                  peer.name == other.profile.name, peer.code == other.profile.code, peer.relation == relation,
                  peer.state == state, peer.seconds == seconds else { throw Failure(step:"peer data and permissions") }
        }
        func update(_ user: Account, _ state: FriendState, _ seconds: Int, _ enable: Bool = false) async throws {
            let body = CommunityAPI.presence(state, seconds:seconds, enable:enable)
            let reply = try await api.post("presence", body, token:user.token)
            try check(reply.validView && reply.me?.sharing == (state != .away), "sharing")
        }

        let ada = try await signup("ada@example.invalid", "Ada Ç.")
        let deniz = try await signup("deniz@example.invalid", "Deniz")
        try check(ada.profile.code != deniz.profile.code, "distinct account codes")
        try await expect("login", "login", ["email":ada.profile.email, "password":replacement])
        print("✓ CommunityAPI email, signup and login error")

        try await expect("disabled", "presence", CommunityAPI.presence(.study, seconds:0), ada.token)
        try await update(ada, .study, 5400, true)
        let sent = try await api.post("friend", ["action":"invite","code":deniz.profile.readableCode], token:ada.token)
        try assertPeer(sent, deniz, .sent, .away)
        let pending = try await api.post("view", token:deniz.token)
        try assertPeer(pending, ada, .received, .away)
        let accepted = try await api.post("friend", ["action":"accept","code":ada.profile.code], token:deniz.token)
        try assertPeer(accepted, ada, .friend, .study, 5400)
        guard let cursor = accepted.cursor else { throw Failure(step:"missing cursor") }
        async let change = api.post("view", ["cursor":cursor], token:deniz.token)
        try await Task.sleep(for:.milliseconds(120))
        try await update(ada, .rest, 5410)
        let paused = try await change
        try check(paused.cursor != cursor, "poll cursor")
        try assertPeer(paused, ada, .friend, .rest, 5410)
        try await update(ada, .away, 0)
        try assertPeer(try await api.post("view", token:deniz.token), ada, .friend, .away)
        try await expect("disabled", "presence", CommunityAPI.presence(.study, seconds:5411), ada.token)
        try await update(ada, .idle, 5410, true)
        try assertPeer(try await api.post("view", token:deniz.token), ada, .friend, .idle, 5410)
        print("✓ Invitation privacy, acceptance, long poll, studying, break, away and idle")

        var reset = try await verified(ada.profile.email, "reset")
        reset["password"] = replacement
        let resetResponse = try await api.post("reset", reset)
        try check(resetResponse.ok == true, "password reset")
        try await expect("session", "view", [:], ada.token)
        try assertPeer(try await api.post("view", token:deniz.token), ada, .friend, .away)
        try await expect("login", "login", ["email":ada.profile.email,"password":password])
        let login = try await api.post("login", ["email":ada.profile.email, "password":replacement])
        let renewed = try account(login)
        try check(renewed.profile == ada.profile && renewed.token != ada.token, "fresh session")
        try assertPeer(login, deniz, .friend, .away)
        let removed = try await api.post("friend", ["action":"remove","code":deniz.profile.code], token:renewed.token)
        try check(removed.validView && removed.friends == [], "friend removed")
        let otherView = try await api.post("view", token:deniz.token)
        try check(otherView.validView && otherView.friends == [], "removal propagated")
        for session in [renewed, deniz] {
            let reply = try await api.post("logout", token:session.token)
            try check(reply.ok == true, "logout")
            try await expect("session", "view", [:], session.token)
        }
        print("✓ Password reset, session invalidation, login, removal and logout")
    }
}
