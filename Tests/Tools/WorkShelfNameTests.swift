import XCTest
@testable import Desk

final class WorkShelfNameTests:XCTestCase {
    func testOnlyMatchingDisplayedNamesNeedParentFolder() {
        let paths=["/A/Rapor.pdf","/B/Rapor.pdf","/C/Rapor.pdf","/A/rapor.pdf","/A/Rapor.csv",
                   "/A/Masa.app","/B/Masa.app","/A/Café.txt","/B/Cafe\u{301}.txt"]
        let entries=paths.map {WorkFileIndex.Entry(path:$0)}
        XCTAssertEqual(WorkFileIndex.repeatedNames(in:entries),["Rapor.pdf","Masa.app","Café.txt"])
        XCTAssertEqual(entries.map(\.path),paths)
        XCTAssertTrue(WorkFileIndex.repeatedNames(in:[]).isEmpty)
        XCTAssertTrue(WorkFileIndex.repeatedNames(in:[entries[0]]).isEmpty)
        XCTAssertTrue(WorkFileIndex.repeatedNames(in:[entries[0],entries[3],entries[4]]).isEmpty)
    }

    func testRefreshRemovesTheOldDuplicateMarker() {
        var entries=(0..<160).map{WorkFileIndex.Entry(path:"/Fixture/\($0)/file-\($0).txt")}
        let suffix=WorkFileIndex.Entry(path:"/Folder/100/file-0.txt")
        entries.append(suffix)
        XCTAssertEqual(WorkFileIndex.repeatedNames(in:entries),["file-0.txt"])
        entries.removeFirst()
        XCTAssertTrue(WorkFileIndex.repeatedNames(in:entries).isEmpty)
    }
}
