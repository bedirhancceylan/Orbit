import XCTest
@testable import Desk

private actor OrbitFakeService {
    typealias Step = Result<OrbitNetwork.Reply,URLError>
    private var script:[Step]
    private(set) var requests:[OrbitNetwork.Request] = []
    private(set) var delays:[Double] = []
    init(_ script:[Step]) { self.script = script }
    func send(_ request:OrbitNetwork.Request) async throws -> OrbitNetwork.Reply {
        requests.append(request)
        guard !script.isEmpty else { throw URLError(.badServerResponse) }
        return try script.removeFirst().get()
    }
    func wait(_ duration:Double) { delays.append(duration) }
    nonisolated func network() -> OrbitNetwork {
        OrbitNetwork(send:{ try await self.send($0) },wait:{ await self.wait($0) })
    }
}

private actor OrbitNetworkGate {
    private var waiting = [CheckedContinuation<Void,Never>]()
    private var released = false
    private(set) var count = 0
    func block() async {
        count += 1
        if !released { await withCheckedContinuation { waiting.append($0) } }
    }
    func release() {
        released = true
        waiting.forEach { $0.resume() }
        waiting.removeAll()
    }
}

final class OrbitNetworkTests:XCTestCase {
    typealias Reply = OrbitNetwork.Reply
    typealias Request = OrbitNetwork.Request
    private var value:Reply { Reply(status:200,mime:"application/json; charset=utf-8",body:Data("[12]".utf8)) }
    private func request() throws -> Request {
        .init(url:try XCTUnwrap(URL(string:"https://example.invalid/a?q=1")),format:.json)
    }
    private func expect(_ error:OrbitNetworkError, _ network:OrbitNetwork, query:Request? = nil,
                        file:StaticString = #filePath,line:UInt = #line) async {
        do {
            _ = try await network.fetch(query ?? request())
            XCTFail("Expected a controlled failure",file:file,line:line)
        } catch let failure { XCTAssertEqual(failure as? OrbitNetworkError,error,file:file,line:line) }
    }
    func testRetryDateIsReadOnlyScopedAndExpires() async throws {
        final class Clock:@unchecked Sendable {
            private let lock=NSLock()
            private var offset=0.0
            var date:Date {lock.withLock{Date(timeIntervalSince1970:1700000000+offset)}}
            func advance(){lock.withLock{offset=900}}
        }
        let clock=Clock()
        let service=OrbitFakeService([.success(Reply(status:429,retryAfter:"900"))])
        let network=OrbitNetwork(send:{try await service.send($0)},wait:{await service.wait($0)},now:{clock.date})
        let query=try request()
        var other=query
        other.scope="separate"
        let before=await network.retryDate(for:query)
        XCTAssertNil(before)
        await expect(.limited,network,query:query)
        let until=await network.retryDate(for:query)
        XCTAssertEqual(until,clock.date+900)
        let unrelated=await network.retryDate(for:other)
        XCTAssertNil(unrelated)
        clock.advance()
        let expired=await network.retryDate(for:query)
        XCTAssertNil(expired)
        let requests=await service.requests
        XCTAssertEqual(requests,[query])
    }

