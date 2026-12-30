import Foundation
import Security

/// Call off the main thread, immediately before launching. Never consult a
/// widget option, a login shell, PATH, or the user's Codex account directory.
enum CodexExecutable {
    #if arch(arm64)
    private static let arch = "arm64"
    private static let cpu = "aarch64"
    #else
    private static let arch = "x64"
    private static let cpu = "x86_64"
    #endif

    static func locate() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        for candidate in standaloneCandidates(home: home) {
            if let url = validated(candidate) { return url }
        }
        for editor in [".vscode", ".vscode-insiders"] {
            let root = home.appendingPathComponent(editor + "/extensions", isDirectory: true)
            for candidate in extensionCandidates(in: root) {
                if let url = validated(candidate) { return url }
            }
        }
        return nil
    }

    static func standaloneCandidates(home: URL) -> [URL] {
        let app = "Applications/Codex.app/Contents/Resources/codex"
        let chatGPT = "Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
        var urls = [URL(fileURLWithPath: "/" + app, isDirectory: false),
                    home.appendingPathComponent(app, isDirectory: false),
                    URL(fileURLWithPath: "/" + chatGPT, isDirectory: false),
                    home.appendingPathComponent(chatGPT, isDirectory: false)]
        // npm's bin/codex can point to a JavaScript launcher. Locate the native
        // package directly instead of running any script or interpreting its text.
        for prefix in [URL(fileURLWithPath: "/opt/homebrew", isDirectory: true),
                       URL(fileURLWithPath: "/usr/local", isDirectory: true),
                       home.appendingPathComponent(".local", isDirectory: true)] {
            let packages = "lib/node_modules/@openai"
            let binary = "vendor/\(cpu)-apple-darwin/codex/codex"
            for path in ["bin/codex", "\(packages)/codex/\(binary)",
                         "\(packages)/codex/node_modules/@openai/codex-darwin-\(arch)/\(binary)",
                         "\(packages)/codex-darwin-\(arch)/\(binary)"] {
                urls.append(prefix.appendingPathComponent(path, isDirectory: false))
            }
        }
        return urls
    }

    static var architecture: String { arch }

    static func extensionCandidates(in root: URL) -> [URL] {
        extensionCandidates(in: root, prefix: "openai.chatgpt-", binary: "bin/macos-" + cpu + "/codex")
    }

    static func extensionCandidates(in root: URL, prefix: String, binary: String) -> [URL] {
        let suffix = "-darwin-" + arch
        guard root.isFileURL, let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return [] }
        return names.filter { name in
            guard name.hasPrefix(prefix) else { return false }
            let version = name.dropFirst(prefix.count).dropLast(name.hasSuffix(suffix) ? suffix.count : 0)
            let parts = version.split(separator: ".", omittingEmptySubsequences: false)
            return parts.count == 3 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }
        }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }
            .map { root.appendingPathComponent($0 + "/" + binary, isDirectory: false) }
    }

    private static let requirement = signature(identifier: "codex", team: "2DC432GLL2")

    static func signature(identifier: String, team: String) -> SecRequirement? {
        let expression = """
        identifier "\(identifier)" and anchor apple generic and
        certificate 1[field.1.2.840.113635.100.6.2.6] exists and
        certificate leaf[field.1.2.840.113635.100.6.1.13] exists and
        certificate leaf[subject.OU] = "\(team)"
        """
        var value: SecRequirement?
        guard SecRequirementCreateWithString(expression as CFString, [], &value) == errSecSuccess else { return nil }
        return value
    }

    static func validated(_ candidate: URL) -> URL? { signed(candidate, by: requirement) }

    static func signed(_ candidate: URL, by requirement: SecRequirement?) -> URL? {
        guard candidate.isFileURL, candidate.host?.isEmpty != false, let requirement else { return nil }
        let url = candidate.resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isExecutableKey, .volumeIsLocalKey]),
              values.isRegularFile == true, values.isExecutable == true, values.volumeIsLocal == true else { return nil }
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate).union(.noNetworkAccess)
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else { return nil }
        return url
    }
}
