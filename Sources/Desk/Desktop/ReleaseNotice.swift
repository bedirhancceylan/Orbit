import AppKit
import SwiftUI

/// "Later" is remembered for a day, whatever is published in the meantime.
struct ReleasePause: Equatable {
    static let key = "Orbit.Release.Later", length: TimeInterval = 24 * 3600

    static func start(_ defaults: UserDefaults = .standard, now: Date = .now) {
        defaults.set((now + length).timeIntervalSinceReferenceDate, forKey: key)
    }
    static func end(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
    /// A clock that was set back must not silence updates for years.
    static func active(_ defaults: UserDefaults = .standard, now: Date = .now) -> Bool {
        let end = defaults.double(forKey: key) - now.timeIntervalSinceReferenceDate
        return end > 0 && end <= length
    }
}

@MainActor final class ReleaseNoticeModel: ObservableObject {
    enum Subject: Equatable { case offer(String), updated(String), waiting(String), failed(String) }
    enum News: Equatable { case closed, loading, unavailable, shown([ReleaseNews.Entry]) }
    @Published var subject: Subject
    @Published var news = News.closed
    @Published var entered = false
    var hovering = false
    init(_ subject: Subject) { self.subject = subject }
}

private final class ReleaseNoticePanel: NSPanel {
    let model: ReleaseNoticeModel
    var later: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { later?() }

    init(_ model: ReleaseNoticeModel, area: CGRect) {
        self.model = model
        super.init(contentRect: CGRect(x: area.maxX - 356, y: area.maxY - 176, width: 340, height: 160),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    }

    /// Grows downwards from the corner of the screen.
    func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0, abs(frame.height - size.height) > 0.5 else { return }
        let next = CGRect(x: frame.maxX - size.width, y: frame.maxY - size.height, width: size.width, height: size.height)
        setFrame(next, display: true, animate: false)
        invalidateShadow()
    }

    /// Goes back to the edge it came from and takes no click meanwhile. A panel with the keys gives them back at once.
    func leave() {
        guard !isKeyWindow, isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { end(); return }
        ignoresMouseEvents = true
        // The shadow belongs to the window and would stay where the card was.
        hasShadow = false
        model.entered = false
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(CardLook.Pace.change.rawValue))
            self.end()
        }
    }
    private func end() {
        orderOut(nil)
        contentView = nil
        close()
    }
}

struct ReleaseNoticeView: View {
    @ObservedObject var desk: Desktop
    @ObservedObject var model: ReleaseNoticeModel
    let resize: (CGSize) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var updated: Bool {
        guard case .updated = model.subject else { return false }
        return true
    }
    /// It comes from the edge of the screen a little slower than it goes back.
    private var passage: Animation? {
        reduced ? Animation.easeOut(duration: CardLook.Pace.press.rawValue) : CardLook.motion(model.entered ? .arrive : .change, reduced: false)
    }
    private var working: Bool { desk.releaseState?.installing == true || desk.releaseActivity != nil }
    private var title: String {
        switch model.subject {
        case .offer: return orbitText("Yeni sürüm mevcut", "Update available")
        case .updated: return orbitText("Orbit güncellendi", "Orbit is updated")
        case .waiting: return orbitText("Güncelleme bekliyor", "The update is waiting")
        case .failed: return orbitText("Güncelleme kurulamadı", "The update was not installed")
        }
    }
    private var detail: String {
        switch model.subject {
        case .offer:
            return orbitText("Orbit’in yeni sürümü indirilmeye hazır. Yeni özellikleri ve iyileştirmeleri keşfet.",
                             "A new version of Orbit is ready to download. See what is new and improved.")
        case .updated: return orbitText("Kartların ve sayaçların kaldığı yerden devam ediyor.", "Your cards and counters continue where they were.")
        case .waiting(let reason), .failed(let reason): return reason
        }
    }
    private var number: String? {
        switch model.subject {
        case .offer(let number), .updated(let number): return number
        case .waiting, .failed: return nil
        }
    }

