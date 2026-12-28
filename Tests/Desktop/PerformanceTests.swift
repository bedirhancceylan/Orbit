import XCTest
@testable import Desk

/// In-process comparison on synthetic layouts. Time is diagnostic, correctness
/// gates are independent of the CPU speed and disk load on a particular Mac.
final class PerformanceTests:XCTestCase {
    @MainActor func testLayoutAndSearchWorkload() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:dir)}
        let file=LayoutFile(url:dir.appendingPathComponent("archive.json"))
        let desk=Desktop(file:file)
        var records=[Record]()
        for i in 0..<96 {
            let tile=Tile(PanelID.three.record())
            var tasks=StudyBoard()
            for j in 0..<3 {tasks.add("Task-\(j)",course:"COURSE-\(i)",now:Date(timeIntervalSince1970:1700000000))}
            tile.studyBoard=tasks
            records.append(tile.record)
            desk.track(tile,restoring:true)
        }
        try file.save(records)
        var archive=try XCTUnwrap(file.load())
        let start=ProcessInfo.processInfo.systemUptime
        for step in 1...14 {
            archive.items[0].label="revision-\(step)"
            try file.commit(archive)
        }
        let split=ProcessInfo.processInfo.systemUptime
        var found=0
        for i in 0..<80 {
            if desk.lookup("course-\(i)",group:.all).contains(.three) {found+=1}
        }
        let end=ProcessInfo.processInfo.systemUptime
        print(String(format:"WORKLOAD 96 cards, 14 writes %.2f ms, 80 searches %.2f ms",(split-start)*1000,(end-split)*1000))
        XCTAssertEqual(found,80)
        XCTAssertEqual(try file.read().first?.label,"revision-14")
        desk.items[0].studyBoard=StudyBoard()
        XCTAssertFalse(desk.lookup("course-0",group:.all).contains(.three))
    }
}
