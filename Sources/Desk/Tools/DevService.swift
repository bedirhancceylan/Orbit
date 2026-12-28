import Foundation

enum DevSourceError: LocalizedError {
    case invalidRepo, invalidURL, unreadable, tooLarge, status(Int)
    var errorDescription: String? {
        switch self {
        case .invalidRepo: return "Herkese açık bir sahip/depo adı gir."
        case .invalidURL: return "Sorgu, kimlik bilgisi veya # bölümü içermeyen bir HTTPS adresi gir."
        case .unreadable: return "Kaynağın biçimi desteklenmiyor."
        case .tooLarge: return "Yanıt 4 MB sınırını aştı."
        case let .status(code): return "HTTP \(code) · Adresi ve erişim sınırını kontrol et."
        }
    }
}

struct DevEntry: Equatable {
    var title: String
    var detail: String?
    var url: URL?
}

enum DevService {
    struct Repo: Decodable {
        let stargazers_count, forks_count: Int
        let default_branch: String
    }
    struct Issue: Decodable {
        struct Marker: Decodable {}
        struct User: Decodable { let login: String }
        let number: Int
        let title: String
        let user: User?
        let pull_request: Marker?
        let draft: Bool?
    }
    struct Result {
        var repo: Repo?
        var entries: [DevEntry] = []
        var statusCode: Int?
        var latency: Int?
    }

    static func repoName(_ text: String) throws -> String {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...39).contains(parts[0].count), (1...100).contains(parts[1].count),
              parts[0].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }),
              ![".", ".."].contains(parts[1]),
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) })
        else { throw DevSourceError.invalidRepo }
        return text
    }

    static func endpoint(_ text: String) throws -> URL {
        guard text.count <= 2048, !text.contains("\\"), !text.contains(where: \.isWhitespace),
              let url = URL(string: text, encodingInvalidCharacters: false), url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, (1...65535).contains(url.port ?? 443)
        else { throw DevSourceError.invalidURL }
        // WebKit inserts "/" for an origin supplied without a path. Normalize
        // once so the first load is not mistaken for a blocked redirect.
        return url.path.isEmpty ? url.appendingPathComponent("", isDirectory: true) : url
    }

    static func githubEntries(_ data: Data, repo: String, pulls: Bool) throws -> [DevEntry] {
        let repo = try repoName(repo)
        let decoded = try JSONDecoder().decode([Issue].self, from: data)
        guard decoded.allSatisfy({ $0.number > 0 && !$0.title.isEmpty }) else { throw OrbitNetworkError.malformed }
        return decoded.compactMap { item in
            guard pulls || item.pull_request == nil else { return nil }
            let page = pulls ? "pull" : "issues"
            let url = URL(string: "https://github.com/\(repo)/\(page)/\(item.number)")
            let author = item.user.map { " · @" + $0.login } ?? ""
            let draft = item.draft == true ? " · Taslak" : ""
            return DevEntry(title: item.title, detail: "#\(item.number)" + author + draft, url: url)
        }
    }

    static func load(kind: Kind, source: String, network:OrbitNetwork = .shared) async throws -> Result {
        var result = Result()
        switch kind {
        case .github, .pulls:
            let repo = try repoName(source), pulls = kind == .pulls
            let base = "https://api.github.com/repos/" + repo
            if !pulls {
                let metadata = try await network.data(endpoint(base),as:.json)
                guard let info = try? JSONDecoder().decode(Repo.self, from: metadata), info.forks_count >= 0,
                      info.stargazers_count >= 0, !info.default_branch.isEmpty else { throw OrbitNetworkError.malformed }
                result.repo = info
            }
            let path = pulls ? "/pulls" : "/issues"
            let data = try await network.data(endpoint(base + path),as:.json)
            guard let entries = try? githubEntries(data,repo:repo,pulls:pulls) else { throw OrbitNetworkError.malformed }
            result.entries = entries
        case .news:
            let url = try endpoint(source)
            result.entries = try DevFeed.entries(try await network.data(url,as:.xml),base:url)
            guard !result.entries.isEmpty else { throw OrbitNetworkError.empty }
        case .uptime:
            let request = OrbitNetwork.Request(url:try endpoint(source),format:.status)
            let start = ProcessInfo.processInfo.systemUptime
            let response = try await network.fetch(request)
            result.latency = max(0, Int((ProcessInfo.processInfo.systemUptime - start) * 1000))
            result.statusCode = response.status
        default: throw DevSourceError.unreadable
        }
        return result
    }
}

final class DevFeed: NSObject, XMLParserDelegate {
    private var entries: [DevEntry] = []
    private var stack: [String] = []
    private var itemDepth = 0
    private var title = "", target = "", date = ""
    private var rootKnown = false
    private let base: URL

    private init(_ url: URL) { base = url }

    static func entries(_ data: Data, base: URL) throws -> [DevEntry] {
        guard let text = String(data: data, encoding: .utf8), !text.contains("\0"),
              !text.contains("<!DOCTYPE"), !text.contains("<!ENTITY") else { throw DevSourceError.unreadable }
        let feed = DevFeed(base)
        let parser = XMLParser(data: data)
        parser.delegate = feed
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        guard parser.parse(), feed.rootKnown else { throw DevSourceError.unreadable }
        return feed.entries
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        if stack.isEmpty { rootKnown = ["rss", "feed", "rdf:rdf"].contains(name) }
        stack.append(name)
        if itemDepth == 0 && ["item", "entry"].contains(name) {
            itemDepth = stack.count
            title = ""; target = ""; date = ""
        } else if itemDepth > 0 && stack.count == itemDepth + 1 && name == "link",
                  let href = attributeDict["href"], ["alternate", nil].contains(attributeDict["rel"]) {
            target = href
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard itemDepth > 0 && stack.count == itemDepth + 1 else { return }
        switch stack.last {
        case "title": title += string
        case "link": target += string
        case "pubdate", "updated", "dc:date": date += string
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        self.parser(parser, foundCharacters: String(decoding: CDATABlock, as: UTF8.self))
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        defer { if !stack.isEmpty { stack.removeLast() } }
        guard stack.count == itemDepth, itemDepth > 0 else { return }
        itemDepth = 0
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard entries.count < 40, !title.isEmpty else { return }
        let raw = target.trimmingCharacters(in: .whitespacesAndNewlines)
        var link: URL?
        if !raw.isEmpty, let candidate = URL(string: raw, relativeTo: base)?.absoluteURL,
           candidate.scheme == "https", candidate.host != nil, candidate.user == nil, candidate.password == nil {
            link = candidate
        }
        entries.append(.init(title: String(title.prefix(400)), detail: date.isEmpty ? nil : String(date.prefix(64)), url: link))
    }
}
