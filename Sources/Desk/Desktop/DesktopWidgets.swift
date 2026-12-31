import AppKit
import Combine

extension Desktop {
    @MainActor func startWidgets() {
        guard let bridge = WidgetBridge(beside: file.url) else { return }
        bridge.obey = { [weak self] in self?.obey($0) }
        // New readings, a new day and the first moments after sleep.
        let center = NotificationCenter.default
        bridge.readings = LimitSession.shared.$reading.map { _ in () }.merge(
            with: LimitSession.claude.$reading.map { _ in () }, center.publisher(for: .NSCalendarDayChanged).map { _ in () },
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification).map { _ in () }
        ).receive(on: RunLoop.main).sink { [weak self] in MainActor.assumeIsolated { self?.refreshWidgets() } }
        bridge.travels = center.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main).sink { [weak bridge] _ in
            MainActor.assumeIsolated { bridge?.redraw([.tasks, .limits, .countdown, .day]) }
        }
        widgets = bridge
        refreshWidgets()
        guard let (link, moment) = widgetRequest else { return }
        widgetRequest = nil
        // A long welcome may lie in between. Then nobody expects it any more.
        guard Date.now.timeIntervalSince(moment) < 30 else { return }
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.answer(link) } }
    }
    /// macOS hands over a click on a widget. An order starts a closed Orbit
    /// quietly, a click beside the buttons opens what stands behind the widget.
    @MainActor func answer(_ link: URL) {
        if !hasStarted { widgetRequest = (link, .now) }
        else if let order = WidgetOrder(link: link) { obey(order) }
        else if let kind = SystemWidget(link: link) { open(kind) }
    }
    @MainActor func refreshWidgets() {
        guard let widgets, hasStarted, !quitting, failure == nil else { return }
        widgets.publish(widgetFeed(at: focus.now()))
    }
    /// The last picture before Orbit quits. Its sessions are paused by now, so no
    /// widget goes on counting. An update opens Orbit again at once.
    @MainActor func closeWidgets() {
        guard let widgets, hasStarted, releaseState?.installing != true else { return }
        if asksForPassword { widgets.clear(); return }
        widgets.leave(discardOnQuit || failure != nil ? nil : widgetFeed(at: focus.now()))
    }

    /// The next start of Orbit stands behind a password.
    var asksForPassword: Bool {
        if case .account(let profile) = OrbitAdmission.inspect(file) { return !profile.opensWithoutPassword() }
        return false
    }

    /// The study session that the widgets show: the running one, else the one
    /// that was paused last.
    @MainActor private var widgetSession: Tile? {
        let cards = items.filter { $0.isStudyMode && !$0.studyBreak && !$0.isPreview }
        func last(_ card: Tile) -> Date { card.timer.runID.flatMap { focus.archive.sessions[$0]?.spans.last?.end } ?? .distantPast }
        return cards.first { $0.timer.running } ?? cards.filter { $0.timer.paused }.max { last($0) < last($1) }
    }
    @MainActor private var widgetNova: Tile? {
        let cards = items.filter { $0.inkDesign == .gap && !$0.isPreview }
        return cards.first { current.contains($0.id) } ?? cards.first
    }
    @MainActor private var widgetTasks: Tile? {
        let cards = items.filter { $0.panel == .three && !$0.isPreview }
        return cards.first { current.contains($0.id) } ?? cards.first
    }

    /// The card behind a widget, if there is one.
    @MainActor func card(for kind: SystemWidget) -> Tile? {
        let shown = items.filter { !$0.isPreview }.sorted { current.contains($0.id) && !current.contains($1.id) }
        switch kind {
        case .study: return shown.first { $0.inkDesign == .today }
        case .nova: return widgetNova
        case .tasks: return widgetTasks
        case .limits: return shown.first { $0.inkDesign == .limits || $0.kind == .aiLimits }
        case .countdown:
            // The one whose date the widget shows, else any.
            let now = focus.now(), dated = shown.compactMap { card in widgetTarget(card, at: now).map { (card, $0.date) } }.filter { $0.1 > now }
            return dated.min { $0.1 < $1.1 }?.0 ?? shown.first { $0.kind == .countdown }
        case .day: return shown.first { $0.kind == .day }
        }
    }
    /// A click beside the buttons of a widget opens what stands behind it: the
    /// history of today, the card, or the place in the catalog to add it.
    @MainActor func open(_ kind: SystemWidget) {
        guard !quitting else { return }
        if let admissionWindow { admissionWindow.makeKeyAndOrderFront(nil); return }
        // What is covered does not open by a click beside it either.
        if widgets?.feed?.covers(kind) == true { return }
        if kind == .study { showFocusHistory(on: focus.now()) }
        else if let card = card(for: kind) { if kind == .nova { bringForward(card) } else { show(card) } }
        else {
            tab = .all
            query = kind.title
            show(preserveSelection: true)
        }
    }
    /// A card that lies behind other windows cannot answer there. Its settings
    /// open in front of them.
    @MainActor private func bringForward(_ card: Tile) {
        if panels[card.id]?.occlusionState.contains(.visible) == true { revealInkFocus(card) } else { show(card) }
    }
    /// The name and the date of a countdown card, as the card itself shows them.
    @MainActor private func widgetTarget(_ tile: Tile, at now: Date) -> WidgetFeed.Target? {
        guard tile.kind == .countdown, !tile.isPreview else { return nil }
        let name: String, date: Date
        if tile.panel == .countdown {
            guard let year = Calendar.autoupdatingCurrent.dateInterval(of: .year, for: now)?.end else { return nil }
            date = ClockMath.timestamp(tile.options["pTarget"]).map { Date(timeIntervalSince1970: $0) } ?? year
            name = PersonalDateModel.heading(tile.options["pHeading"] ?? "", target: date, calendar: Calendar(identifier: .gregorian), english: OrbitLanguage.english)
        } else {
            guard tile.panel == nil, let target = ClockDeadline.target(tile.options, now: now, preview: false) else { return nil }
            let title = (tile.options["title"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            name = title.isEmpty ? orbitText("Geri sayım", "Countdown") : title
            date = target
        }
        return .init(title: String(name.prefix(80)), date: date)
    }

    @MainActor func widgetFeed(at now: Date) -> WidgetFeed {
        let archive = focus.report(), palette = focus.palette()
        // "cs 301" and "CS 301" are one topic. The latest spelling stands for both.
        let latest = focus.recentTopics(), spelling = Dictionary(latest.map { (StudyTopic.key($0), $0) }, uniquingKeysWith: { first, _ in first })
        func topic(_ name: String?) -> WidgetFeed.Topic {
            .init(name: name.map { spelling[StudyTopic.key($0)] ?? $0 }, slot: palette[name] ?? palette.preview(name, at: now))
        }
        var feed = WidgetFeed(written: now, language: board.languageChoice, english: OrbitFormat.current.english, zone: archive.timeZone, goal: archive.goal)
        feed.days = StudyPage(now, at: now, archive: archive, live: []).days.map { day in
            .init(start: day.day, pieces: day.pieces.map { .init(topic: topic($0.topic), seconds: $0.seconds) })
        }
        if let tile = widgetSession {
            let name = tile.inkDesign == .gap ? tile.gapTopic(at: now) : StudyTopic.named(tile.label), left = tile.timer.remaining(at: now)
            feed.session = .init(topic: topic(name), ends: tile.timer.running ? now + left : nil, left: left, total: Double(tile.timer.activeDuration),
                                 check: tile.timer.paused && tile.inkDesign == .gap && needsGapReview(tile, at: now) ? true : nil)
        } else if let nova = widgetNova, let name = nova.gapTopic(at: now) {
            // A plain start continues with this topic, so the button says so.
            feed.ready = topic(name)
            feed.readyUntil = nova.gapTopicUntil(now)
        }
        feed.minutes = widgetNova?.options["gapMinutes"].flatMap(Int.init) ?? 25
        feed.recent = latest.prefix(3).map(topic)
        feed.tasks = (widgetTasks?.studyBoard.today(now) ?? []).map {
            // The name of a linked reminder never enters a file of Orbit.
            .init(id: $0.id, title: $0.remoteID == nil ? $0.title : "", course: $0.course, done: $0.finished != nil, own: $0.remoteID == nil)
        }
        feed.limits = [LimitSession.shared, .claude].compactMap { session in
            guard session.connected else { return nil }
            let name = session.provider.name
            guard let reading = session.reading else {
                // An account is read while its card is visible. Until then the last values stay, with their time.
                let old = widgets?.uncovered ?? widgets?.remembered
                return (old?.english == feed.english ? old?.limits.first { $0.name == name } : nil) ?? .init(name: name, windows: [], read: .distantPast)
            }
            return .init(name: name, windows: reading.windows.enumerated().map { .init(title: $1.title(reading.firstIndex + $0), left: $1.remaining, reset: $1.reset) }, read: reading.date)
        }
        // A date of today stays until midnight, so that the widget can say that it has come.
        let today = Calendar.autoupdatingCurrent.startOfDay(for: now)
        feed.targets = Array(items.filter { !$0.covered }.compactMap { widgetTarget($0, at: now) }.filter { $0.date > today }.sorted { $0.date < $1.date }.prefix(6))
        feed.place = card(for: .day)?.options["pZone"].flatMap { TimeZone(identifier: $0) == nil ? nil : $0 }
        feed.cover(coveredWidgets(session: widgetSession, nova: widgetNova, tasks: widgetTasks))
        return feed
    }

    /// A calendar is read while its card is in sight. A button of a widget works
    /// without that, so the reading comes first and the order follows once.
    @MainActor private func readCalendars(for card: Tile, then order: WidgetOrder) {
        for source in gapSources(for: card) where source.campusAgenda.calendarID != nil { source.campus.refresh(source, force: true) }
        Task { @MainActor [weak self] in
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !self.quitting else { return }
                if self.gapPlan(for: card, at: self.focus.now()).source != .loading { return self.obey(order, read: true) }
            }
            self?.bringForward(card)
        }
    }
    /// A click on a widget does what the same click on the card would do. What
    /// needs a decision of the person opens the card instead.
    @MainActor func obey(_ order: WidgetOrder, read: Bool = false) {
        guard hasStarted, writable, !quitting, !isDesktopIdle, let feed = widgets?.feed, WidgetOrder.all(feed).contains(order) else { return }
        widgets?.pressed = order.widget
        defer { widgets?.pressed = nil }
        let now = focus.now()
        switch order {
        case .start(let mark):
            guard let card = widgetNova else { open(.nova); return }
            if !read, gapPlan(for: card, at: now).source == .loading { return readCalendars(for: card, then: order) }
            if card.timer.ringing { card.acknowledge() }
            if card.timer.phase == .finished { resetGap(card) }
            if let mark, let topic = feed.recent.first(where: { $0.mark == mark }) { setGapTopic(card, topic.name ?? "") }
            let plan = gapPlan(for: card, at: now)
            if !startGap(card, minutes: min(feed.minutes, max(GapPlan.shortest, plan.capacity)), at: now) { bringForward(card) }
        case .pause:
            if let active = runningCounter() { pauseCounter(matching: active) }
        case .resume:
            guard let card = widgetSession, card.timer.paused else { return }
            if !read, card.inkDesign == .gap, gapPlan(for: card, at: now).source == .loading { return readCalendars(for: card, then: order) }
            guard card.inkDesign == .gap else { card.toggle(); break }
            // "Kontrol et" looks at the free time again. The next click goes on. During
            // an event there is none, and the card says so.
            let going = needsGapReview(card, at: now) ? reassessGap(card, at: now) && !needsGapReview(card, at: now) : resumeGap(card, at: now)
            if !going { bringForward(card) }
        case .task(let id, let done):
            guard let card = widgetTasks, let row = card.studyBoard.today(now).first(where: { $0.id == id }), row.remoteID == nil else { return }
            card.studySession.mark(row, done: done, now: now)
        }
        refreshWidgets()
    }
}
