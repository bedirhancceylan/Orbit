import AppKit

@main
struct Entry {
    @MainActor static func main() {
        let app = NSApplication.shared
        if CommandLine.arguments.dropFirst().first == "--visual-check" {
            app.setActivationPolicy(.accessory)
            do { try VisualCheck.run() }
            catch { print(error); exit(1) }
            return
        }
        let delegate = Desktop()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
