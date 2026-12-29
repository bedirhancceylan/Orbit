import XCTest
@testable import Desk

final class CodexExecutableTests: XCTestCase {
    private func scratch() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: folder) }
        return folder
    }

    func testFixedInstallLocationsDoNotUseAnAccountDirectory() throws {
        let home = try scratch()
        let paths = CodexExecutable.standaloneCandidates(home: home).map(\.path)
        XCTAssertTrue(paths.contains("/Applications/Codex.app/Contents/Resources/codex"))
        XCTAssertTrue(paths.contains(home.path + "/Applications/Codex.app/Contents/Resources/codex"))
        XCTAssertTrue(paths.contains(home.path + "/.local/bin/codex"))
        XCTAssertTrue(paths.contains("/opt/homebrew/bin/codex"))
        XCTAssertTrue(paths.contains("/usr/local/bin/codex"))
        XCTAssertTrue(paths.allSatisfy { $0.hasSuffix("/codex") && !$0.contains("/.codex/") })
    }

    func testBundledChatGPTCLIIsConsideredAfterBothCodexApps() throws {
        let home = try scratch()
        let paths = CodexExecutable.standaloneCandidates(home: home).map(\.path)
        let codex = "/Applications/Codex.app/Contents/Resources/codex"
        let chatGPT = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
        XCTAssertEqual(Array(paths.prefix(4)), [codex, home.path + codex, chatGPT, home.path + chatGPT])
    }

    func testExtensionDiscoveryUsesNativeVersionAndNumericOrder() throws {
        #if arch(arm64)
        let platform = "arm64", foreign = "x64", binary = "macos-aarch64"
        #else
        let platform = "x64", foreign = "arm64", binary = "macos-x86_64"
        #endif
        let root = try scratch()
        let older = "openai.chatgpt-26.9.45"
        let newer = "openai.chatgpt-26.1218.51550-darwin-" + platform
        for name in [older, newer, "openai.chatgpt-28.0.0-darwin-" + foreign, "openai.chatgpt-28.0.0-linux-arm64",
                     "openai.chatgpt-30..0", "openai.chatgpt-30.0.0-copy", "others.chatgpt-99.0.0"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: false)
        }
        let urls = CodexExecutable.extensionCandidates(in: root)
        XCTAssertEqual(urls.map(\.path), [newer, older].map { root.path + "/" + $0 + "/bin/" + binary + "/codex" })
        XCTAssertNil(CodexExecutable.validated(try XCTUnwrap(urls.first)))
    }

    func testRejectsRemoteFilesAndUnsignedLaunchersIncludingSymlinks() throws {
        let root = try scratch()
        let script = root.appendingPathComponent("codex")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let alias = root.appendingPathComponent("other")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: script)
        XCTAssertNil(CodexExecutable.validated(root))
        XCTAssertNil(CodexExecutable.validated(script))
        XCTAssertNil(CodexExecutable.validated(alias))
        XCTAssertNil(CodexExecutable.validated(try XCTUnwrap(URL(string: "https://example.invalid/codex"))))
        XCTAssertNil(CodexExecutable.validated(try XCTUnwrap(URL(string: "file://example.invalid/bin/codex"))))
    }
}
