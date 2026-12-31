import Foundation

enum DevSourceError: LocalizedError {
    case invalidRepo, invalidURL, unreadable, tooLarge, status(Int)
    var errorDescription: String? {
        switch self {
        case .invalidRepo: return orbitText("Herkese açık bir sahip/depo adı gir.","Enter a public owner/repository.")
        case .invalidURL: return orbitText("Sorgu, giriş bilgisi veya # içermeyen bir HTTPS adresi gir.","Enter an HTTPS address without credentials, a query or #.")
        case .unreadable: return orbitText("Kaynağın biçimi desteklenmiyor.","Source format not supported.")
        case .tooLarge: return orbitText("Yanıt 4 MB sınırını aştı.","Response exceeds 4 MB.")
        case let .status(code): return "HTTP \(code) · "+orbitText("Adresi ve erişimi kontrol et.","Check the address and access.")
        }
    }
}

struct DevEntry: Equatable {
    var title: String
    var detail: String?
    var url: URL?
    var stableID: Int64?
    var number: Int?
    var author: String?
    var draft = false
    var publicationDate: Date?
    var caption: String? {
        guard let number else {
            return publicationDate.map{OrbitFormat.current.date($0,template:"d MMM y")}
        }
        let byline=author.flatMap{$0.isEmpty ? nil:" · @"+$0} ?? ""
        return "#\(number)"+byline+(draft ? orbitText(" · Taslak"," · Draft"):"")
    }
}

