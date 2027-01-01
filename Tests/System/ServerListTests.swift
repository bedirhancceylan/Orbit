import XCTest
@testable import Desk

final class ServerListTests: XCTestCase {
    private func row(_ port: Int, _ program: String = "node", _ address: String = "127.0.0.1", pid: Int = 1) -> SystemReadings.Listener {
        .init(pid: pid, program: program, port: port, address: address)
    }

    func testOneServerForEveryPortAndProgram() throws {
        let list = LocalServer.merge([row(8080, "Python", pid: 9), row(3000, "node", "[::1]"), row(3000), row(3000, pid: 2), row(3000, "Other")])
        XCTAssertEqual(list.map(\.port), [3000, 3000, 8080])
        XCTAssertEqual(list.map(\.program), ["Other", "node", "Python"])
        XCTAssertEqual(list[1].addresses, ["127.0.0.1", "[::1]"])
        XCTAssertEqual(list[1].processes, [1, 2])
        XCTAssertEqual(list[1].url?.absoluteString, "http://127.0.0.1:3000/")
        XCTAssertEqual(Set(list.map(\.id)).count, 3)
        XCTAssertEqual(LocalServer.name("Test\\x20Server"), "Test Server")
    }

    func testReachIsOpenAsSoonAsOneAddressIs() {
        for (address, near) in [("127.0.0.1", true), ("127.0.0.53", true), ("[::1]", true), ("localhost", true), ("*", false), ("192.0.2.7", false)] {
            XCTAssertEqual(LocalServer.near(address), near, address)
        }
        XCTAssertEqual(LocalServer.merge([row(3000), row(3000, "node", "*")]).map(\.shared), [true])
        XCTAssertEqual(LocalServer.merge([row(3000), row(3000, "node", "[::1]")]).map(\.shared), [false])
    }

    func testOnlyPagesOpenInTheBrowser() {
        for port in [3306, 5432, 6379, 9229, 27017] { XCTAssertEqual(LocalServer.merge([row(port)]).map(\.browsable), [false], "\(port)") }
        XCTAssertEqual(LocalServer.merge([row(3000), row(8080, "node", "192.0.2.7"), row(8443)]).map(\.browsable), [true, false, true])
    }

    func testDevelopmentLeavesOutTheSystem() {
        let kept = [80, 443, 3000, 3999, 4200, 5000, 5173, 5432, 8080, 8888, 9229, 27017], left = [22, 2999, 5001, 7000, 9999, 51234]
        XCTAssertTrue(LocalServer.merge(kept.map { row($0) }).allSatisfy(\.development))
        XCTAssertFalse(LocalServer.merge(left.map { row($0) }).contains(where: \.development))
        for name in ["ControlCe", "rapportd", "sharingd", "identitys"] { XCTAssertEqual(LocalServer.merge([row(5000, name)]).map(\.development), [false], name) }
    }

    func testOneFailedReadingKeepsTheList() {
        var reading = ServerReading()
        XCTAssertEqual(reading.state, .waiting)
        reading.take(nil)
        XCTAssertEqual(reading.state, .failed)
        reading.take([row(3000)])
        reading.take(nil)
        XCTAssertEqual(reading.state, .known)
        XCTAssertEqual(reading.servers.count, 1)
        reading.take(nil)
        XCTAssertEqual(reading.state, .failed)
        XCTAssertTrue(reading.servers.isEmpty)
        // Nothing found is an answer.
        reading.take([])
        XCTAssertEqual(reading.state, .known)
    }

    func testAPortOpensOnlyForTheProgramOnTheCard() {
        let node = LocalServer.merge([row(3000)])[0]
        XCTAssertTrue(ServerReading.holds(node, in: [row(3000, "node", "*", pid: 7), row(8080, "Python")]))
        XCTAssertFalse(ServerReading.holds(node, in: [row(3000, "Python")]))
        XCTAssertFalse(ServerReading.holds(node, in: []))
        XCTAssertTrue(ServerReading.holds(node, in: nil))
    }

    func testAnEmptyAnswerNeedsItsOwnExitCode() {
        XCTAssertNil(SystemReadings.command("/usr/bin/false", []))
        XCTAssertEqual(SystemReadings.command("/usr/bin/false", [], emptyStatus: 1), "")
        XCTAssertNil(SystemReadings.command("/usr/bin/false", [], emptyStatus: 2))
    }

    func testWordsInBothLanguages() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        let server = LocalServer.merge([row(3000, "Node", pid: 501)])[0]
        XCTAssertEqual(server.detail, "Node · 127.0.0.1:3000 · PID 501")
        OrbitLanguage.english = false
        XCTAssertEqual(server.spoken, "Bağlantı noktası 3000, Node, yalnız bu Mac, tarayıcıda açılır")
        OrbitLanguage.english = true
        XCTAssertEqual(server.spoken, "Port 3000, Node, only this Mac, opens in browser")
        XCTAssertEqual(LocalServer.merge(CardSamples.listeners).map(\.port), [3000, 5432, 8080])
    }
}