    var body: some View {
        let style = ShellStyle(scheme)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(nsImage: OrbitMark.icon).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title).font(ShellStyle.section).lineLimit(1)
                        if updated { check(style) }
                    }
                    Text(detail).font(ShellStyle.note).foregroundStyle(style.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !working {
                    Button { desk.dismissReleaseNotice(later: true) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .medium)) }
                        .buttonStyle(ShellButton(.icon)).frame(width: 24, height: 24)
                        .help(close).accessibilityLabel(close)
                }
            }
            list(style)
            if working { progress(style) } else { commands(style) }
        }
        .padding(16)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(style.text)
        .background(style.window, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(style.edge))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resize($0) }
        .onHover { model.hovering = $0 }
        .offset(x: model.entered || reduced ? 0 : 36).opacity(model.entered ? 1 : 0)
        .animation(passage, value: model.entered)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Orbit.Update.Notice")
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Draws itself once, when the notice has come. Nothing else says so well that all went right.
    private func check(_ style: ShellStyle) -> some View {
        CheckMark().trim(from: 0, to: model.entered ? 1 : 0)
            .stroke(style.accent, style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .frame(width: 12, height: 10).accessibilityHidden(true)
            .animation(CardLook.motion(.arrive, reduced: reduced)?.delay(0.22), value: model.entered)
    }

    private var close: String {
        if case .offer = model.subject { return orbitText("Daha sonra", "Later") }
        return orbitText("Kapat", "Close")
    }

    @ViewBuilder private func list(_ style: ShellStyle) -> some View {
        switch model.news {
        case .closed: EmptyView()
        case .loading:
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 34)
                .accessibilityLabel(orbitText("Yenilikler alınıyor", "Loading what is new"))
        case .unavailable:
            Text(orbitText("Yenilikler şu an alınamadı.", "What is new could not be loaded.")).font(ShellStyle.note).foregroundStyle(style.warning)
        case .shown(let entries):
            Arriving(ready: true) { run in
                if entries.count > 6 { ScrollView { rows(entries, style, run) }.frame(height: 236) } else { rows(entries, style, run) }
            }
        }
    }

    private func rows(_ entries: [ReleaseNews.Entry], _ style: ShellStyle, _ run: Double) -> some View {
        let seen = min(entries.count, 8)
        return VStack(alignment: .leading, spacing: 8) {
            if entries.isEmpty {
                Text(orbitText("Bu sürüm hataları gideriyor ve Orbit’i hızlandırıyor.", "This version fixes problems and makes Orbit faster."))
            }
            ForEach(Array(entries.enumerated()), id: \.element) { index, entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(style.muted).frame(width: 4, height: 4).offset(y: -2).accessibilityHidden(true)
                    Text(entry.text).fixedSize(horizontal: false, vertical: true)
                }.modifier(ShellWave(run: run, index: index, count: seen))
            }
        }.font(ShellStyle.note).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func progress(_ style: ShellStyle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(desk.releaseActivity ?? ReleaseMenuState.installing.title).font(ShellStyle.action).monospacedDigit()
            GeometryReader { area in
                Capsule().fill(style.control).overlay(alignment: .leading) {
                    Capsule().fill(style.accent)
                        .frame(width: area.size.width * (desk.releaseState?.installing == true ? 1 : desk.releaseProgress ?? 0.03))
                        .animation(CardLook.travel(reduced: reduced), value: desk.releaseProgress)
                }
            }.frame(height: 4)
        }.frame(minHeight: 32).accessibilityElement(children: .combine)
    }

    private func commands(_ style: ShellStyle) -> some View {
        HStack(spacing: 8) {
            if let number { Text(number).font(ShellStyle.note).monospacedDigit().foregroundStyle(style.muted).lineLimit(1) }
            Spacer(minLength: 0)
            if number != nil && (model.news == .closed || model.news == .unavailable) {
                Button(orbitText("Yenilikler", "What’s New")) { desk.showReleaseNews() }.buttonStyle(ShellButton(.secondary))
            }
            switch model.subject {
            case .offer:
                Button(orbitText("Şimdi Güncelle", "Update Now")) { desk.chooseRelease() }.buttonStyle(ShellButton(.primary))
                    .accessibilityIdentifier("Orbit.Update.Now")
            case .updated:
                Button(orbitText("Tamam", "OK")) { desk.dismissReleaseNotice() }.buttonStyle(ShellButton(.primary))
            case .waiting, .failed:
                Button(orbitText("Yeniden dene", "Try Again")) {
                    desk.dismissReleaseNotice()
                    if desk.catalogOffer == nil { desk.checkRelease(manual: true) } else { desk.chooseRelease() }
                }.buttonStyle(ShellButton(.primary))
            }
        }
    }
}

