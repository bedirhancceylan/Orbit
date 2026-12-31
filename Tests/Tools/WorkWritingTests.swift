import XCTest
@testable import Desk

final class WorkWritingTests:XCTestCase {
    @MainActor func testPreserveNotesBetweenTabs() {
        let tile=Tile(Record(kind:.note),preview:true)
        tile.workItems=["İlk\nÇiçek\n","Şubat"]
        var next=tile.workItems
        next[1]="Şubat\nÖğle"
        tile.workItems=next
        XCTAssertEqual(tile.workItems,["İlk\nÇiçek\n","Şubat\nÖğle"])
    }
    func testManualQuoteDoesNotMoveAcrossMidnightOrTranslatePersonalText() {
        let input="Bir cümle.\n\n Another sentence."
        XCTAssertEqual(WorkQuotePage.values(input,english:false),WorkQuotePage.values(input,english:true))
        XCTAssertNotEqual(WorkQuotePage.values("",english:false),WorkQuotePage.values("",english:true))
        let midnight=Date(timeIntervalSince1970:1_800_000_000)
        for day in 0..<7 {
            let now=midnight+Double(day)*86400
            XCTAssertEqual(WorkQuotePage.index(period:"Elle",offset:1,count:2,now:now),1)
            XCTAssertEqual(WorkQuotePage.index(period:"Elle",offset:Int.max,count:2,now:now),1)
        }
    }

    // MARK: Note

    func testAShortFirstLineIsTheHeadline() {
        func text(_ count: Int) -> String { String(repeating: "ş", count: count) }
        XCTAssertEqual(WorkNotePage.headline(in: ""), 0)
        XCTAssertEqual(WorkNotePage.headline(in: text(1)), 1)
        XCTAssertEqual(WorkNotePage.headline(in: text(60) + "\nGövde"), 61, "The break belongs to the headline")
        XCTAssertEqual(WorkNotePage.headline(in: text(61) + "\nGövde"), 0, "A long first line is running text")
        XCTAssertEqual(WorkNotePage.headline(in: "\nGövde"), 0)
        XCTAssertEqual(WorkNotePage.headline(in: "İlk\r\nGövde"), 5)
        // Lengths are those of the text view. One family is one letter and eight units.
        XCTAssertEqual(WorkNotePage.headline(in: "👩‍👩‍👧 gün"), 12)
        XCTAssertEqual(WorkNotePage.headline(in: String(repeating: "👩‍👩‍👧", count: 60)), 480)
    }
    func testTheNextLetterKnowsItsPlace() {
        XCTAssertTrue(WorkNotePage.writesHeadline(at: 0, in: ""))
        XCTAssertTrue(WorkNotePage.writesHeadline(at: 3, in: "İlk\nGövde"))
        XCTAssertFalse(WorkNotePage.writesHeadline(at: 4, in: "İlk\nGövde"))
        XCTAssertTrue(WorkNotePage.writesHeadline(at: 0, in: "\nGövde"))
        XCTAssertFalse(WorkNotePage.writesHeadline(at: 0, in: String(repeating: "a", count: 61)))
    }
    func testStoredLooksFallBackWhenTheyAreUnknown() {
        XCTAssertEqual(["14", "18", "24", "32", nil, "20", "x"].map { WorkNotePage.size($0) }, [14, 18, 24, 32, 18, 18, 18])
        XCTAssertEqual(WorkNotePage.sizes.map { WorkNotePage.headline($0) }, [28, 28, 28, 36])
        XCTAssertEqual([nil, "0", "4", "5", "-1", "x", "9999999999999999999"].map { WorkNotePage.choice($0, of: 5) }, [0, 0, 4, 0, 0, 0, 0])
    }
    func testTheSelectedNoteSurvivesDeletingItsNeighbours() {
        let notes = ["a", "b", "c"]
        func check(_ index: Int, _ rest: [String], _ next: Int, line: UInt = #line) {
            let result = WorkNotePage.removing(index, from: notes)
            XCTAssertEqual(result.notes, rest, line: line)
            XCTAssertEqual(result.index, next, line: line)
        }
        check(0, ["b", "c"], 0)
        check(1, ["a", "c"], 0)
        check(2, ["a", "b"], 1)
        check(3, notes, 0)
        XCTAssertEqual(WorkNotePage.removing(0, from: ["a"]).notes, [])
        // A place that no longer exists shows the first note.
        XCTAssertEqual(WorkNotePage.choice("2", of: 2), 0)
    }
    func testANoteIsNamedAfterItsFirstWords() {
        let saved = OrbitLanguage.english
        defer { OrbitLanguage.english = saved }
        OrbitLanguage.english = false
        XCTAssertEqual(WorkNotePage.title("Kütüphane\nSaat 10", at: 1), "Kütüphane")
        XCTAssertEqual(WorkNotePage.title("\n  \n  Çiçek  \nSu", at: 1), "Çiçek")
        XCTAssertEqual(WorkNotePage.title(" \n", at: 1), "Not 2")
        XCTAssertEqual(WorkNotePage.title("", at: 0), "Not 1")
        XCTAssertEqual(WorkNotePage.title("Bir iki üç dört", at: 0, limit: 9), "Bir iki…")
        OrbitLanguage.english = true
        XCTAssertEqual(WorkNotePage.title("", at: 1), "Note 2")
    }
    func testTheQuestionNamesTheNote() {
        let saved = OrbitLanguage.english
        defer { OrbitLanguage.english = saved }
        OrbitLanguage.english = false
        XCTAssertEqual(WorkNotePage.question("Kütüphane\nSaat 10", at: 1), "“Kütüphane” silinsin mi?")
        XCTAssertEqual(WorkNotePage.question("", at: 1), "“Not 2” silinsin mi?")
        OrbitLanguage.english = true
        XCTAssertEqual(WorkNotePage.question("Library", at: 0), "Delete “Library”?")
    }
    /// 4.5 is the limit for text of any size, on the dark cards and on Pearl.
    func testEveryNoteColourIsReadable() {
        func light(_ rgb: Int) -> Double {
            func part(_ shift: Int) -> Double {
                let value = Double(rgb >> shift & 255) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0)
        }
        func contrast(_ a: Int, _ b: Int) -> Double { (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05) }
        XCTAssertEqual(WorkNotePage.inks.count, 5)
        for ink in WorkNotePage.inks {
            XCTAssertGreaterThan(contrast(ink.dark, 0x090b10), 4.5)
            XCTAssertGreaterThan(contrast(ink.light, 0xf6f6f6), 4.5)
        }
    }

