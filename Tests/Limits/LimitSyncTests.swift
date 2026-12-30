import Foundation
import XCTest
@testable import Desk

/// No real process, credential store, browser, personal settings or provider.
/// All times, percentages and stdio packets in these tests are fixtures.
final class LimitSyncTests:XCTestCase {
    private typealias Object=LimitsRPC.Object
    private let start=Date(timeIntervalSince1970:2_000_000_000)
    private func period(_ duration:Int,_ used:Int,_ reset:Int)->Object {
        ["windowDurationMins":duration,"usedPercent":used,"resetsAt":2_000_000_000+reset]
    }
    private var both:Object {
        ["rateLimits":["limitId":"codex","primary":period(300,21,1800),"secondary":period(10080,58,3600)]]
    }
    private func weekly(_ used:Int,reset:Int=3600)->Object {
        ["rateLimits":["limitId":"codex","primary":period(10080,used,reset)]]
    }

    func testPartialWeeklyUpdateWinsOverPendingReadWithoutRefreshingOtherWindow() throws {
        var state=LimitSync()
        let original=state.response(try .parse(both,now:start))
        XCTAssertEqual(original.windows.map(\.remaining),[79,42])
        guard case .updated(let pushed)=state.notification(weekly(61),duringRead:true,now:start+5)
        else{return XCTFail("Missing update")}
        XCTAssertEqual(pushed.windows.map(\.remaining),[79,39])
        XCTAssertEqual(pushed.presentation(at:start+900).map(\.remaining),[nil,39])
        let latest=state.response(try .parse(both,now:start+6))
        XCTAssertEqual(latest.windows.map(\.remaining),[79,39])
        XCTAssertEqual(latest.windows[1].measuredAt,start+5)
        XCTAssertTrue(latest.presentation(at:start+906).allSatisfy{$0.remaining==nil})
        guard case .updated(let renewed)=state.notification(weekly(2,reset:8000),duringRead:false,now:start+3601)
        else{return XCTFail("New period cannot increase")}
        XCTAssertEqual(renewed.windows[1].remaining,98)
        guard case .unchanged=state.notification(weekly(61),duringRead:false,now:start+3602)
        else{return XCTFail("Past reset restored")}
        XCTAssertEqual(state.latest,renewed)
    }

    func testUnknownAndIncompletePayloadsNeverSupplyPercentages() throws {
        var state=LimitSync()
        let before=state.response(try .parse(both,now:start))
        guard case .unchanged=state.notification(["rateLimits":["limitId":"other","primary":period(10080,0,3600)]],duringRead:false,now:start+1) else{return XCTFail()}
        guard case .unchanged=state.notification(["rateLimitsByLimitId":["other":[:]]],duringRead:false,now:start+1) else{return XCTFail()}
        for bad:Object in [[:],["rateLimits":["limitId":"codex","primary":["usedPercent":true]]],
                           ["rateLimits":["limitId":"codex","primary":["usedPercent":4,"windowDurationMins":300]]]] {
            guard case .verify=state.notification(bad,duringRead:false,now:start+2) else{return XCTFail()}
        }
        XCTAssertEqual(state.latest,before)
        XCTAssertEqual(LimitSync.retryDelay(["data":["retryAfterMs":12000]]),12)
        XCTAssertEqual(LimitSync.retryDelay(["retry_after":"70"]),70)
        XCTAssertNil(LimitSync.retryDelay(["retryAfter":"nan"]))
        XCTAssertEqual(LimitFailure.classify(["code":401],fallback:.service),.signedOut)
    }

    @MainActor func testStdioPushBeforeFirstReadThenSignOut() async throws {
        let packets:[Object]=[["id":0,"result":Object()],["id":1,"result":["account":["type":"chatgpt"]]],
            ["method":"account/rateLimits/updated","params":weekly(61)],["id":2,"result":both],
            ["method":"account/updated","params":["authMode":NSNull()]]]
        let data=try packets.reduce(into:Data()) {data,packet in data.append(try JSONSerialization.data(withJSONObject:packet));data.append(10)}
        var results=[[Double]]()
        let stream=LimitStream { event in
            if case .reading(let data,_)=event {results.append(data.windows.map(\.remaining))}
        }
        let error:LimitFailure?=try await Task.detached {
            let input=Pipe(),output=Pipe()
            try input.fileHandleForWriting.write(contentsOf:data)
            var rpc=LimitsRPC(.refresh)
            do {
                try LimitTransport.exchange(rpc:&rpc,reader:input.fileHandleForReading,writer:output.fileHandleForWriting,
                                            open:{_ in false},timeout:1,stream:stream)
                return nil
            } catch {return error as? LimitFailure}
        }.value
        XCTAssertEqual(error,.signedOut)
        XCTAssertEqual(results,[[39],[79,39]])
    }

    private final class Fixture: @unchecked Sendable {
        let lock=NSLock()
        var launches=0
        var stream:LimitStream?
        func attach(_ value:LimitStream?)->Int {
            lock.withLock {launches+=1;stream=value;return launches}
        }
        var count:Int {lock.withLock{launches}}
        var channel:LimitStream? {lock.withLock{stream}}
    }

