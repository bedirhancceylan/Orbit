import XCTest
@testable import Desk

/// The readers behind the system questions. Each text has the shape that the
/// command prints with LC_ALL=C on an Intel Mac or on Apple silicon.
final class WorkAnswerTests: XCTestCase {
    private func inEachLanguage(_ check: (_ english: Bool) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        OrbitLanguage.snapshot = OrbitFormat(choice: .turkish)
        try check(false)
        OrbitLanguage.snapshot = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        try check(true)
    }

    func testDateShowsTheTimeAndTheFullDay() {
        inEachLanguage { english in
            let answer = WorkAnswer.read(.date, "Thu Dec 31 19:11:29 +03 2026")
            XCTAssertEqual(answer?.value, english ? "7:11:29 PM" : "19:11:29")
            XCTAssertEqual(answer?.caption, english ? "Thursday, December 31, 2026" : "31 Aralık 2026 Perşembe")
            XCTAssertEqual(WorkAnswer.read(.date, "Mon Feb  1 00:00:05 GMT 2027")?.value, english ? "12:00:05 AM" : "00:00:05")
        }
        for wrong in ["Sun Feb 30 10:00:00 GMT 2026", "Thu Dec 31 25:11:29 +03 2026", "Thu Dec 31 19:11 +03 2026", "Per Ara 31 19:11:29 +03 2026", "19:11:29"] {
            XCTAssertNil(WorkAnswer.read(.date, wrong), wrong)
        }
    }

    func testUptimeInEveryShape() {
        let load = "load averages: 1.52 1.47 12.05"
        inEachLanguage { english in
            let shapes = [("up 3 days,  4:12, 2 users", "3 gün 4 sa", "3 days 4 h"), ("up  4:12, 1 user", "4 sa 12 dk", "4 h 12 min"),
                          ("up 12 mins, 2 users", "12 dk", "12 min"), ("up 2 hrs, 2 users", "2 saat", "2 h"), ("up 1 hr, 0 user", "1 saat", "1 h"),
                          ("up 1 day, 5 mins, 1 user", "1 gün 5 dk", "1 day 5 min"), ("up 12 days, 1 hr, 1 user", "12 gün 1 sa", "12 days 1 h"),
                          ("up 45 secs, 1 user", "45 sn", "45 s"), ("up 6 days, 1 sec, 1 user", "6 gün", "6 days")]
            for (text, turkish, plain) in shapes {
                let answer = WorkAnswer.read(.uptime, "19:11  \(text), \(load)")
                XCTAssertEqual(answer?.value, english ? plain : turkish, text)
                XCTAssertEqual(answer?.rows.map(\.value), [english ? "1.52 · 1.47 · 12.05" : "1,52 · 1,47 · 12,05"], text)
            }
        }
        XCTAssertNotNil(WorkAnswer.read(.uptime, " 7:11PM  up  4:12, 2 users, load averages: 1.52, 1.47, 1.55"))
        for wrong in ["19:11  up 3 weeks, 2 users, \(load)", "19:11  up 2 users, \(load)", "19:11  up 4:12, 2 users", "19:11  up 4:72, 1 user, \(load)",
                      "19:11  up 4:12, 2 users, load averages: 1.52 1.47", "19:11  up 4:12, 2 users, load averages: a b c", "4:12"] {
            XCTAssertNil(WorkAnswer.read(.uptime, wrong), wrong)
        }
    }

    func testSystemVersionAndProcessor() {
        inEachLanguage { english in
            let system = WorkAnswer.read(.system, "ProductName:\t\tmacOS\nProductVersion:\t\t15.2\nBuildVersion:\t\t24C101")
            XCTAssertEqual(system, WorkAnswer(value: "macOS 15.2", rows: [.init(label: english ? "Build" : "Yapı", value: "24C101")]))
            XCTAssertEqual(WorkAnswer.read(.arch, "arm64\n")?.value, "Apple silicon")
            XCTAssertEqual(WorkAnswer.read(.arch, "x86_64")?.value, "Intel")
            XCTAssertEqual(WorkAnswer.read(.arch, "arm64")?.rows, [.init(label: english ? "Architecture" : "Mimari", value: "arm64")])
        }
        XCTAssertEqual(WorkAnswer.read(.system, "ProductName: macOS\nProductVersion: 13.4.1\nProductVersionExtra: (a)\nBuildVersion: 22F770820b")?.value, "macOS 13.4.1 (a)")
        XCTAssertNil(WorkAnswer.read(.system, "ProductName: macOS\nBuildVersion: 24C101"))
        XCTAssertNil(WorkAnswer.read(.arch, "riscv64"))
    }