    // MARK: Quote

    func testTheCounterNamesTheSentenceAndTurnsBothWays() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for period in ["Günlük", "Saatlik", "Elle", "?"] {
            for offset in [0, 1, 5, 6, -3, Int.max] {
                let index = WorkQuotePage.index(period: period, offset: offset, count: 6, now: now)
                XCTAssertTrue((0..<6).contains(index))
                for target in 0..<6 {
                    let next = WorkQuotePage.offset(offset, from: index, to: target, count: 6)
                    XCTAssertEqual(WorkQuotePage.index(period: period, offset: next, count: 6, now: now), target, "\(period) \(offset)")
                }
                // One step forward stores the number that it has always stored.
                XCTAssertEqual(WorkQuotePage.offset(offset, from: index, to: (index + 1) % 6, count: 6), (max(0, offset) % 6 + 1) % 6)
            }
        }
        XCTAssertEqual(WorkQuotePage.offset(4, from: 0, to: 0, count: 0), 0)
    }
    func testTheSentenceChangesWithTheHourOrTheDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        // 31 December 2026, 23:59:59
        let last = Date(timeIntervalSince1970: 1_798_761_599)
        func index(_ period: String, _ now: Date) -> Int { WorkQuotePage.index(period: period, offset: 2, count: 340, now: now, calendar: calendar) }
        for period in ["Günlük", "Saatlik"] {
            XCTAssertEqual(index(period, last), index(period, last - 60))
            XCTAssertEqual(index(period, last + 1), (index(period, last) + 1) % 340, period)
        }
        XCTAssertEqual(index("Saatlik", last - 3600), (index("Saatlik", last) + 339) % 340)
        XCTAssertEqual(index("Günlük", last - 3600), index("Günlük", last))
        XCTAssertEqual(index("Elle", last + 1), index("Elle", last))
    }
    func testTheLabelSaysHowLongASentenceStays() {
        let saved = OrbitLanguage.english
        defer { OrbitLanguage.english = saved }
        OrbitLanguage.english = false
        XCTAssertEqual(["Günlük", "Saatlik", "Elle", ""].map { WorkQuotePage.name($0) }, ["Günün sözü", "Bu saatin sözü", "Sabit söz", "Günün sözü"])
        OrbitLanguage.english = true
        XCTAssertEqual(["Günlük", "Saatlik", "Elle"].map { WorkQuotePage.name($0) }, ["Quote of the day", "Quote of the hour", "Pinned quote"])
    }
}