    func testO21Backoff429And500ThenSuccess() async throws {
        let service = OrbitFakeService([.success(Reply(status:429,retryAfter:"1")), .success(Reply(status:500)), .success(value)])
        let loaded = try await service.network().fetch(request())
        let waits = await service.delays, requests = await service.requests
        XCTAssertEqual(loaded.body,value.body)
        XCTAssertEqual(waits,[1,1.5])
        XCTAssertEqual(requests.count,3)
        XCTAssertEqual(OrbitNetwork.delay("Thu, 01 Jan 1970 00:00:03 GMT",now:Date(timeIntervalSince1970:0)),3)
    }
    func testO21RateLimitLongRetryAfterDoesNotHoldTaskOrResend() async {
        let service = OrbitFakeService([.success(Reply(status:429,retryAfter:"900")), .success(value)])
        let network = service.network()
        await expect(.limited,network)
        await expect(.limited,network)
        let waits = await service.delays, requests = await service.requests
        XCTAssertTrue(waits.isEmpty)
        XCTAssertEqual(requests.count,1)
    }
    func testO21ServerAndTimeoutBoundedOfflineAndDenialImmediate() async {
        let cases:[(OrbitFakeService.Step,OrbitNetworkError,Int)] = [
            (.success(Reply(status:500)),.server(500),3),
            (.success(Reply(status:429)),.limited,3),
            (.failure(URLError(.timedOut)),.timeout,3),
            (.failure(URLError(.notConnectedToInternet)),.offline,1),
            (.success(Reply(status:403)),.denied,1),
            (.success(Reply(status:401)),.denied,1),
            (.success(Reply(status:204)),.empty,1),
            (.success(Reply(status:200,mime:"text/html",body:Data("<html>".utf8))),.malformed,1),
            (.success(Reply(status:200,mime:"application/json",body:Data(count:4_194_305))),.tooLarge,1)
        ]
        for (step,error,limit) in cases {
            let service = OrbitFakeService(Array(repeating:step,count:4))
            await expect(error,service.network())
            let waits = await service.delays, requests = await service.requests
            XCTAssertEqual(waits,limit == 1 ? [] : [0.5,1.5])
            XCTAssertEqual(requests.count,limit)
        }
    }
    func testO21IdenticalRequestsShareAndCancellationIsPerClient() async throws {
        let gate = OrbitNetworkGate(), value = value, key = try request()
        let network = OrbitNetwork(send:{ _ in await gate.block(); return value })
        let a = Task { try await network.fetch(key) }
        let b = Task { try await network.fetch(key) }
        for _ in 0..<5000 {
            if await network.clientCount == 2 { break }
            await Task.yield()
        }
        let clients = await network.clientCount
        XCTAssertEqual(clients,2)
        a.cancel()
        do { _ = try await a.value; XCTFail("Cancelled client received a value") }
        catch { XCTAssertTrue(error is CancellationError) }
        var other = key
        other.scope = "another user"
        let otherKey = other
        let otherClient = Task { try await network.fetch(otherKey) }
        await gate.release()
        let reply = try await b.value, otherReply = try await otherClient.value
        let hits = await gate.count
        XCTAssertEqual(hits,2)
        XCTAssertEqual(reply.body,otherReply.body)
    }
    func testO21OldTransportIgnoringCancellationCannotCompleteReplacementRequest() async throws {
        let old = OrbitNetworkGate(), current = OrbitNetworkGate(), key = try request()
        let network = OrbitNetwork(send:{ _ in
            if await old.count == 0 {
                await old.block()
                return Reply(status:200,mime:"application/json",body:Data("[1]".utf8))
            }
            await current.block()
            return Reply(status:200,mime:"application/json",body:Data("[2]".utf8))
        })
        let first = Task { try await network.fetch(key) }
        for _ in 0..<5000 { if await old.count == 1 { break }; await Task.yield() }
        first.cancel()
        _ = await first.result
        let second = Task { try await network.fetch(key) }
        for _ in 0..<5000 { if await current.count == 1 { break }; await Task.yield() }
        await old.release()
        await current.release()
        let result = try await second.value
        XCTAssertEqual(result.body,Data("[2]".utf8))
    }
    func testO21FeedAndForecastRejectBadMeasurementsAndWrongImage() async throws {
        let invalid = Data(#"{"current":{"time":"2026-04-23T13:00","european_aqi":true},"hourly":{"time":["2026-04-23T13:00"],"european_aqi":[20]}}"#.utf8)
        let service = OrbitFakeService([.success(.init(status:200,mime:"application/json",body:invalid))])
        let source = ForecastWebProvider(network:service.network())
        do { _ = try await source.read(.air,at:"1,2"); XCTFail("Boolean was treated as a measurement") }
        catch { XCTAssertTrue(error is SourceProblem || error is OrbitNetworkError) }
        XCTAssertThrowsError(try Feed.parse(.stocks,input:"AAPL",Data(#"{"chart":{"result":[{"meta":{"chartPreviousClose":20,"currency":"USD"},"indicators":{"quote":[{"close":[22,-1,24]}]}}]}}"#.utf8)))
        XCTAssertThrowsError(try Feed.parse(.currencies,input:"EUR",Data(#"<data><Cube time="2025-12-01"><Cube currency="USD" rate="NaN"/></Cube></data>"#.utf8)))
        XCTAssertThrowsError(try OrbitPayload.checkRadar(Data("<html/>".utf8)))
        XCTAssertThrowsError(try OrbitPayload.json(Data("<html/>".utf8)))
        XCTAssertThrowsError(try OrbitPayload.json(Data("[]".utf8)))
    }
    func testO21UptimeMeasuresHTTPFailureInsteadOfRetrying() async throws {
        let service = OrbitFakeService([.success(Reply(status:503))])
        let result = try await DevService.load(kind:.uptime,source:"https://example.invalid",network:service.network())
        let requests = await service.requests
        XCTAssertEqual(result.statusCode,503)
        XCTAssertEqual(requests.count,1)
        XCTAssertEqual(requests.first?.format,.status)
    }
}

private struct OrbitDelayedForecast:ForecastProviding {
    let gate: OrbitNetworkGate
    let fail:Bool
    func read(_ id:PanelID,at coordinates:String) async throws -> ForecastResult {
        if coordinates == "1,2" { await gate.block() }
        if fail { throw OrbitNetworkError.malformed }
        return .radar(.init(place:coordinates,captions:["Now"],frames:[]))
    }
}

extension OrbitNetworkTests {
    @MainActor func testO21LateForecastCannotOverwriteNewLocationOrEraseLastGoodData() async throws {
        let gate = OrbitNetworkGate()
        let session = ForecastSession()
        session.provider = OrbitDelayedForecast(gate:gate,fail:false)
        session.load(.radar,"1,2")
        let old = try XCTUnwrap(session.request)
        for _ in 0..<5000 { if await gate.count == 1 { break }; await Task.yield() }
        session.load(.radar,"3,4")
        await session.request?.value
        let stamp = try XCTUnwrap(session.updated)
        await gate.release()
        await old.value
        guard case .radar(let live) = session.value else { return XCTFail("No weather state") }
        XCTAssertEqual(live.place,"3,4")
        session.provider = OrbitDelayedForecast(gate:gate,fail:true)
        session.load(.radar,"3,4")
        await session.request?.value
        XCTAssertFalse(session.error.isEmpty)
        XCTAssertFalse(session.loading)
        XCTAssertEqual(session.updated,stamp)
        guard case .radar(let previous) = session.value else { return XCTFail("Lost same-location fallback") }
        XCTAssertEqual(previous.place,"3,4")
        session.load(.radar,"5,6")
        XCTAssertNil(session.value)
        XCTAssertNil(session.updated)
        await session.request?.value
        XCTAssertNil(session.value)
        XCTAssertFalse(session.error.isEmpty)
    }
}