    /// The free space is the answer. The used share covers only one volume of the disk.
    func testDiskShowsFreeSpaceAndNeverTheShareOfOneVolume() throws {
        let heading = "Filesystem        Size    Used   Avail Capacity iused ifree %iused  Mounted on\n"
        try inEachLanguage { english in
            let answer = try XCTUnwrap(WorkAnswer.read(.disk, heading + "/dev/disk3s1s1   460Gi    10Gi   309Gi     4%    404k  3.2G    0%   /"))
            XCTAssertEqual(answer.value, "309")
            XCTAssertEqual(answer.unit, "GiB")
            XCTAssertEqual(answer.caption, english ? "free on the startup disk" : "boş alan, başlangıç diski")
            XCTAssertEqual(answer.rows, [.init(label: english ? "Total" : "Toplam", value: "460", unit: "GiB"), .init(label: "Disk", value: "disk3s1s1")])
            XCTAssertFalse("\(answer)".contains("4%"))
            let large = try XCTUnwrap(WorkAnswer.read(.disk, heading + "/dev/disk1s5s1   3.6Ti    14Gi   1.8Ti     1%    553k  4.3G    0%   /"))
            XCTAssertEqual(large.value, english ? "1.8" : "1,8")
            XCTAssertEqual(large.unit, "TiB")
        }
        let full = WorkAnswer.read(.disk, heading + "a very long disk name with spaces   512Mi  512Mi  0Bi  100%  404k  3.2G  0%  /")
        XCTAssertEqual(full?.value, "0")
        XCTAssertEqual(full?.unit, "B")
        XCTAssertEqual(full?.rows.last?.value, "a very long disk name with spaces")
        XCTAssertEqual(WorkAnswer.read(.disk, "Filesystem Size Used Avail Capacity Mounted on\n/dev/disk1s1 466Gi 200Gi 250Gi 45% /")?.value, "250")
        XCTAssertNil(WorkAnswer.read(.disk, heading + "/dev/disk3s1s1   460Gi    10Gi   309Gi     4%    404k  3.2G    0%   /System"))
        XCTAssertNil(WorkAnswer.read(.disk, heading + "/dev/disk3s1s1   460Gi    10Gi   many     4%    404k  3.2G    0%   /"))
        XCTAssertNil(WorkAnswer.read(.disk, heading))
    }

    func testMemoryUsesThePageSizeOfTheMac() throws {
        func output(_ page: Int) -> String {
            """
            Mach Virtual Memory Statistics: (page size of \(page) bytes)
            Pages free:                               5231.
            Pages active:                           378312.
            Pages inactive:                         374461.
            Pages wired down:                       137458.
            "Translation faults":                412345678.
            Pages stored in compressor:             512345.
            Pages occupied by compressor:           101234.
            Swapouts:                                    0.
            """
        }
        try inEachLanguage { english in
            let silicon = try XCTUnwrap(WorkAnswer.read(.vm, output(16384)))
            XCTAssertTrue(silicon.value.isEmpty, "Four equal sizes have no first answer")
            XCTAssertEqual(silicon.rows.map(\.label), english ? ["Active", "Wired", "Compressed", "Free"] : ["Etkin", "Sabit", "Sıkıştırılmış", "Boş"])
            XCTAssertEqual(silicon.rows.map { $0.value + " " + $0.unit }, english ? ["5.8 GiB", "2.1 GiB", "1.5 GiB", "82 MiB"] : ["5,8 GiB", "2,1 GiB", "1,5 GiB", "82 MiB"])
            let intel = try XCTUnwrap(WorkAnswer.read(.vm, output(4096)))
            XCTAssertEqual(intel.rows.first?.value, english ? "1.4" : "1,4")
        }
        XCTAssertNil(WorkAnswer.read(.vm, output(0)))
        XCTAssertNil(WorkAnswer.read(.vm, output(16384).replacingOccurrences(of: "Pages wired down", with: "Pages wired")))
        XCTAssertNil(WorkAnswer.read(.vm, output(16384).replacingOccurrences(of: "5231.", with: "5231")))
    }

    func testCoreCount() {
        inEachLanguage { english in
            let answer = WorkAnswer.read(.cpu, "hw.ncpu: 10")
            XCTAssertEqual(answer?.value, "10")
            // An Intel processor counts its threads, so it may not say cores alone.
            XCTAssertTrue(answer?.caption.hasSuffix(english ? "processor cores" : "işlemci çekirdeği") == true)
            #if arch(x86_64)
            XCTAssertTrue(answer?.caption.hasPrefix(english ? "logical" : "mantıksal") == true)
            #else
            XCTAssertEqual(answer?.caption, english ? "processor cores" : "işlemci çekirdeği")
            #endif
        }
        for wrong in ["hw.ncpu: 0", "hw.ncpu: many", "hw.physicalcpu: 10", "10"] { XCTAssertNil(WorkAnswer.read(.cpu, wrong), wrong) }
    }

