import XCTest
@testable import Desk

/// The processes of the Git card, with a script in the place of git.
final class WorkGitProcessTests: XCTestCase {
    /// A tool that writes down how it was called. While its disk is dead it gives no answer.
    private final class Tool {
        let root: URL
        var path: String { root.appendingPathComponent("git").path }
        private var dead: String { path + ".dead" }
        init(deaf: Bool = false, child: Bool = false) throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let script = """
            #!/bin/sh
            echo "$*" >> "$0.calls"
            \(deaf ? "trap '' TERM" : "")
            \(child ? "sleep 20 &" : "")
            while [ -e "$0.dead" ]; do sleep 0.05; done
            echo "# branch.head main"
            """
            try Data(script.utf8).write(to: URL(fileURLWithPath: path))
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }
        var calls: [String] { ((try? String(contentsOfFile: path + ".calls", encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
        func die() { _ = FileManager.default.createFile(atPath: dead, contents: nil) }
        func live() { try? FileManager.default.removeItem(atPath: dead) }
        func started(_ count: Int) async { for _ in 0..<400 where calls.count < count { try? await Task.sleep(for: .milliseconds(10)) } }
        deinit {
            live()
            try? FileManager.default.removeItem(at: root)
        }
    }
    @MainActor private final class Late { var count = 0 }
    private let fixed = "--no-pager --no-optional-locks -c core.fsmonitor=false -c core.untrackedCache=false -c core.hooksPath=/dev/null -c protocol.allow=never -C "

    func testAHealthyRepositoryIsAskedTheSameTwoThings() async throws {
        let tool = try Tool(), reader = await WorkGitCommand.reader(tool.path), folder = "/Ders/Proje adı"
        let status = await reader.read(WorkGitCommand.status.look(in: folder)), log = await reader.read(WorkGitCommand.log.look(in: folder))
        XCTAssertEqual(tool.calls, [fixed + folder + " status --ignore-submodules=all --porcelain=v2 --branch",
                                    fixed + folder + " log --no-show-signature -4 --format=%h %s"])
        for output in [status, log] {
            XCTAssertEqual(output?.ok, true)
            XCTAssertEqual(output?.text, "# branch.head main")
            XCTAssertEqual(output?.late, false)
        }
    }
    /// A process that hears no end stands for one that hangs in the kernel on a dead share.
    func testARepositoryHasOneProcessAlsoWhenItCannotBeEnded() async throws {
        let tool = try Tool(deaf: true), reader = await WorkGitCommand.reader(tool.path, seconds: 0.2, grace: 60)
        tool.die()
        let status = WorkGitCommand.status.look(in: "/Volumes/Okul/orbit"), log = WorkGitCommand.log.look(in: "/Volumes/Okul/orbit")
        for _ in 0..<5 {
            let look = Task { await reader.read(status) }
            await tool.started(1)
            try await Task.sleep(for: .milliseconds(100))
            look.cancel()
            let left = await look.value
            XCTAssertNil(left)
        }
        // Long after its time, and the other question of the same repository waits as well.
        let back = Task { await reader.read(status) }, other = Task { await reader.read(log) }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(tool.calls.count, 1)
        // Another repository does not wait, not even on the same share.
        let far = Task { await reader.read(WorkGitCommand.status.look(in: "/Volumes/Okul/diger")) }
        await tool.started(2)
        XCTAssertEqual(tool.calls.count, 2)
        tool.live()
        let found = await back.value, lines = await other.value
        _ = await far.value
        XCTAssertEqual(found?.text, "# branch.head main", "The later look takes the result of the first one")
        XCTAssertEqual(lines?.ok, true)
        XCTAssertEqual(tool.calls.count, 3)
    }
    func testAProcessWithoutAnAnswerIsEndedAndTheNextLookFindsTheRepository() async throws {
        for deaf in [false, true] {
            let tool = try Tool(deaf: deaf), reader = await WorkGitCommand.reader(tool.path, seconds: 0.2, grace: 0.2), start = Date()
            tool.die()
            let look = WorkGitCommand.status.look(in: "/Volumes/Okul/orbit")
            let output = await reader.readWhenBack(look, late: {}, empty: { !$0.ok })
            XCTAssertLessThan(Date().timeIntervalSince(start), 3)
            XCTAssertEqual(output?.ok, false)
            XCTAssertEqual(output?.late, true)
            XCTAssertEqual(tool.calls.count, 1, "It is not asked again at once")
            XCTAssertEqual(WorkGitTrouble(try XCTUnwrap(output), folder: "/Volumes/Okul/orbit"), .unreachable)
            tool.live()
            let next = await reader.read(look)
            XCTAssertEqual(next?.ok, true)
        }
    }
    /// A filter that a repository names, for example. It keeps the pipe open after the process that it belonged to.
    func testAChildThatIsLeftBehindDoesNotHoldTheRepository() async throws {
        let tool = try Tool(child: true), reader = await WorkGitCommand.reader(tool.path, seconds: 0.2, grace: 0.2), start = Date()
        let look = WorkGitCommand.status.look(in: "/Ders/orbit"), healthy = await reader.read(look)
        XCTAssertEqual(healthy?.ok, true)
        XCTAssertEqual(healthy?.text, "# branch.head main")
        tool.die()
        let ended = await reader.read(look)
        XCTAssertEqual(ended?.late, true)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10, "The child lives for twenty seconds")
    }
    /// The kernel lets go of the process only when the share is back. Then nobody waits for the next minute.
    func testAHeldProcessIsSaidOnceAndAskedAgainWhenItIsGone() async throws {
        let tool = try Tool(), late = await Late()
        // The limit of this reader lies far behind its patience, like an end that is not heard.
        let reader = await DiskReader<WorkOutput>(patience: 0.2, gate: WorkGitCommand.folder) { _ in
            let output = WorkOutput.read(tool.path, ["status"], seconds: 0.6)
            tool.live()
            return output
        }
        tool.die()
        let found = await reader.readWhenBack("status /Volumes/Okul/orbit", late: { late.count += 1 }, empty: { !$0.ok })
        let said = await late.count
        XCTAssertEqual(said, 1)
        XCTAssertEqual(found?.ok, true)
        XCTAssertEqual(tool.calls.count, 2)
    }
    /// Without the Xcode tools a call of git opens a window of macOS, each time that the card comes into sight.
    func testGitIsNotCalledWithoutTheDeveloperTools() async throws {
        let tool = try Tool(), reader = await WorkGitCommand.reader(tool.path, installed: { false })
        let output = await reader.read(WorkGitCommand.status.look(in: "/Ders/orbit"))
        XCTAssertEqual(tool.calls, [])
        XCTAssertEqual(WorkGitTrouble(try XCTUnwrap(output), folder: "/Ders/orbit"), .missing)
    }
    func testTheDeveloperToolsAreFoundWithoutCallingGit() throws {
        let manager = FileManager.default, root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root.appendingPathComponent("usr/bin"), withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        func script(_ name: String, _ text: String) throws -> String {
            let file = root.appendingPathComponent(name)
            try Data(("#!/bin/sh\n" + text + "\n").utf8).write(to: file)
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            return file.path
        }
        let found = try script("found", "echo \"\(root.path)\"")
        XCTAssertFalse(WorkGitCommand.installed(found), "The folder is named, but its git has gone")
        _ = try script("usr/bin/git", "echo called > \"\(root.path)/called\"")
        XCTAssertTrue(WorkGitCommand.installed(found))
        XCTAssertFalse(manager.fileExists(atPath: root.path + "/called"))
        XCTAssertFalse(WorkGitCommand.installed(try script("none", "echo \"\(root.path)\"; exit 2")))
        XCTAssertFalse(WorkGitCommand.installed(root.path + "/nothing"))
    }
    func testWhatTheCardSaysAboutAFolder() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.snapshot = OrbitFormat(choice: .turkish)
        func trouble(_ text: String, late: Bool, _ folder: String) -> WorkGitTrouble {
            .init(WorkOutput(ok: false, text: text, truncated: false, late: late), folder: folder)
        }
        XCTAssertEqual(trouble("", late: true, "/Volumes/Okul/orbit"), .unreachable)
        XCTAssertEqual(trouble("fatal: cannot change to '/Volumes/Okul/orbit': No such file or directory", late: false, "/Volumes/Okul/orbit"), .unreachable)
        XCTAssertEqual(trouble("fatal: not a git repository", late: false, "/Volumes/Okul/orbit"), .unreadable)
        // A huge repository on this Mac is there, it only takes too long.
        XCTAssertEqual(trouble("", late: true, "/Ders/orbit"), .unreadable)
        XCTAssertEqual(trouble("xcrun: error: invalid active developer path (/Library/Developer/CommandLineTools)", late: false, "/Ders/orbit"), .missing)
        XCTAssertEqual(WorkGitTrouble.missing.message, "Xcode komut satırı araçları gerekli.")
        XCTAssertEqual(WorkGitTrouble.unreachable.message, "Klasöre ulaşılamıyor.")
        XCTAssertEqual(WorkGitTrouble.unreadable.message, "Depo okunamadı.")
        XCTAssertEqual(WorkGitCommand.folder(WorkGitCommand.log.look(in: "/Ders/İki ad")), "/Ders/İki ad")
    }
}
