import AppKit
import UserNotifications

/// A per-user LaunchAgent. Only an explicit setup can ask for notification
/// permission. Checks never need Documents access, a bookmark or Git credentials.
@main @MainActor
struct Agent {
    static let runtime = URL.applicationSupportDirectory.appendingPathComponent("Orbit Developer Update")
    static let installed = runtime.appendingPathComponent("Orbit Developer Update.app")

    static func message(_ text: String) {
        let alert = NSAlert()
        alert.messageText = "Orbit Developer Update"
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    static func notify() async {
        let file = runtime.appendingPathComponent("notification.txt")
        guard let bytes = try? Data(contentsOf: file), bytes.count <= 2048,
              let text = String(data: bytes, encoding: .utf8) else { return }
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = "Orbit Developer Update"
        content.body = text
        do {
            try await center.add(UNNotificationRequest(identifier: "orbit.update.status", content: content, trigger: nil))
            if try Data(contentsOf: file) == bytes { try FileManager.default.removeItem(at: file) }
        } catch { /* Keep the pending status for the next check. */ }
    }

    static func run() async throws -> Int32 {
        let args = Array(CommandLine.arguments.dropFirst())
        let local = Bundle.main.bundleURL.standardizedFileURL.path == installed.standardizedFileURL.path
        guard Bundle.main.bundleIdentifier == "local.kiyi.desktop.developer-update",
              args.isEmpty || args == ["--setup"] || (local && args == ["--check"]) else { return 64 }
        let check = args == ["--check"]
        let status = runtime.appendingPathComponent("status.txt")
        if local && args.isEmpty {
            message((try? String(contentsOf: status, encoding: .utf8)) ?? "İlk denetim henüz tamamlanmadı.")
            return 0
        }
        guard check || !local else { return 64 }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        p.arguments = ["-I", Bundle.main.resourceURL!.appendingPathComponent("runner.py").path,
                       check ? "check" : "setup"]
        p.currentDirectoryURL = Bundle.main.bundleURL
        try p.run()
        let result = await Task.detached { p.waitUntilExit(); return p.terminationStatus }.value
        if check {
            if result != 75 { await notify() }
        } else if result == 0 {
            let center = UNUserNotificationCenter.current()
            if await center.notificationSettings().authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert])
            }
            message("Güncelleme görevi kaydedildi. İlk denetim ayrı çalışır. Durumu görmek için kurulu yardımcıyı açabilirsin.\n\n" + status.path)
        } else {
            message((try? String(contentsOf: runtime.appendingPathComponent("setup-error.txt"), encoding: .utf8))
                ?? "Kurulum tamamlanmadı. Uygulamalar ve kullanıcı klasörü izinlerini kontrol et.")
        }
        return result
    }

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do { exit(try await run()) }
            catch {
                if !CommandLine.arguments.contains("--check") { message(error.localizedDescription) }
                exit(1)
            }
        }
        app.run()
    }
}
