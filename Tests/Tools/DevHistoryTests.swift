import XCTest
@testable import Desk

private actor DevTransportFixture {
    var requested:[String]=[]
    var replies:[String:OrbitNetwork.Reply]
    init(_ replies:[String:OrbitNetwork.Reply]) {self.replies=replies}
    func send(_ request:OrbitNetwork.Request) async throws -> OrbitNetwork.Reply {
        requested.append(request.url.path)
        return replies[request.url.path] ?? .init(status:404)
    }
}

final class DevHistoryTests:XCTestCase {
    private let stamp=Date(timeIntervalSince1970:1_800_000_000)
    private func data(_ text:String)->OrbitNetwork.Reply {
        .init(status:200,mime:"application/json",body:Data(text.utf8))
    }
    private func page(_ ids:[Int64])->DevService.Result {
        var result=DevService.Result()
        result.entries=ids.map{DevEntry(title:"Title \($0)",stableID:$0)}
        return result
    }
    func testPartialPagesKeepLastCompleteBaseline() {
        var history=DevFirstPage()
        history.observe(page([1,2]))
        XCTAssertFalse(history.compared)
        history.observe(page([2,3]))
        XCTAssertEqual(history.added,[3])
        history.observe(page([3,2]))
        XCTAssertEqual(history.added,[])
        var response=page([4])
        response.metadataError = .init(cause:.limited)
        history.observe(response)
        XCTAssertEqual(history.previous,[2,3])
        history.observe(page([4,4]))
        XCTAssertEqual(history.previous,[2,3])
        var missing=page([5])
        missing.entries[0].stableID=nil
        history.observe(missing)
        XCTAssertEqual(history.previous,[2,3])
        history.observe(page([2,4]))
        XCTAssertEqual(history.added,[4])
    }
    func testRepositoryHasTwoIndependentResponsesAndNoComparisonRequest() async throws {
        let base="/repos/demo/sample"
        let fixture=DevTransportFixture([
            base:data(#"{"stargazers_count":15,"forks_count":2,"default_branch":"main"}"#),
            base+"/issues":.init(status:429,retryAfter:"120")
        ])
        let now=stamp
        let network=OrbitNetwork(send:{try await fixture.send($0)},now:{now})
        let result=try await DevService.load(kind:.github,source:"demo/sample",network:network)
        XCTAssertEqual(result.repo?.stargazers_count,15)
        XCTAssertEqual(result.listError?.cause,.limited)
        XCTAssertEqual(result.listError?.retry,stamp+120)
        let paths=await fixture.requested
        XCTAssertEqual(paths,[base,base+"/issues"])
        let issueList=(1...10).map {n in
            let pull=n>7 ? ",\"pull_request\":{}":""
            return "{\"title\":\"Item \(n)\",\"number\":\(n),\"id\":\(n*10)\(pull)}"
        }.joined(separator:",")
        let partial=DevTransportFixture([base+"/issues":data("["+issueList+"]")])
        let missing=try await DevService.load(kind:.github,source:"demo/sample",
                                              network:OrbitNetwork(send:{try await partial.send($0)}))
        XCTAssertEqual(missing.metadataError?.cause,.empty)
        XCTAssertNil(missing.listError)
        XCTAssertEqual(missing.entries.count,7)
        XCTAssertEqual(missing.entries.last?.stableID,70)
        let pulls=DevTransportFixture([base+"/pulls":data("[]")])
        let clean=try await DevService.load(kind:.pulls,source:"demo/sample",
                                            network:OrbitNetwork(send:{try await pulls.send($0)}))
        XCTAssertTrue(clean.entries.isEmpty)
        XCTAssertNil(clean.listError)
        let calls=await pulls.requested
        XCTAssertEqual(calls,[base+"/pulls"])
    }
    func testLateResultsIgnoredAfterSourceChangeAndClose() throws {
        var session=DevSession()
        XCTAssertNil(session.id)
        session.start("demo/first")
        let first=try XCTUnwrap(session.id)
        session.start("demo/second")
        let next=try XCTUnwrap(session.id)
        session.finish(first,kind:.pulls,response:page([1]),error:nil,date:stamp,period:1)
        XCTAssertNil(session.result)
        XCTAssertTrue(session.busy)
        session.finish(next,kind:.pulls,response:page([3]),error:nil,date:stamp,period:1)
        XCTAssertEqual(session.comparison.previous,[3])
        session.refresh()
        let fresh=try XCTUnwrap(session.id)
        session.finish(fresh,kind:.pulls,response:page([3,4]),error:nil,date:stamp,period:1)
        XCTAssertEqual(session.comparison.added,[4])
        session.stop()
        session.finish(fresh,kind:.pulls,response:page([5]),error:nil,date:stamp,period:1)
        XCTAssertNil(session.id)
        XCTAssertNil(session.comparison.previous)
        XCTAssertNil(session.result)
    }
    func testAFailedRefreshKeepsWhatIsKnown() throws {
        var session=DevSession()
        session.start("demo/sample")
        session.finish(try XCTUnwrap(session.id),kind:.github,response:page([1,2]),error:nil,date:stamp,period:1)
        session.refresh()
        session.finish(try XCTUnwrap(session.id),kind:.github,response:nil,error:.init(cause:.offline),date:stamp+60,period:1)
        XCTAssertEqual(session.result?.entries.count,2)
        XCTAssertEqual(session.updated,stamp)
        XCTAssertEqual(session.failure?.cause,.offline)
        XCTAssertFalse(session.busy)
        // Only the list failed: the old rows stay and so does their time.
        var partial=DevService.Result()
        partial.listError = .init(cause:.limited)
        session.refresh()
        XCTAssertNil(session.failure)
        session.finish(try XCTUnwrap(session.id),kind:.github,response:partial,error:nil,date:stamp+120,period:1)
        XCTAssertEqual(session.result?.entries.count,2)
        XCTAssertEqual(session.result?.listError?.cause,.limited)
        XCTAssertEqual(session.updated,stamp)
    }
    func testWebsiteHistoryGapsTimeoutAndStop() throws {
        var session=DevSession()
        session.start("https://example.test/")
        let token=try XCTUnwrap(session.id)
        for (index,code) in [200,503,nil,405].enumerated() {
            var page=DevService.Result()
            page.statusCode=code
            session.finish(token,kind:.uptime,response:code==nil ? nil:page,
                           error:code==nil ? .init(cause:.timeout):nil,
                           date:stamp+Double(index*60),period:1)
            XCTAssertEqual(session.history.latest?.code,code)
            if code==nil {
                XCTAssertEqual(session.history.latest?.failure,.timeout)
                XCTAssertEqual(session.history.lastResponse?.code,503)
                XCTAssertEqual(session.history.lastResponse?.date,stamp+60)
            }
        }
        var response=DevService.Result()
        response.statusCode=200
        session.finish(token,kind:.uptime,response:response,error:nil,date:stamp+360,period:1)
        XCTAssertEqual(session.history.samples.count,24)
        XCTAssertEqual(session.history.samples[20]?.code,405)
        XCTAssertNil(session.history.samples[21])
        XCTAssertNil(session.history.samples[22])
        XCTAssertEqual(session.history.latest?.code,200)
        session.stop()
        session.finish(token,kind:.uptime,response:response,error:nil,date:stamp+420,period:1)
        XCTAssertNil(session.id)
        XCTAssertNil(session.history.latest)
    }
    func testFeedTitleFortyEntryLimitAndBadLinks() throws {
        let base=try XCTUnwrap(URL(string:"https://example.test/rss"))
        let entries=(1...41).map{"<item><title>Item \($0)</title><link>http://example.test/\($0)</link></item>"}.joined()
        let payload="<rss><channel><title>Bulletin</title>"+entries+"</channel></rss>"
        let page=try DevFeed.page(Data(payload.utf8),base:base)
        XCTAssertEqual(page.title,"Bulletin")
        XCTAssertEqual(page.entries.count,40)
        XCTAssertTrue(page.entries.allSatisfy{$0.url==nil})
        XCTAssertThrowsError(try DevFeed.page(Data("<rss><item>".utf8),base:base))
    }
}