    func testBatteryStatesAndADesktopMac() {
        func output(_ rest: String, source: String = "AC Power") -> String { "Now drawing from '\(source)'\n -InternalBattery-0 (id=5570659)\t\(rest) present: true" }
        inEachLanguage { english in
            func check(_ rest: String, _ caption: (String, String), _ left: (String, String)?, line: UInt = #line) {
                let answer = WorkAnswer.read(.power, output(rest))
                XCTAssertEqual(answer?.value, english ? "87%" : "%87", line: line)
                XCTAssertEqual(answer?.caption, english ? caption.1 : caption.0, line: line)
                XCTAssertEqual(answer?.rows, left.map { [.init(label: english ? "Time left" : "Kalan süre", value: english ? $0.1 : $0.0)] } ?? [], line: line)
            }
            check("87%; charging; 0:18 remaining", ("Şarj oluyor", "Charging"), ("18 dk", "18 min"))
            check("87%; discharging; 5:11 remaining", ("Pilden çalışıyor", "On battery"), ("5 sa 11 dk", "5 h 11 min"))
            check("87%; discharging; (no estimate)", ("Pilden çalışıyor", "On battery"), nil)
            check("87%; finishing charge; (no estimate)", ("Şarj oluyor", "Charging"), nil)
            check("87%; charged; 0:00 remaining", ("Dolu", "Full"), nil)
            check("87%; AC attached; not charging", ("Prize bağlı, şarj olmuyor", "Plugged in, not charging"), nil)
            XCTAssertEqual(WorkAnswer.read(.power, "Now drawing from 'AC Power'"),
                           WorkAnswer(value: english ? "No battery" : "Pil yok", caption: english ? "Plugged in" : "Prize bağlı"))
        }
        // A power supply with a battery of its own is not the battery of the Mac.
        for wrong in ["Now drawing from 'UPS Power'\n -Back-UPS ES 700 (id=1234)\t100%; charged; 0:40 remaining present: true", "Now drawing from 'UPS Power'",
                      output("87%; thinking; 0:18 remaining"), output("187%; charging; 0:18 remaining"), output("87%; charging; 0:78 remaining"), "87%"] {
            XCTAssertNil(WorkAnswer.read(.power, wrong), wrong)
        }
    }

    func testAnythingUnexpectedShowsTheOutputItself() {
        for command in WorkLocalCommand.allCases {
            for text in ["", "\n", "command not found", ":", "::::", "0", "%", "up", " up ", "(page size of  bytes)", "Now drawing from '", "a b c d e f"] {
                XCTAssertNil(WorkAnswer.read(command, text), "\(command) \(text)")
            }
            XCTAssertNil(WorkAnswer.read(command, "hw.ncpu: 10\n" + String(repeating: "x: 1\n", count: 4000)), "\(command)")
        }
        XCTAssertNil(WorkAnswer.read(.calendar, CardSamples.calendar), "A calendar is its own picture")
    }

    func testEveryQuestionHasAPlainNameAndKeepsItsCommand() {
        inEachLanguage { english in
            XCTAssertEqual(Set(WorkLocalCommand.allCases.map(\.name)).count, 9)
            XCTAssertEqual(WorkLocalCommand.disk.name, english ? "Disk space" : "Disk alanı")
        }
        XCTAssertEqual(Set(WorkLocalCommand.allCases.map(\.symbol)).count, 9)
        XCTAssertEqual(WorkLocalCommand.allCases.map(\.rawValue), ["date", "uptime", "sw_vers", "uname -m", "df -h /", "vm_stat", "sysctl hw.ncpu", "pmset -g batt", "cal"])
        XCTAssertTrue(WorkLocalCommand.allCases.allSatisfy { $0.executable.hasPrefix("/") && $0.executable.hasSuffix($0.rawValue.split(separator: " ")[0]) })
    }

    func testOutputIsAsLargeAsTheCardAllows() {
        func size(_ columns: Int, _ lines: Int) -> CGFloat? {
            let page = WorkOutputPage.fit(columns: columns, lines: lines)
            return page.fits ? page.points : nil
        }
        XCTAssertEqual(size(20, 1), 20)
        XCTAssertEqual(size(20, 8), 20)
        XCTAssertEqual(size(29, 1), 16)
        XCTAssertEqual(size(20, 14), 12)
        XCTAssertNil(size(20, 25))
        for lines in [1, 8, 25] {
            XCTAssertNil(size(45, lines))
            XCTAssertNil(size(90, lines))
        }
        XCTAssertEqual(WorkOutputPage.fit(columns: 90, lines: 25).points, 12, "Never smaller, the output scrolls instead")
        for columns in 1...90 {
            for lines in 1...25 {
                let page = WorkOutputPage.fit(columns: columns, lines: lines)
                XCTAssertTrue((12...20).contains(page.points))
                guard page.fits else { continue }
                XCTAssertLessThanOrEqual(CGFloat(columns) * page.points * 0.602, 288)
                XCTAssertLessThanOrEqual(CGFloat(lines) * page.points * 1.2, 208)
            }
        }
    }

    func testOutputKeepsItsColumns() {
        let calendar = WorkOutputPage(CardSamples.calendar)
        XCTAssertEqual(calendar.points, 20)
        XCTAssertTrue(calendar.fits)
        XCTAssertEqual(calendar.text, CardSamples.calendar)
        XCTAssertEqual(WorkOutputPage("a\tb  \nabcdefghi\tc\r\n").text, "a       b\nabcdefghi       c\n")
        XCTAssertFalse(WorkOutputPage(String(repeating: "x", count: 90)).fits)
    }
}
