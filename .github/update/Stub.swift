// A stand-in for Orbit on a disposable Mac. The old one starts the real updater, the
// new one behaves the way its Info.plist says: well, slowly, or badly.
import AppKit

final class Stub: NSObject, NSApplicationDelegate {
    let info = Bundle.main.infoDictionary ?? [:], files = FileManager.default
    func note(_ text: String) {
        let line = "\(info["CFBundleVersion"] ?? "?") \(text)\n"
        if let file = FileHandle(forWritingAtPath: "/tmp/orbit-stub.log") { file.seekToEndOfFile(); file.write(Data(line.utf8)); try? file.close() }
        else { try? Data(line.utf8).write(to: URL(fileURLWithPath: "/tmp/orbit-stub.log")) }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        note("starts")
        switch info["Behaviour"] as? String {
        case "crash": abort()
        case "crash-once":
            if !files.fileExists(atPath: "/tmp/orbit-crashed") { files.createFile(atPath: "/tmp/orbit-crashed", contents: nil); abort() }
        case "crash-later": DispatchQueue.main.asyncAfter(deadline: .now() + 2) { abort() }
        case "slow": Thread.sleep(forTimeInterval: 22)
        case "slow-after": DispatchQueue.main.async { Thread.sleep(forTimeInterval: 22) }
        default: break
        }
        note("ready")
        if info["Behaviour"] as? String != "mute" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
                UserDefaults.standard.set(Int(info["CFBundleVersion"] as? String ?? ""), forKey: "Orbit.Release.Stands")
                note("stands")
            }
        }
        guard let folder = try? String(contentsOfFile: "/tmp/orbit-go", encoding: .utf8) else { return }
        try? files.removeItem(atPath: "/tmp/orbit-go")
        let task = Process()
        task.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/OrbitRelease")
        task.currentDirectoryURL = URL(fileURLWithPath: folder, isDirectory: true)
        task.arguments = ["--github"]
        files.createFile(atPath: "/tmp/orbit-updater.log", contents: nil)
        let words = FileHandle(forWritingAtPath: "/tmp/orbit-updater.log") ?? .nullDevice
        task.standardOutput = words
        task.standardError = words
        task.terminationHandler = { [weak self] task in self?.note("updater ended \(task.terminationStatus)") }
        do { try task.run() } catch { note("updater did not start") }
    }
    func applicationWillTerminate(_ notification: Notification) { note("closes") }
}
let app = NSApplication.shared, stub = Stub()
app.setActivationPolicy(.accessory)
app.delegate = stub
app.run()
