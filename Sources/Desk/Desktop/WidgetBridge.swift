import AppKit
import Combine
import WidgetKit
import notify

/// Keeps the small file of the system widgets current and listens to their
/// buttons. It writes only when one of them would look different.
@MainActor final class WidgetBridge {
    let file: URL
    private(set) var feed: WidgetFeed?
    /// The last one without a cover, only in memory. It keeps readings that the file must not hold now.
    private(set) var uncovered: WidgetFeed?
    /// What the last run of Orbit has left behind.
    let remembered: WidgetFeed?
    private var tokens: [Int32] = [], orders: [WidgetOrder] = [], call: Int32 = NOTIFY_TOKEN_INVALID
    private let reload: (SystemWidget) -> Void, rename: () -> Void
    var obey: (WidgetOrder) -> Void = { _ in }
    var readings: AnyCancellable?, travels: AnyCancellable?
    /// The widget whose button Orbit answers right now. macOS draws the widgets of
    /// one app one after the other, so this one goes first and the others wait.
    var pressed: SystemWidget?
    var patience = 0.6
    /// Puts the bytes in their place. A test can let the disk refuse.
    var store: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    private var waiting: [SystemWidget] = []

    /// Nothing in a build without the widgets.
    convenience init?(beside layout: URL) {
        guard let plugins = Bundle.main.builtInPlugInsURL,
              FileManager.default.fileExists(atPath: plugins.appendingPathComponent("OrbitWidgets.appex").path) else { return nil }
        self.init(folder: layout.deletingLastPathComponent().appendingPathComponent("Widgets", isDirectory: true),
                  rename: { WidgetCenter.shared.invalidateConfigurationRecommendations() }) { WidgetCenter.shared.reloadTimelines(ofKind: $0.rawValue) }
    }
    init(folder: URL, rename: @escaping () -> Void = {}, reload: @escaping (SystemWidget) -> Void) {
        file = folder.appendingPathComponent(WidgetFeed.file)
        remembered = WidgetFeed.read(try? Data(contentsOf: file))
        self.reload = reload
        self.rename = rename
        notify_register_dispatch(WidgetOrder.call, &call, .main) { [weak self] _ in MainActor.assumeIsolated { self?.answer() } }
    }
    deinit { (tokens + [call]).forEach { notify_cancel($0) } }

    func publish(_ next: WidgetFeed) {
        let old = feed?.at(next.written), changed = SystemWidget.allCases.filter { !$0.same(old, next) }
        guard !changed.isEmpty, let data = next.data(), data.count <= WidgetFeed.limit else { return }
        guard write(data) else {
            // A full disk still lets a file go. What has to be covered now must not stay in sight.
            if next.covered != nil { withdraw() }
            return
        }
        let known = feed ?? remembered, renamed = known?.language != next.language || known?.english != next.english
        feed = next
        if next.covered == nil { uncovered = next }
        listen(WidgetOrder.all(next))
        // The names in the gallery follow the language of Orbit too.
        if renamed { rename() }
        guard let pressed else { redraw(changed); return }
        redraw(changed.filter { $0 == pressed })
        waiting = SystemWidget.allCases.filter { waiting.contains($0) || $0 != pressed && changed.contains($0) }
        guard !waiting.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + patience) { [weak self] in MainActor.assumeIsolated { self?.catchUp() } }
    }
    private func catchUp() {
        let late = waiting
        waiting = []
        redraw(late)
    }
    /// A new date on the file tells a widget that Orbit is there.
    private func answer() { try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path) }
    /// The last words before Orbit quits, with the last state if it is known.
    func leave(_ last: WidgetFeed? = nil) {
        guard var last = last ?? feed?.at(.now) else { return }
        // Nothing runs without Orbit.
        last.session?.ends = nil
        last.closed = true
        publish(last)
        catchUp()
    }
    /// Orbit asks for a password now. Nothing may stay in sight until then.
    func clear() {
        uncovered = nil
        withdraw()
    }
    /// The widgets are empty until the next state can be written.
    private func withdraw() {
        let shown = feed != nil || FileManager.default.fileExists(atPath: file.path)
        try? FileManager.default.removeItem(at: file)
        feed = nil
        waiting = []
        listen([])
        if shown { redraw(SystemWidget.allCases) }
    }
    func redraw(_ kinds: [SystemWidget]) { kinds.forEach(reload) }
    private func write(_ data: Data) -> Bool {
        let files = FileManager.default, folder = file.deletingLastPathComponent()
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try store(data, file)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch { return false }
    }
    private func hear(_ order: WidgetOrder) {
        pressed = order.widget
        defer { pressed = nil }
        obey(order)
    }
    /// Only names that the last picture offers are heard at all.
    private func listen(_ next: [WidgetOrder]) {
        guard next != orders else { return }
        tokens.forEach { notify_cancel($0) }
        orders = next
        tokens = next.compactMap { order in
            var token: Int32 = NOTIFY_TOKEN_INVALID
            let status = notify_register_dispatch(order.name, &token, .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.hear(order) }
            }
            return status == NOTIFY_STATUS_OK ? token : nil
        }
    }
}
