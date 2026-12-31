import XCTest
@testable import Desk

/// What the comparison card makes of two texts: which lines stay, which part of
/// a line is marked and how the result is put into words.
final class WorkDiffTests: XCTestCase {
    private func inEachLanguage(_ check: (_ english: Bool) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        OrbitLanguage.snapshot = OrbitFormat(choice: .turkish)
        try check(false)
        OrbitLanguage.snapshot = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        try check(true)
    }
    /// −a +b c [3] writes a removed, an added, an unchanged and a folded entry.
    private func list(_ old: String, _ new: String, all: Bool = false) throws -> String {
        let result = try XCTUnwrap(WorkDiffResult.compare(old.replacingOccurrences(of: " ", with: "\n"), new.replacingOccurrences(of: " ", with: "\n"), words: false))
        return result.lines(all: all).map { line in
            line.folded > 0 ? "[\(line.folded)]" : (line.change < 0 ? "−" : line.change > 0 ? "+" : "") + line.text.whole
        }.joined(separator: " ")
    }

    func testAChangeKeepsTwoNeighboursOnEachSide() throws {
        XCTAssertEqual(try list("a b c d e f g h", "a b c d X f g h"), "[2] c d −e +X f g h")
        XCTAssertEqual(try list("a b c d e f g h", "X b c d e f g h"), "−a +X b c [5]")
        XCTAssertEqual(try list("a b c d e f g h", "a b c d e f g X"), "[5] f g −h +X")
        XCTAssertEqual(try list("a b c d e f g h", "a b c d e f g h i"), "[6] g h +i")
        XCTAssertEqual(try list("a b c d e f g h", "c d e f g h"), "−a −b c d [4]")
    }
    func testChangesCloseToEachOtherShareTheirNeighbours() throws {
        XCTAssertEqual(try list("a b c d e", "X b c d Y"), "−a +X b c d −e +Y")
        XCTAssertEqual(try list("a b c d e f", "X b c d e Y"), "−a +X b c d e −f +Y")
        XCTAssertEqual(try list("a b c d e f g", "X b c d e f Y"), "−a +X b c d e f −g +Y", "One line alone is shown and not folded")
        XCTAssertEqual(try list("a b c d e f g h", "X b c d e f g Y"), "−a +X b c [2] f g −h +Y")
    }
    func testEverythingAndNothingChanged() throws {
        XCTAssertEqual(try list("a b c", "x y z"), "−a −b −c +x +y +z")
        XCTAssertEqual(try list("a b c d e f g h", "a b c d e f g h"), "a b c d e f g h", "Equal texts are shown from the top")
        XCTAssertEqual(try list("a b c d e f g h", "a b c d X f g h", all: true), "a b c d −e +X f g h")
        let blank = try XCTUnwrap(WorkDiffResult.compare("", "a", words: false))
        XCTAssertEqual([blank.count, blank.removed, blank.added, blank.same], [1, 0, 1, 0])
    }