enum DevService {
    struct Repo: Decodable {
        let stargazers_count, forks_count: Int
        let default_branch: String
    }
    struct Issue: Decodable {
        struct Marker: Decodable {}
        struct User: Decodable { let login: String }
        let id: Int64?
        let number: Int
        let title: String
        let user: User?
        let pull_request: Marker?
        let draft: Bool?
    }
    struct Result {
        var repo: Repo?
        var metadataError: DevFailure?
        var listError: DevFailure?
        var feedTitle: String?
        var entries: [DevEntry] = []
        /// GitHub sent a whole page, so there can be more than was read.
        var pageFull = false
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
        try githubPage(data, repo: repo, pulls: pulls).entries
    }
    /// A page of issues also counts pull requests. Whether it was full is known
    /// only before they are taken out.
    static func githubPage(_ data: Data, repo: String, pulls: Bool) throws -> (entries: [DevEntry], full: Bool) {
        let repo = try repoName(repo)
        let decoded = try JSONDecoder().decode([Issue].self, from: data)
        guard decoded.allSatisfy({ $0.number > 0 && !$0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else { throw OrbitNetworkError.malformed }
        let entries: [DevEntry] = decoded.compactMap { item in
            guard pulls || item.pull_request == nil else { return nil }
            let page = pulls ? "pull" : "issues"
            let url = URL(string: "https://github.com/\(repo)/\(page)/\(item.number)")
            let author = item.user.map { " · @" + $0.login } ?? ""
            let draft = item.draft == true ? " · Taslak" : ""
            return DevEntry(title: item.title, detail: "#\(item.number)" + author + draft, url: url,
                            stableID: item.id, number: item.number, author: item.user?.login,draft: item.draft == true)
        }
        return (entries, decoded.count >= 30)
    }

    static func load(kind: Kind, source: String, network:OrbitNetwork = .shared) async throws -> Result {
        var result = Result()
        switch kind {
        case .github, .pulls:
            let repo = try repoName(source), pulls = kind == .pulls
            let base = "https://api.github.com/repos/" + repo
            // The summary and page can fail independently. Never turn an
            // unreadable page into an empty list or retry it for comparison.
            if !pulls {
                let request=OrbitNetwork.Request(url:try endpoint(base),format:.json)
                do {
                    let metadata = try await network.fetch(request).body
                    guard let info = try? JSONDecoder().decode(Repo.self, from: metadata), info.forks_count >= 0,
                          info.stargazers_count >= 0, !info.default_branch.isEmpty else { throw OrbitNetworkError.malformed }
                    result.repo = info
                } catch {
                    try Task.checkCancellation()
                    if error is CancellationError {throw error}
                    result.metadataError=await DevFailure.read(error,for:request,network:network)
                }
            }
            try Task.checkCancellation()
            let path = pulls ? "/pulls" : "/issues"
            let request=OrbitNetwork.Request(url:try endpoint(base+path),format:.json)
            do {
                let data=try await network.fetch(request).body
                guard let page=try? githubPage(data,repo:repo,pulls:pulls) else {throw OrbitNetworkError.malformed}
                result.entries=page.entries
                result.pageFull=page.full
            } catch {
                try Task.checkCancellation()
                if error is CancellationError {throw error}
                result.listError=await DevFailure.read(error,for:request,network:network)
            }
        case .news:
            let url = try endpoint(source)
            let page = try DevFeed.page(try await network.data(url,as:.xml),base:url)
            // A feed without headlines is an answer. Only a missing one is a failure.
            result.feedTitle=page.title
            result.entries=page.entries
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
    private var title = "", target = ""
    private var dates = [String: String]()
    /// The day of publication first. An entry can also say when it was changed.
    private static let days = ["pubdate", "published", "dc:date", "updated"]
    private var sourceTitle = ""
    private var rootKnown = false
    private let base: URL

    private init(_ url: URL) { base = url }

    static func entries(_ data: Data, base: URL) throws -> [DevEntry] {
        try page(data,base:base).entries
    }

    static func page(_ data: Data, base: URL) throws -> (title:String?,entries:[DevEntry]) {
        guard let text = String(data: data, encoding: .utf8), !text.contains("\0"),
              !text.contains("<!DOCTYPE"), !text.contains("<!ENTITY") else { throw DevSourceError.unreadable }
        let feed = DevFeed(base)
        let parser = XMLParser(data: data)
        parser.delegate = feed
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        guard parser.parse(), feed.rootKnown else { throw DevSourceError.unreadable }
        let title=feed.sourceTitle.trimmingCharacters(in:.whitespacesAndNewlines)
        return (title.isEmpty ? nil:String(title.prefix(120)),feed.entries)
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = elementName.lowercased()
        if stack.isEmpty { rootKnown = ["rss", "feed", "rdf:rdf"].contains(name) }
        stack.append(name)
        if itemDepth == 0 && ["item", "entry"].contains(name) {
            itemDepth = stack.count
            title = ""; target = ""; dates = [:]
        } else if itemDepth > 0 && stack.count == itemDepth + 1 && name == "link",
                  let href = attributeDict["href"], ["alternate", nil].contains(attributeDict["rel"]) {
            target = href
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if itemDepth==0,(stack==["rss","channel","title"] || stack==["feed","title"] || stack==["rdf:rdf","channel","title"]) {
            if sourceTitle.count<120 {sourceTitle+=String(string.prefix(120))}
            return
        }
        guard itemDepth > 0 && stack.count == itemDepth + 1 else { return }
        switch stack.last {
        case "title": title += string
        case "link": target += string
        case let name? where Self.days.contains(name): dates[name, default: ""] += string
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
        if !raw.isEmpty,raw.count<=2048,!raw.contains("\\"),!raw.contains(where: \.isWhitespace), let candidate = URL(string: raw, relativeTo: base)?.absoluteURL,
           candidate.scheme == "https", candidate.host?.isEmpty == false, candidate.user == nil, candidate.password == nil,
           (1...65535).contains(candidate.port ?? 443) {
            link = candidate
        }
        let written = Self.days.compactMap { dates[$0] }.filter { !$0.isEmpty }
        entries.append(.init(title: String(title.prefix(400)), detail: written.first.map { String($0.prefix(64)) }, url: link,
                             publicationDate:written.lazy.compactMap(Self.published).first))
    }

    private static func published(_ raw:String)->Date? {
        let value=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty,value.count<=64 else{return nil}
        if let date=ISO8601DateFormatter().date(from:value) {return date}
        let reader=DateFormatter()
        reader.locale=Locale(identifier:"en_US_POSIX")
        reader.timeZone = .gmt
        // Two letters read a year of two and of four digits.
        for pattern in ["EEE, d MMM yy HH:mm:ss Z","d MMM yy HH:mm:ss Z","EEE, d MMM yy HH:mm Z","d MMM yy HH:mm Z","yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX"] {
            reader.dateFormat=pattern
            if let date=reader.date(from:value) {return date}
        }
        return nil
    }
}
