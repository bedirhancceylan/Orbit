import XCTest
@testable import Desk

/// The check before a submission, on real files in a folder of its own.
final class ShelfCheckTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/")
    private let pdf = ShelfRules(formats: ["pdf"])

    override func setUpWithError() throws {
        let previous = OrbitLanguage.snapshot
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let folder = root
        addTeardownBlock {
            OrbitLanguage.snapshot = previous
            try FileManager.default.removeItem(at: folder)
        }
        OrbitLanguage.english = false
    }
    private func file(_ name: String, _ data: Data) throws -> String {
        let url = root.appendingPathComponent(name)
        try data.write(to: url)
        return url.path
    }
    private func file(_ name: String, _ text: String) throws -> String { try file(name, Data(text.utf8)) }
    private func notes(_ path: String, _ rules: ShelfRules? = nil) -> [ShelfNote] { (rules ?? pdf).notes(ShelfFacts.read(path)) }
    /// An archive with empty entries, stored without compression.
    private func archive(_ names: [String], comment: String = "") -> Data {
        func number(_ value: Int, _ length: Int) -> [UInt8] { (0..<length).map { UInt8(value >> (8 * $0) & 255) } }
        var body = [UInt8](), list = [UInt8]()
        for name in names.map({ Array($0.utf8) }) {
            let place = body.count
            body += [0x50, 0x4B, 3, 4] + number(20, 2) + number(0, 20) + number(name.count, 2) + number(0, 2) + name
            list += [0x50, 0x4B, 1, 2] + number(20, 2) + number(20, 2) + number(0, 20) + number(name.count, 2) + number(0, 12) + number(place, 4) + name
        }
        let end = [0x50, 0x4B, 5, 6] + number(0, 4) + number(names.count, 2) + number(names.count, 2) + number(list.count, 4) + number(body.count, 4)
        return Data(body + list + end + number(comment.utf8.count, 2) + Array(comment.utf8))
    }

    // MARK: Files

    func testARealPDFPassesAndNothingOnDiskChanges() throws {
        let path = try file("Rapor.PDF", "%PDF-1.7\nörnek"), before = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual(notes(path, ShelfRules(formats: ["pdf"], limit: 1_000)), [])
        let after = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual(before[.modificationDate] as? Date, after[.modificationDate] as? Date)
        XCTAssertEqual(before[.size] as? Int, after[.size] as? Int)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["Rapor.PDF"])
        // A few bytes may stand before the mark.
        XCTAssertEqual(notes(try file("Eski.pdf", "\u{FEFF}\n%PDF-1.4\n")), [])
    }
    func testAnEmptyFileIsAProblemWithoutAFormatToo() throws {
        let path = try file("Rapor.pdf", "")
        XCTAssertEqual(notes(path), [.empty])
        XCTAssertEqual(notes(path, ShelfRules(limit: 1_000)), [.empty])
        XCTAssertEqual(notes(path, ShelfRules(count: 1)), [.empty])
    }
    func testARenamedFileIsSeenByItsContent() throws {
        let word = archive(["[Content_Types].xml", "_rels/.rels", "word/document.xml"])
        XCTAssertEqual(notes(try file("Rapor.pdf", word)), [.content("pdf")])
        XCTAssertEqual(notes(try file("Not.pdf", "Yalnızca düz metin")), [.content("pdf")])
        XCTAssertEqual(notes(try file("Resim.jpg", Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0])), ShelfRules(formats: ["jpg"])), [.content("jpg")])
        XCTAssertEqual(notes(try file("Veri.csv", "%PDF-1.7\n"), ShelfRules(formats: ["csv"])), [.content("csv")])
        XCTAssertEqual(notes(try file("Veri2.csv", Data([1, 0, 2, 0, 3])), ShelfRules(formats: ["csv"])), [.content("csv")])
        // A program that only mentions the mark is still a program.
        XCTAssertEqual(notes(try file("oku.py", "mark = b'%PDF-'\n"), ShelfRules(formats: ["py"])), [])
        // Nobody knows how a file with a rare ending begins. Its name counts.
        XCTAssertEqual(notes(try file("Ölçüm.sav", Data([1, 0, 2])), ShelfRules(formats: ["sav"])), [])
        XCTAssertEqual(notes(try file("Ölçüm.txt", "1;2\n"), ShelfRules(formats: ["pdf", "sav"])), [.format("txt")])
    }
    func testOfficeFilesAreToldApartInsideTheirArchive() throws {
        let word = archive(["[Content_Types].xml", "word/document.xml"]), sheet = archive(["[Content_Types].xml", "xl/workbook.xml"], comment: "not")
        let docx = ShelfRules(formats: ["docx"])
        XCTAssertEqual(notes(try file("a.docx", word), docx), [])
        XCTAssertEqual(notes(try file("b.docx", sheet), docx), [.content("docx")])
        XCTAssertEqual(notes(try file("c.xlsx", sheet), ShelfRules(formats: ["xlsx"])), [])
        XCTAssertEqual(notes(try file("d.docx", archive(["proje/main.c"])), docx), [.content("docx")])
        XCTAssertEqual(notes(try file("e.zip", archive(["proje/main.c"])), ShelfRules(formats: ["zip"])), [])
        XCTAssertEqual(notes(try file("f.zip", archive([])), ShelfRules(formats: ["zip"])), [.empty])
        // Cut off while it was copied.
        XCTAssertEqual(notes(try file("g.zip", archive(["proje/main.c"]).dropLast(30)), ShelfRules(formats: ["zip"])), [.unread])
        // With a password it is packed like an old one. That is not a pass.
        XCTAssertEqual(notes(try file("h.docx", Data([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0])), docx), [.unread])
    }
    func testAHugeFileIsMeasuredAndNotReadAsAWhole() throws {
        let path = try file("Poster.pdf", "%PDF-1.7\n")
        let handle = try XCTUnwrap(FileHandle(forWritingAtPath: path))
        try handle.truncate(atOffset: 6_000_000_000)
        try handle.close()
        let start = Date()
        XCTAssertEqual(notes(path, ShelfRules(formats: ["pdf"], limit: 10_000_000)), [.size(6_000_000_000)])
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
        XCTAssertEqual(notes(path), [])
        let edge = try file("Tam.pdf", Data("%PDF-".utf8) + Data(count: 995))
        XCTAssertEqual(notes(edge, ShelfRules(limit: 1_000)), [])
        XCTAssertEqual(notes(edge, ShelfRules(limit: 999)), [.size(1_000)])
    }
    func testFoldersPackagesAndPipesNeverPass() throws {
        for name in ["Teslim", "Sunum.key", "Rapor.pdf"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: false)
        }
        XCTAssertEqual(notes(root.appendingPathComponent("Sunum.key").path, ShelfRules(formats: ["key"], limit: 10)), [.folder])
        XCTAssertEqual(notes(root.appendingPathComponent("Rapor.pdf").path), [.folder])
        XCTAssertEqual(notes(root.appendingPathComponent("Teslim").path), [.format(""), .folder])
        let pipe = root.appendingPathComponent("Boru.pdf").path
        XCTAssertEqual(mkfifo(pipe, 0o600), 0)
        XCTAssertEqual(notes(pipe), [.empty, .unread])
    }
    func testMissingUnreadableAndLinkedFiles() throws {
        XCTAssertEqual(notes(root.appendingPathComponent("Yok.pdf").path), [.missing])
        XCTAssertEqual(notes("Yok.pdf"), [.unread])
        let path = try file("Rapor.pdf", "%PDF-1.7\n")
        let link = root.appendingPathComponent("Bağ.pdf")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: path)
        XCTAssertEqual(notes(link.path), [])
        XCTAssertEqual(notes(try file("Rapor alias.pdf", Data("book\0\0\0\0mark\0\0\0\0".utf8))), [.alias])
        try XCTSkipIf(geteuid() == 0, "root reads every file")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        XCTAssertEqual(notes(path), [.unread])
        XCTAssertEqual(notes(path, ShelfRules(count: 1, limit: 3)), [.size(9), .unread])
        try FileManager.default.removeItem(atPath: path)
        XCTAssertEqual(notes(link.path), [.missing])
    }

    // MARK: Second look

    func testAChangedFileIsReadAgainButAReplacedOneWaitsForThePerson() throws {
        let path = try file("Rapor.pdf", "yanlış")
        let first = ShelfFacts.read(path)
        XCTAssertEqual(pdf.notes(first), [.content("pdf")])
        XCTAssertEqual(ShelfFacts.read(path, known: first, atHand: false), first)
        // Written into the same file.
        let handle = try XCTUnwrap(FileHandle(forWritingAtPath: path))
        try handle.write(contentsOf: Data("%PDF-1.7\n".utf8))
        try handle.close()
        let second = ShelfFacts.read(path, known: first, atHand: false)
        XCTAssertEqual(pdf.notes(second), [])
        // Another file takes its name.
        let next = "%PDF-1.7\nyeni ve daha uzun"
        _ = try file("Yeni.pdf", next)
        XCTAssertEqual(rename(root.appendingPathComponent("Yeni.pdf").path, path), 0)
        let third = ShelfFacts.read(path, known: second, atHand: false)
        XCTAssertEqual(pdf.notes(third), [.replaced])
        // What the disk says without opening it still counts.
        XCTAssertEqual(ShelfRules(formats: ["pdf"], limit: 10).notes(third), [.size(Int64(next.utf8.count)), .replaced])
        XCTAssertEqual(pdf.notes(ShelfFacts.read(path, known: third, atHand: false)), [.replaced])
        XCTAssertEqual(pdf.notes(ShelfFacts.read(path, known: third, atHand: true)), [])
    }
    /// Orbit has just started and nobody is at the card. Opening a file could make macOS ask for a folder.
    func testTheFirstLookWithoutAPersonOpensNothing() throws {
        let path = try file("Rapor.pdf", "yanlış"), rules = ShelfRules(formats: ["pdf"], count: 2, limit: 3)
        let first = ShelfFacts.read(path, atHand: false)
        XCTAssertEqual(first.state, .waiting)
        XCTAssertNil(first.opened)
        // What the disk says without opening it is known, the content is not.
        XCTAssertEqual(rules.notes(first), [.size(Int64("yanlış".utf8.count)), .waiting])
        XCTAssertEqual(pdf.notes(first), [.waiting])
        XCTAssertEqual(pdf.notes(ShelfFacts.read(path, known: first, atHand: false)), [.waiting], "It waits as long as it takes")
        XCTAssertEqual(pdf.notes(ShelfFacts.read(path, known: first, atHand: true)), [.content("pdf")])
        // Nothing else needs a person.
        XCTAssertEqual(pdf.notes(ShelfFacts.read(root.appendingPathComponent("Yok.pdf").path, atHand: false)), [.missing])
        XCTAssertEqual(pdf.notes(ShelfFacts.read(root.path, atHand: false)), [.format(""), .folder])
        XCTAssertEqual(pdf.notes(ShelfFacts.read(try file("Boş.pdf", ""), atHand: false)), [.empty])
        let pipe = root.appendingPathComponent("Boru.pdf").path
        XCTAssertEqual(mkfifo(pipe, 0o600), 0)
        XCTAssertEqual(pdf.notes(ShelfFacts.read(pipe, atHand: false)), [.empty, .unread])
    }
    func testAFileThatWasNeverOpenedWaitsAlsoWhenItComesLate() throws {
        let path = root.appendingPathComponent("Rapor.pdf").path
        let missing = ShelfFacts.read(path, atHand: false)
        XCTAssertEqual(pdf.notes(missing), [.missing])
        _ = try file("Rapor.pdf", "%PDF-1.7\n")
        // Nobody has checked it, so it has not changed since a check either.
        let late = ShelfFacts.read(path, known: missing, atHand: false)
        XCTAssertEqual(pdf.notes(late), [.waiting])
        let empty = ShelfFacts.read(try file("Boş.pdf", ""), atHand: false)
        XCTAssertEqual(pdf.notes(ShelfFacts.read(try file("Boş.pdf", "%PDF-1.7\n"), known: empty, atHand: false)), [.waiting])
    }
    func testAFileThatComesBackIsTheSameFile() throws {
        let path = try file("Rapor.pdf", "%PDF-1.7\n"), away = root.appendingPathComponent("Uzakta.pdf").path
        let first = ShelfFacts.read(path)
        XCTAssertEqual(rename(path, away), 0)
        let gone = ShelfFacts.read(path, known: first, atHand: false)
        XCTAssertEqual(pdf.notes(gone), [.missing])
        XCTAssertEqual(rename(away, path), 0)
        XCTAssertEqual(pdf.notes(ShelfFacts.read(path, known: gone, atHand: false)), [])
    }

    // MARK: Sentence

    private func facts(_ state: ShelfFacts.State = .read, _ ending: String = "pdf", size: Int64 = 100) -> ShelfFacts {
        ShelfFacts(state: state, ending: ending, size: size, inside: .known(["pdf"]))
    }
    func testTheSentenceNamesTheWorstFirst() throws {
        let rules = ShelfRules(formats: ["pdf"], count: 3, limit: 1_000)
        func verdict(_ files: [ShelfFacts?]) throws -> ShelfVerdict { try XCTUnwrap(ShelfVerdict(rules, files)) }
        let good = facts(), bad = facts(.read, "docx"), locked = facts(.unreadable), new = facts(.replaced)
        XCTAssertNil(ShelfVerdict(rules, [good, nil, good]))
        XCTAssertNil(ShelfVerdict(rules, []))
        XCTAssertEqual(try verdict([good, good, good]).title, "3 dosya uygun")
        XCTAssertEqual(try verdict([good, good, good]).tone, .good)
        XCTAssertEqual(try verdict([good, bad, good]).title, "3 dosyadan 1’i sorunlu")
        XCTAssertNil(try verdict([good, bad, good]).detail)
        XCTAssertEqual(try verdict([bad, bad, bad]).title, "Tüm dosyalar sorunlu")
        // An unread file has not passed.
        XCTAssertEqual(try verdict([good, locked, good]).title, "1 dosya kontrol edilemedi")
        XCTAssertEqual(try verdict([good, locked, good]).tone, .open)
        XCTAssertEqual(try verdict([good, new, good]).title, "1 dosya değişti")
        XCTAssertEqual(try verdict([good, new, locked]).title, "2 dosya kontrol edilemedi")
        // A file that waits has not passed either.
        let late = facts(.waiting)
        XCTAssertEqual(try verdict([late, late, late]).title, "3 dosya kontrol bekliyor")
        XCTAssertEqual(try verdict([late, late, late]).tone, .open)
        XCTAssertEqual(try verdict([good, new, late]).title, "2 dosya kontrol bekliyor")
        XCTAssertEqual(try verdict([late, late]).title, "1 dosya eksik")
        XCTAssertEqual(try verdict([late, late]).detail, "2 dosya kontrol bekliyor")
        let far = facts(.unreachable)
        XCTAssertEqual(try verdict([good, far, good]).title, "1 dosyaya ulaşılamıyor")
        XCTAssertEqual(try verdict([good, far, good]).tone, .open)
        XCTAssertEqual(try verdict([far, late, late]).title, "1 dosyaya ulaşılamıyor")
        XCTAssertEqual(try verdict([far, late, late]).detail, "2 dosya kontrol bekliyor")
        XCTAssertEqual(try verdict([good, good]).title, "1 dosya eksik")
        XCTAssertEqual(try verdict([good, good]).tone, .bad)
        let all = try verdict([good, bad, locked, good, good])
        XCTAssertEqual(all.title, "5 dosyadan 1’i sorunlu")
        XCTAssertEqual(all.detail, "2 dosya fazla · 1 dosya kontrol edilemedi")
        OrbitLanguage.english = true
        XCTAssertEqual(all.title, "1 of 5 has a problem")
        XCTAssertEqual(all.detail, "2 files too many · 1 file not checked")
        XCTAssertEqual(try verdict([good, good, good]).title, "All 3 files pass")
        XCTAssertEqual(try verdict([late, good, good]).title, "1 file waiting for a check")
        XCTAssertEqual(try verdict([far, far, good]).title, "2 files can’t be reached")
    }
    func testTurkishEndingsFollowTheSpokenNumber() {
        let spoken = [1: "i", 2: "si", 3: "ü", 4: "ü", 5: "i", 6: "sı", 7: "si", 8: "i", 9: "u", 10: "u", 12: "si", 20: "si", 24: "ü", 30: "u",
                      40: "ı", 50: "si", 60: "ı", 70: "i", 80: "i", 90: "ı", 100: "ü", 110: "u", 1000: "i"]
        for (number, ending) in spoken { XCTAssertEqual(ShelfVerdict.ending(number), ending, "\(number)") }
    }
    func testWordsOfARuleAndOfAProblem() {
        let rules = ShelfRules(formats: ["pdf"], count: 3, limit: 1_250_000)
        XCTAssertEqual(rules.summary, "PDF · 3 dosya · en fazla 1,25 MB")
        XCTAssertEqual(rules.short(.format("docx")), "PDF değil")
        XCTAssertEqual(rules.short(.size(24_300_000)), "24,3 MB, büyük")
        XCTAssertEqual(rules.full(.size(24_300_000)), "24,3 MB, sınır 1,25 MB")
        XCTAssertEqual(rules.full(.format("")), "Uzantısı yok, beklenen PDF")
        XCTAssertEqual(ShelfRules(limit: 10_000_000).full(.size(10_000_400)), "10.000.400 bayt, sınır 10.000.000 bayt")
        let many = ShelfRules(formats: ["pdf", "docx", "xlsx", "pptx"])
        XCTAssertEqual(many.summary, "PDF, DOCX +2")
        XCTAssertEqual(many.fullSummary, "PDF, DOCX, XLSX, PPTX")
        XCTAssertEqual(many.short(.format("txt")), "Biçimi farklı")
        OrbitLanguage.english = true
        XCTAssertEqual(rules.summary, "PDF · 3 files · up to 1.25 MB")
        XCTAssertEqual(rules.short(.content("pdf")), "Not PDF inside")
    }

    // MARK: Rules

    func testWhatSomebodyTypes() {
        func typed(_ formats: String = "", _ count: String = "", _ limit: String = "") -> ShelfRules? {
            var draft = ShelfRuleDraft()
            (draft.formats, draft.count, draft.limit) = (formats, count, limit)
            return draft.rules
        }
        XCTAssertEqual(typed()?.isEmpty, true)
        XCTAssertEqual(typed(" *.PDF, .docx veya ZİP ")?.formats, ["pdf", "docx", "zip"])
        XCTAssertEqual(typed("pdf pdf")?.formats, ["pdf"])
        XCTAssertNil(typed("*."))
        XCTAssertEqual(typed("", " 3 ")?.count, 3)
        for wrong in ["0", "-1", "üç", "1000"] { XCTAssertNil(typed("", wrong), wrong) }
        for (text, bytes) in ["10": 10_000_000, "2,5": 2_500_000, "2.5 MB": 2_500_000, "1.000": 1_000_000_000, "0,125": 125_000] as [String: Int64] {
            XCTAssertEqual(typed("", "", text)?.limit, bytes, text)
        }
        for wrong in ["0", "-3", "on", "1.2.3", ",5", "1e9"] { XCTAssertNil(typed("", "", wrong), wrong) }
        XCTAssertTrue(ShelfRules(formats: ["jpg"]).accepts("jpeg"))
        XCTAssertFalse(ShelfRules(formats: ["doc"]).accepts("docx"))
    }
    /// The same signs mean different sizes in different number formats. The field says which one it took.
    func testATypedSizeMeansWhatTheNumberFormatSays() {
        func read(_ text: String) -> [String] {
            var draft = ShelfRuleDraft()
            draft.limit = text
            return [draft.rules?.limit.map(String.init) ?? "-", draft.understood ?? "-"]
        }
        let formats: [(OrbitFormat, String, String)] = [
            (OrbitFormat(choice: .turkish), ",", "."), (OrbitFormat(choice: .english, region: Locale(identifier: "en_US")), ".", ","),
            // The language and the numbers of a Mac can come from different places.
            (OrbitFormat(choice: .system, languages: ["en"], region: Locale(identifier: "de_DE")), ",", "."),
            (OrbitFormat(choice: .system, languages: ["tr"], region: Locale(identifier: "en_US")), ".", ",")
        ]
        for (format, decimal, group) in formats {
            OrbitLanguage.snapshot = format
            func text(_ sample: String) -> String { String(sample.map { $0 == "d" ? Character(decimal) : $0 == "g" ? Character(group) : $0 }) }
            func check(_ typed: String, _ bytes: Int64, _ shown: String, line: UInt = #line) {
                XCTAssertEqual(read(text(typed)), [String(bytes), text(shown)], text(typed), line: line)
            }
            check("10", 10_000_000, "= 10 MB")
            check("10d125", 10_125_000, "= 10d125 MB")
            check("10g125", 10_125_000_000, "= 10d125 GB")
            check("1d024", 1_024_000, "= 1d024 MB")
            check("1g024", 1_024_000_000, "= 1d024 GB")
            // Either sign alone is a decimal mark before any other number of digits.
            for sign in ["d", "g"] {
                check("2\(sign)5", 2_500_000, "= 2d5 MB")
                check("10\(sign)1250", 10_125_000, "= 10d125 MB")
                check("0\(sign)125", 125_000, "= 125 KB")
                check("1234\(sign)567", 1_234_567_000, "= 1d234567 GB".replacingOccurrences(of: "= 1d234567", with: "≈ 1d235"))
                // Three zeros are a thousand, whoever writes them.
                check("1\(sign)000", 1_000_000_000, "= 1 GB")
                check("2\(sign)", 2_000_000, "= 2 MB")
            }
            check("1g234d5", 1_234_500_000, "≈ 1d235 GB")
            check("1d234g5", 1_234_500_000, "≈ 1d235 GB")
            check("1g000g000", 1_000_000_000_000, "= 1000 GB")
            check("10 MB", 10_000_000, "= 10 MB")
            for wrong in ["", "on", "0", "1d2d3", "1g23d4", "12g34g567", "1000001"] { XCTAssertEqual(read(text(wrong))[1], "-", text(wrong)) }
        }
    }
    /// Whatever somebody typed, the field shows a number that means the same size when it is saved again.
    func testAWrittenLimitReadsBackAsTheSameSize() {
        for english in [false, true] {
            OrbitLanguage.english = english
            let limits: [Int64] = [1_000, 125_000, 999_999, 1_000_000, 1_001_000, 1_125_000, 2_500_000, 10_125_000, 10_120_000, 10_123_456, 125_000_000,
                                   1_000_000_000, 1_234_567_000, 1_234_567_891, 1_000_000_000_000]
            for limit in limits {
                let draft = ShelfRuleDraft(ShelfRules(limit: limit))
                XCTAssertEqual(draft.rules?.limit, limit, draft.limit)
            }
        }
        OrbitLanguage.english = false
        var typed = ShelfRuleDraft()
        typed.limit = "10,1250"
        XCTAssertEqual(typed.rules?.limit, 10_125_000)
        XCTAssertEqual(ShelfRuleDraft(typed.rules).limit, "10,1250")
        // On the card it stays the plain number.
        XCTAssertEqual(typed.rules?.summary, "en fazla 10,125 MB")
        XCTAssertEqual(ShelfRuleDraft(ShelfRules(limit: 125_000)).limit, "0,125")
        XCTAssertEqual(ShelfRuleDraft(ShelfRules(limit: 125_000_000)).limit, "125")
        // A region with other digits.
        let region = OrbitFormat(choice: .system, languages: ["tr"], region: Locale(identifier: "ar_EG"))
        XCTAssertEqual(ShelfRuleDraft(ShelfRules(limit: 2_500_000), format: region).rules?.limit, 2_500_000)
    }
    func testRulesComeBackAsTheyWereSaved() throws {
        let rules = ShelfRules(formats: ["pdf", "zip"], count: 2, limit: 2_500_000)
        XCTAssertEqual(ShelfRules(stored: rules.stored), rules)
        XCTAssertEqual(ShelfRuleDraft(rules).rules, rules)
        XCTAssertEqual(ShelfRuleDraft(rules).limit, "2,5")
        OrbitLanguage.english = true
        XCTAssertEqual(ShelfRuleDraft(rules).limit, "2.5")
        XCTAssertEqual(ShelfRuleDraft(rules).rules, rules)
        XCTAssertNil(ShelfRules().stored)
        for broken in [nil, "", "{}", "[]", "{\"formats\":[]}", "{\"formats\":[],\"limit\":0}", "{\"formats\":[\"pdf\"],\"count\":-1}"] {
            XCTAssertNil(ShelfRules(stored: broken), broken ?? "nil")
        }
    }
}