    @MainActor private func until(_ condition:()->Bool) async throws {
        for _ in 0..<400 {
            if condition(){return}
            try await Task.sleep(for:.milliseconds(5))
        }
        XCTFail("Timed out waiting for local fixture")
    }

    @MainActor func testThreeVisibleCardsShareOneStreamAndSuspendOnLastHide() async throws {
        let suite="Orbit.LimitSync."+UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        defaults.set(true,forKey:"Orbit.CodexLimits.connected")
        let fake=Fixture()
        var clock=start
        let original=LimitReading(windows:[.init(minutes:10080,remaining:42,reset:start+63)],date:start)
        let session=LimitSession(defaults:defaults,streaming:true,clock:{clock}) {action,_,stream in
            if action == .logout {return .init()}
            _=fake.attach(stream)
            stream?.publish(.reading(original,reply:true))
            while !Task.isCancelled {Thread.sleep(forTimeInterval:0.005)}
            return .init(failure:.timeout)
        }
        let cards=[UUID(),UUID(),UUID()]
        defer {cards.forEach{session.setVisible($0,false)}}
        cards.forEach{session.setVisible($0,true)}
        try await until{!session.busy}
        let channel=try XCTUnwrap(fake.channel)
        for i in 1...10 {
            clock=start+Double(i)
            session.refreshIfDue()
            let row=try XCTUnwrap(session.reading?.presentation(at:clock).first)
            XCTAssertEqual(row.remaining,42)
            XCTAssertEqual(row.reset?.timeIntervalSince(clock),Double(63-i))
            XCTAssertEqual(session.reading?.date,start)
            XCTAssertFalse(channel.takeRequest())
        }
        clock=start+60
        session.refreshIfDue()
        session.perform(.refresh)
        session.perform(.refresh)
        channel.publish(.reading(original,reply:false))
        XCTAssertTrue(session.busy)
        session.perform(.refresh)
        XCTAssertTrue(channel.takeRequest())
        XCTAssertFalse(channel.takeRequest())
        let fresh=LimitReading(windows:[.init(minutes:10080,remaining:39,reset:start+63)],date:clock)
        channel.publish(.reading(fresh,reply:true))
        XCTAssertEqual(session.reading?.windows.first?.remaining,39)
        clock=start+63
        session.refreshIfDue()
        XCTAssertTrue(channel.takeRequest())
        channel.publish(.reading(fresh,reply:true))
        session.refreshIfDue()
        XCTAssertFalse(channel.takeRequest())
        XCTAssertTrue(try XCTUnwrap(session.reading?.presentation(at:clock).first).refreshing)
        session.setVisible(cards[0],false)
        session.setVisible(cards[1],false)
        XCTAssertTrue(session.refreshScheduled)
        XCTAssertEqual(fake.count,1)
        session.setVisible(cards[2],false)
        XCTAssertFalse(session.refreshScheduled)
        channel.publish(.reading(original,reply:true))
        XCTAssertEqual(session.reading,fresh)
        session.setVisible(cards[0],true)
        try await until{fake.count==2 && !session.busy}
        session.suspend()
        session.resume()
        try await until{fake.count==3 && !session.busy}
        let replaced=try XCTUnwrap(fake.channel)
        replaced.publish(.accountChanged)
        XCTAssertNil(session.reading)
        replaced.publish(.reading(fresh,reply:false))
        XCTAssertNil(session.reading)
        try await until{fake.count==4 && !session.busy}
        let beforeLogout=try XCTUnwrap(fake.channel)
        session.perform(.logout)
        beforeLogout.publish(.reading(fresh,reply:true))
        XCTAssertNil(session.reading)
        try await until{!session.busy}
        XCTAssertFalse(session.connected)
    }

    @MainActor func testBackoffAndRetryAfterBlockManualRefreshAndLateResults() async throws {
        let suite="Orbit.LimitRetry."+UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer {defaults.removePersistentDomain(forName:suite)}
        defaults.set(true,forKey:"Orbit.CodexLimits.connected")
        let fake=Fixture()
        var clock=start
        let session=LimitSession(defaults:defaults,streaming:true,clock:{clock}) {_,_,channel in
            let attempt=fake.attach(channel)
            return .init(authenticated:true,failure:attempt==3 ? .signedOut:.service,retryDelay:attempt==1 ? 25:nil)
        }
        let id=UUID()
        session.setVisible(id,true)
        defer {session.setVisible(id,false)}
        try await until{!session.busy}
        XCTAssertEqual(session.retryAt,start+25)
        clock=start+24
        session.perform(.refresh)
        session.resume()
        XCTAssertTrue(session.retryBlocked)
        XCTAssertEqual(fake.count,1)
        clock=start+25
        session.refreshIfDue()
        try await until{!session.busy}
        XCTAssertEqual(session.retryAt,start+35)
        XCTAssertEqual(fake.count,2)
        clock=start+35
        session.refreshIfDue()
        try await until{!session.busy}
        XCTAssertFalse(session.connected)
        XCTAssertNil(session.retryAt)
        XCTAssertFalse(session.refreshScheduled)
    }
}
