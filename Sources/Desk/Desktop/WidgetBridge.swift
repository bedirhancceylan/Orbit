import AppKit
import Combine
import WidgetKit
import notify

/// Keeps the small file of the system widgets current and listens to their
/// buttons. It writes only when one of them would look different.
@MainActor final class WidgetBridge {
    let file: URL
    private(set) var feed: WidgetFeed?
    private var tokens: [Int32] = [], orders: [WidgetOrder] = [], call: Int32 = NOTIFY_TOKEN_INVALID
    private let reload: (SystemWidget) -> Void
    var obey: (WidgetOrder) -> Void = { _ in }
    var readings: AnyCancellable?

    /// Nothing in a build without the widgets.
    convenience init?(beside layout: URL) {
        guard let plugins = Bundle.main.builtInPlugInsURL,
              FileManager.default.fileExists(atPath: plugins.appendingPathComponent("OrbitWidgets.appex").path) else { return nil }
        self.init(folder: layout.deletingLastPathComponent().appendingPathComponent("Widgets", isDirectory: true)) {
            WidgetCenter.shared.reloadTimelines(ofKind: $0.rawValue)
        }
    }
    init(folder: URL, reload: @escaping (SystemWidget) -> Void) {
        file = folder.appendingPathComponent(WidgetFeed.file)
        self.reload = reload
        notify_register_dispatch(WidgetOrder.call, &call, .main) { [weak self] _ in MainActor.assumeIsolated { self?.answer() } }
    }
    deinit { (tokens + [call]).forEach { notify_cancel($0) } }

    func publish(_ next: WidgetFeed) {
        let old = feed?.at(next.written), changed = SystemWidget.allCases.filter { !$0.same(old, next) }
        guard !changed.isEmpty, let data = next.data(), data.count <= WidgetFeed.limit, write(data) else { return }
        feed = next
        listen(WidgetOrder.all(next))
        changed.forEach(reload)
    }
    /// A new date on the file tells a widget that Orbit is there.
    private func answer() { try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path) }
    /// The last words before Orbit quits.
    func leave() {
        guard var last = feed else { return }
        last.closed = true
        publish(last)
    }
    private func write(_ data: Data) -> Bool {
        let files = FileManager.default, folder = file.deletingLastPathComponent()
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: file, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch { return false }
    }
    /// Only names that the last picture offers are heard at all.
    private func listen(_ next: [WidgetOrder]) {
        guard next != orders else { return }
        tokens.forEach { notify_cancel($0) }
        orders = next
        tokens = next.compactMap { order in
            var token: Int32 = NOTIFY_TOKEN_INVALID
            let status = notify_register_dispatch(order.name, &token, .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.obey(order) }
            }
            return status == NOTIFY_STATUS_OK ? token : nil
        }
    }
}