extension Desktop {
    static let releaseNewsKey = "Orbit.Release.News"

    /// A running focus session comes first. The offer waits in the menu and
    /// in the catalog, and the next hourly check brings the notice.
    static func offersRelease(paused: Bool, focused: Bool, busy: Bool, visible: Bool) -> Bool { !paused && !focused && !busy && !visible }

    @MainActor func offerRelease() {
        guard canUpdate, !quitting, let offer = catalogOffer,
              Self.offersRelease(paused: ReleasePause.active(), focused: items.contains { $0.kind.isTimer && $0.timer.running },
                                 busy: admissionWindow != nil || releaseObstacle != nil, visible: releaseNoticePanel != nil) else { return }
        showReleaseNotice(.offer(offer.number))
    }

    @MainActor func showReleaseNotice(_ subject: ReleaseNoticeModel.Subject) {
        guard let area = preferredDisplay?.visibleFrame else { return }
        dismissReleaseNotice()
        let model = ReleaseNoticeModel(subject), panel = ReleaseNoticePanel(model, area: area)
        panel.later = { [weak self] in MainActor.assumeIsolated { self?.dismissReleaseNotice(later: true) } }
        let host = NSHostingView(rootView: ReleaseNoticeView(desk: self, model: model) { [weak panel] in panel?.fit($0) }.environment(\.cardIsLive, true))
        let size = host.fittingSize
        host.sizingOptions = []
        panel.contentView = host
        panel.fit(size)
        releaseNoticePanel = panel
        panel.orderFrontRegardless()
        model.entered = true
        NSAccessibility.post(element: panel, notification: .created)
        Task { @MainActor [weak self, weak panel] in
            // The shadow follows the card once it has faded in.
            try? await Task.sleep(for: .milliseconds(360))
            panel?.invalidateShadow()
            guard case .updated = subject else { return }
            // The good news leaves by itself, but never while someone reads it.
            repeat { try? await Task.sleep(for: .seconds(14)) } while panel?.model.hovering == true || (panel.map { $0.model.news != .closed } ?? false)
            guard let self, let panel, self.releaseNoticePanel === panel else { return }
            self.dismissReleaseNotice()
        }
    }

    @MainActor func dismissReleaseNotice(later: Bool = false) {
        guard let panel = releaseNoticePanel as? ReleaseNoticePanel else { return }
        if later, case .offer = panel.model.subject { ReleasePause.start() }
        releaseNoticePanel = nil
        panel.leave()
    }

    @MainActor func showReleaseNews() {
        guard let model = (releaseNoticePanel as? ReleaseNoticePanel)?.model, model.news != .loading else { return }
        if case .updated = model.subject {
            let news = ReleaseNews.since(releaseNewsBefore, in: ReleaseNews.included)
            model.news = .shown(news.isEmpty ? Array(ReleaseNews.included.prefix(5)) : news)
            return
        }
        guard let build = catalogOffer?.release.build else { return }
        model.news = .loading
        Task { @MainActor in
            do { model.news = .shown(try await ReleaseNews.fetch(build: build)) } catch { model.news = .unavailable }
        }
    }

    /// Remembers which lines this person has had, once per launch.
    @MainActor func rememberReleaseNews(_ defaults: UserDefaults = .standard) {
        releaseNewsBefore = defaults.string(forKey: Self.releaseNewsKey)
        defaults.set(ReleaseNews.included.first?.english, forKey: Self.releaseNewsKey)
    }
}