    /// Every entry has its own identity, belongs to the right change and loses no text.
    func testListsStayCompleteForManyTexts() throws {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let old = (0..<Int.random(in: 1...40, using: &random)).map { _ in String("abcdefg".randomElement(using: &random)!) }
            let new = (0..<Int.random(in: 1...40, using: &random)).map { _ in String("abcdefg".randomElement(using: &random)!) }
            let result = try XCTUnwrap(WorkDiffResult.compare(old.joined(separator: "\n"), new.joined(separator: "\n"), words: false))
            for all in [false, true] {
                let lines = result.lines(all: all)
                XCTAssertEqual(Set(lines.map(\.id)).count, lines.count)
                XCTAssertEqual(Set(lines.compactMap(\.group)), Set(0..<result.count))
                XCTAssertEqual(lines.filter { $0.change < 0 }.count, result.removed)
                XCTAssertEqual(lines.filter { $0.change > 0 }.count, result.added)
                XCTAssertEqual(lines.filter { $0.change == 0 }.map { max(1, $0.folded) }.reduce(0, +), result.same)
                XCTAssertFalse(lines.contains { $0.folded == 1 })
            }
            XCTAssertEqual(result.lines(all: true).filter { $0.change >= 0 }.map(\.text.whole), new)
            XCTAssertEqual(result.lines(all: true).filter { $0.change <= 0 }.map(\.text.whole), old)
            let words = try XCTUnwrap(WorkDiffResult.compare(old.joined(separator: " "), new.joined(separator: " "), words: true))
            func join(_ pick: (WorkDiffPhrase) -> [String]) -> String { words.phrases(all: true).flatMap(pick).filter { !$0.isEmpty }.joined(separator: " ") }
            XCTAssertEqual(join { [$0.before, $0.added, $0.after] }, new.joined(separator: " "))
            XCTAssertEqual(join { [$0.before, $0.removed, $0.after] }, old.joined(separator: " "))
            XCTAssertEqual(words.phrases(all: false).map(\.id), Array(0..<max(words.count, 1)))
        }
    }

    func testOnlyTheWordThatChangedIsMarked() {
        func check(_ old: String, _ new: String, _ a: String, _ b: String, line: UInt = #line) {
            let pair = WorkDiffText.pair(old, new)
            XCTAssertEqual(pair.old.mark, a, line: line)
            XCTAssertEqual(pair.new.mark, b, line: line)
            XCTAssertEqual(pair.old.whole, old, line: line)
            XCTAssertEqual(pair.new.whole, new, line: line)
        }
        check("size = 12", "size = 16", "12", "16")
        check("Buluşma salı 14.00", "Buluşma salı 15.30", "14.00", "15.30")
        check("Süre: bir saat", "Süre: iki saat", "bir", "iki")
        check("Süre: saat", "Süre: iki saat", "", "iki")
        check("a, b", "a; b", ",", ";")
        check("bir  iki", "bir iki", " ", "")
        check("bir iki", "bir\tiki", " ", "\t")
        check("x abcdef y", "x abc def y", "abcdef", "abc def")
        check("Ilık çay", "Ilık çaylar", "çay", "çaylar")
        check("gün 👩‍👩‍👧 iyi", "gün 👨‍👩‍👧 iyi", "👩‍👩‍👧", "👨‍👩‍👧")
        check("cafe\u{301} açık", "café kapalı", "açık", "kapalı")
        check("tamamen başka", "hiç ortak yok", "", "")
        check("", "yeni satır", "", "")
        check("aynı", "aynı", "", "")
    }

    func testWordsAreReadInsideTheirSentence() throws {
        let old = "bir iki üç dört beş altı yedi sekiz dokuz on on bir on iki", new = old.replacingOccurrences(of: "sekiz", with: "kırk iki")
        let result = try XCTUnwrap(WorkDiffResult.compare(old, new, words: true))
        XCTAssertEqual(result.phrases(all: false), [.init(id: 0, before: "… iki üç dört beş altı yedi", removed: "sekiz", added: "kırk iki", after: "dokuz on on bir on iki")])
        XCTAssertEqual(result.phrases(all: true), [.init(id: 0, before: "bir iki üç dört beş altı yedi", removed: "sekiz", added: "kırk iki", after: "dokuz on on bir on iki")])
        let two = try XCTUnwrap(WorkDiffResult.compare("a b c d e", "X b c d Y", words: true))
        XCTAssertEqual(two.phrases(all: false), [.init(id: 0, removed: "a", added: "X", after: "b c d …"), .init(id: 1, before: "… b c d", removed: "e", added: "Y")])
        XCTAssertEqual(two.phrases(all: true), [.init(id: 0, removed: "a", added: "X"), .init(id: 1, before: "b c d", removed: "e", added: "Y")])
        let same = try XCTUnwrap(WorkDiffResult.compare("a  b\n c", "a b c", words: true))
        XCTAssertEqual(same.count, 0)
        XCTAssertEqual(same.phrases(all: false), [.init(id: 0, before: "a b c")])
        XCTAssertEqual(try XCTUnwrap(WorkDiffResult.compare(" ", "  ", words: true)).phrases(all: false), [])
    }

    func testLinesWithAnotherEndingAreNamed() throws {
        let saved = OrbitLanguage.english
        defer { OrbitLanguage.english = saved }
        OrbitLanguage.english = false
        let result = try XCTUnwrap(WorkDiffResult.compare("bir\r\niki\r\nüç", "bir\niki\nüç", words: false))
        XCTAssertEqual([result.count, result.removed, result.added, result.same], [1, 2, 2, 1])
        XCTAssertEqual(result.summary, "Yalnız satır sonları farklı")
        XCTAssertEqual(result.lines(all: false).map(\.text.whole), ["bir␍", "iki␍", "bir", "iki", "üç"])
        // One word in a Windows text is one changed line, and its ending stays quiet.
        let word = try XCTUnwrap(WorkDiffResult.compare("bir\r\niki\r\nüç", "bir\r\ndört\r\nüç", words: false))
        XCTAssertEqual([word.count, word.removed, word.added, word.same], [1, 1, 1, 2])
        XCTAssertEqual(word.summary, "1 satır silindi, 1 satır eklendi")
        XCTAssertFalse(word.lines(all: true).contains { $0.text.whole.contains("\r") || $0.text.whole.contains("␍") })
        XCTAssertEqual(try XCTUnwrap(WorkDiffResult.compare("bir\r\niki", "bir\niki", words: true)).count, 0)
        // A line that moved is no ending.
        XCTAssertFalse(try XCTUnwrap(WorkDiffResult.compare("bir\niki", "iki\nbir", words: false)).endings)
        let picture = try XCTUnwrap(WorkDiffResult.compare("a\nx 👩‍👩‍👧 y\nb", "a\nx 👨‍👩‍👧 y\nb", words: false))
        XCTAssertEqual(picture.lines(all: false).map(\.text.mark), ["", "👩‍👩‍👧", "👨‍👩‍👧", ""])
    }
    func testTheResultIsASentence() throws {
        func result(_ old: String, _ new: String, words: Bool = false) throws -> WorkDiffResult { try XCTUnwrap(WorkDiffResult.compare(old, new, words: words)) }
        let many = (0..<1200).map(String.init).joined(separator: "\n")
        try inEachLanguage { english in
            let none = try result("a\nb", "a\nb"), one = try result("a\nb", "a\nX"), two = try result("a\nb\nc", "X\nb\nY\nZ")
            XCTAssertEqual([none.answer, one.answer, two.answer], english ? ["No changes", "1 change", "2 changes"] : ["Fark yok", "1 fark", "2 fark"])
            XCTAssertEqual(none.summary, english ? "2 lines match" : "2 satır aynı")
            XCTAssertEqual(try result("a", "a").summary, english ? "1 line matches" : "1 satır aynı")
            XCTAssertEqual(one.summary, english ? "1 line removed, 1 line added" : "1 satır silindi, 1 satır eklendi")
            XCTAssertEqual(two.summary, english ? "2 lines removed, 3 lines added" : "2 satır silindi, 3 satır eklendi")
            XCTAssertEqual(try result("", many).summary, english ? "1,200 lines added" : "1.200 satır eklendi")
            XCTAssertEqual(try result(many, "").summary, english ? "1,200 lines removed" : "1.200 satır silindi")
            XCTAssertEqual(try result("a b", "a c d", words: true).summary, english ? "1 word removed, 2 words added" : "1 sözcük silindi, 2 sözcük eklendi")
            XCTAssertEqual(try result("a b", "a  b", words: true).summary, english ? "2 words match, spaces ignored" : "2 sözcük aynı, boşluklar sayılmadı")
            XCTAssertEqual(WorkDiffResult.fold(8), english ? "8 matching lines" : "8 aynı satır")
            XCTAssertTrue(WorkDiffResult.tooLong(words: true).contains(english ? "words" : "sözcük"))
        }
    }

    /// The example fills the list with six lines and needs no scrolling.
    func testTheExampleShowsTwoChangesOfAnEverydayText() throws {
        try inEachLanguage { english in
            let sample = try XCTUnwrap(CardSamples.diff)
            XCTAssertEqual(sample.count, 2)
            XCTAssertEqual(sample.lines(all: false).map(\.change), [-1, 1, 0, 0, -1, 1])
            XCTAssertEqual(sample.lines(all: false).map(\.text.mark), english ? ["2:00", "3:30", "", "", "one hour", "two hours"] : ["14.00", "15.30", "", "", "bir", "iki"])
            XCTAssertEqual(sample.summary, english ? "2 lines removed, 2 lines added" : "2 satır silindi, 2 satır eklendi")
        }
    }

    func testLongTextsKeepEveryChangeAndTheirLimit() throws {
        let old = (0..<800).map { "Satır \($0) aynı kalır" }.joined(separator: "\n")
        let new = (0..<800).map { $0 % 5 == 0 ? "Satır \($0) değişti" : "Satır \($0) aynı kalır" }.joined(separator: "\n")
        let result = try XCTUnwrap(WorkDiffResult.compare(old, new, words: false))
        XCTAssertEqual(result.count, 160)
        XCTAssertEqual(result.lines(all: false).filter { $0.folded > 0 }.map(\.folded), [2], "Four equal lines between two changes are all neighbours")
        XCTAssertNil(WorkDiffResult.compare(String(repeating: "x\n", count: 1601), "", words: false))
        XCTAssertNil(WorkDiffResult.compare(String(repeating: "x", count: 131_073), "", words: true))
    }
}
