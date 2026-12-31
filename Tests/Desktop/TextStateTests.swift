import SwiftUI
import XCTest
@testable import Desk

/// Note, quote, comparison and command output in the states that the catalog does
/// not show. Every text is invented.
extension CardStateTests {
    @MainActor private func textFace(_ view: some View, wide: Bool = false, pearl: Bool = false) -> AnyView {
        let size: WidgetSize = wide ? .wide : .square, room = size.content
        return AnyView(view.buttonStyle(.borderless).frame(width: room.width, height: room.height).padding(WidgetSize.inset)
            .background { GlassFinish(style: pearl ? .pearl : .dusk, demo: false) }
            .environment(\.colorScheme, pearl ? .light : .dark).environment(\.workWide, wide))
    }
    @MainActor private func textTile(_ kind: Kind, _ options: [String: String] = [:], notes: [String] = []) -> Tile {
        let tile = Tile(Record(kind: kind), preview: true)
        tile.options = options
        if !notes.isEmpty { tile.workItems = notes }
        return tile
    }
    @MainActor private func inBothLanguages(_ make: (_ tr: Bool, _ language: String) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try make(!english, english ? "en" : "tr")
        }
    }

    @MainActor func testNoteStates() throws {
        try inBothLanguages { tr, language in
            let short = tr ? "Sergi afişini bitir.\nBaskı için iki renk seç.\n\nCuma: provayı al." : "Finish the poster.\nPick two colors for print.\n\nFriday: collect the proof."
            let title = tr ? "Diferansiyel denklemler için çözülecek problemlerin listesi" : "List of the problems to solve for differential equations"
            let line = tr ? "Uzun bir notun gövdesi satır satır devam eder. " : "The body of a long note goes on line after line. "
            let long = title + "\n" + String(repeating: line, count: 80)
            let twelve = [short, title] + Array(repeating: short, count: 10)
            let word = (tr ? "Uzun" : "Long") + "\n" + String(repeating: "ğ", count: 200)
            @MainActor func note(_ notes: [String], _ options: [String: String] = [:], pearl: Bool = false) -> AnyView {
                textFace(WorkNote(tile: textTile(.note, options, notes: notes)), pearl: pearl)
            }
            try export("text-note-" + language, columns: 3, cell: WidgetSize.square.size, [
                ("Empty", note([])), ("One note", note([short])), ("Twelve, long next title", note(twelve)),
                ("4000 letters", note([long, ""])), ("No headline", note([String(repeating: line, count: 3)])), ("One long word", note([word])),
                ("Size 32, serif, pink", note([long], ["size": "32", "font": "2", "paper": "3"])), ("Size 14, mono, gray", note([short, short], ["size": "14", "font": "3", "paper": "4"])),
                ("Rounded, blue, last note", note(["a", short], ["font": "1", "paper": "1", "noteIndex": "1"])),
                ("Pearl, yellow", note([short, title], pearl: true)), ("Pearl, green", note([short], ["paper": "2"], pearl: true)), ("Pearl, empty", note([], pearl: true))
            ])
        }
    }

    @MainActor func testQuoteStates() throws {
        try inBothLanguages { tr, language in
            @MainActor func quote(_ text: String, _ options: [String: String] = [:], editing: Bool = false, pearl: Bool = false) -> AnyView {
                textFace(WorkQuotes(tile: textTile(.quote, ["quotes": text, "period": "Elle"].merging(options) { _, new in new }), editing: editing), wide: true, pearl: pearl)
            }
            let own = tr ? "Az ama her gün." : "A little, but every day.", words = tr ? "Yavaş yürüyen de yolu bitirir. " : "Whoever walks slowly also finishes the way. "
            let middle = String(String(repeating: words, count: 9).prefix(200)) + "\n" + own
            let large = String(String(repeating: words, count: 20).prefix(600)) + "\n" + own
            let many = Array(repeating: own, count: 340).joined(separator: "\n")
            var questions: [(String, AnyView)] = []
            for index in 0..<6 { questions.append(("Question \(index + 1)", quote("", ["offset": String(index)]))) }
            let others: [(String, AnyView)] = [
                ("One sentence", quote(own)), ("Two letters", quote("Ey\n" + own, ["period": "Saatlik"])),
                ("200 letters", quote(middle)), ("600 letters", quote(large)),
                ("340 sentences", quote(many, ["offset": "339"])), ("Pearl", quote("", ["period": "Günlük"], pearl: true))
            ]
            try export("text-quote-" + language, columns: 3, cell: WidgetSize.wide.size, questions + others)
            try export("text-quote-edit-" + language, columns: 2, cell: WidgetSize.wide.size, [
                ("Editor, empty", quote("", editing: true)), ("Editor, filled", quote(own + "\n" + words, editing: true)), ("Editor, Pearl", quote("", editing: true, pearl: true))
            ])
        }
    }

    @MainActor func testCompareStates() throws {
        try inBothLanguages { tr, language in
            @MainActor func compare(_ change: (inout WorkCompareState) -> Void, pearl: Bool = false) -> AnyView {
                var state = WorkCompareState()
                change(&state)
                return textFace(WorkCompare(state), pearl: pearl)
            }
            @MainActor func result(_ old: String, _ new: String, words: Bool = false, index: Int = 0, pearl: Bool = false) -> AnyView {
                compare({ $0.words = words; $0.index = index; $0.result = WorkDiffResult.compare(old, new, words: words) }, pearl: pearl)
            }
            let line = tr ? "Toplantı notu, satır " : "Meeting note, line ", many = (1...420).map { line + String($0) }
            let ending = tr ? " düzeltildi" : " corrected"
            let changed = many.enumerated().map { (index: Int, text: String) -> String in index % 3 == 0 ? text + ending : text }
            var one = Array(many.prefix(12))
            one[6] = line + "7 B"
            let few = many.prefix(12).joined(separator: "\n"), equal = many.prefix(18).joined(separator: "\n")
            let all = many.joined(separator: "\n"), corrected = changed.joined(separator: "\n"), edited = one.joined(separator: "\n")
            let sentence = tr ? "Buluşma salı günü saat 14.00’te B salonunda başlıyor ve yaklaşık bir saat sürüyor. Sunumu Ece yapacak." : "We meet on Tuesday at 2:00 in room B and stay for about one hour. Ece gives the talk."
            let other = tr ? sentence.replacingOccurrences(of: "14.00’te", with: "15.30’da").replacingOccurrences(of: "bir saat", with: "iki saat")
                : sentence.replacingOccurrences(of: "2:00", with: "3:30").replacingOccurrences(of: "one hour", with: "two hours")
            let long = String(repeating: tr ? "çok uzun bir satır " : "a very long line ", count: 22)
            try export("text-compare-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Input, empty", compare { _ in }), ("Input, one blank", compare { $0.old = sentence }), ("Input, too long", compare { $0.old = long; $0.new = long; $0.tooLong = true }),
                ("Example", textFace(WorkCompare(example: true))), ("One change", result(few, edited)),
                ("140 changes, the twelfth", result(all, corrected, index: 11)),
                ("No difference", result(equal, equal)), ("Long line", result(long, long + "!")),
                ("Blank line", result("a\nb", "a\n\nb")), ("Words", result(sentence, other, words: true, index: 1)),
                ("Pearl", result("a\nb\nc", "a\nB\nc\nd", pearl: true)), ("Pearl, input", compare({ $0.new = sentence }, pearl: true))
            ])
        }
    }

    @MainActor func testPromptStates() throws {
        try inBothLanguages { _, language in
            let noon = Date(timeIntervalSince1970: 1_798_733_489)
            @MainActor func prompt(_ command: WorkLocalCommand?, _ result: WorkPromptState.Result = .empty, interval: Int = 0, raw: Bool = false, running: Bool = false, pearl: Bool = false) -> AnyView {
                var date: Date?
                if case .output = result { date = noon }
                let state = WorkPromptState(command: command, result: result, date: date, interval: interval, raw: raw)
                return textFace(WorkPrompt(tile: textTile(.terminal), state, running: running), pearl: pearl)
            }
            let disk = "Filesystem        Size    Used   Avail Capacity iused ifree %iused  Mounted on\n/dev/disk3s1s1   460Gi    10Gi   309Gi     4%    404k  3.2G    0%   /"
            let memory = "Mach Virtual Memory Statistics: (page size of 16384 bytes)\nPages free: 5231.\nPages active: 380112.\nPages wired down: 137420.\nPages occupied by compressor: 98304."
            try export("text-terminal-" + language, columns: 5, cell: WidgetSize.square.size, [
                ("Questions", prompt(nil)), ("Date", prompt(.date, .output("Thu Dec 31 19:11:29 +03 2026"))),
                ("Uptime", prompt(.uptime, .output("19:11  up 3 days,  4:12, 2 users, load averages: 1.52 1.47 1.55"))),
                ("Version", prompt(.system, .output("ProductName:\t\tmacOS\nProductVersion:\t\t15.2\nBuildVersion:\t\t24C101"))), ("Processor", prompt(.arch, .output("arm64"))),
                ("Disk", prompt(.disk, .output(disk))), ("Memory", prompt(.vm, .output(memory))), ("Cores", prompt(.cpu, .output("hw.ncpu: 10"))),
                ("Battery", prompt(.power, .output("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1)\t87%; discharging; 5:11 remaining present: true"))),
                ("Calendar", prompt(.calendar, .output(CardSamples.calendar)))
            ])
            try export("text-terminal-more-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Disk, exact output", prompt(.disk, .output(disk), raw: true)), ("First run", prompt(.disk, running: true)), ("Running again", prompt(.disk, .output(disk), running: true)),
                ("Every 60 s", prompt(.disk, .output(disk), interval: 60, running: true)), ("Failed", prompt(.uptime, .failed)), ("Nothing printed", prompt(.uptime, .output(""))),
                ("Cleared", prompt(.uptime, .cleared)), ("Stopped", prompt(.uptime)), ("Pearl, questions", prompt(nil, pearl: true)), ("Pearl, answer", prompt(.disk, .output(disk), pearl: true)),
                ("Pearl, memory", prompt(.vm, .output(memory), pearl: true)), ("Example", textFace(WorkPrompt(tile: Tile(Record(kind: .terminal), preview: true, example: true))))
            ])
        }
    }
}
