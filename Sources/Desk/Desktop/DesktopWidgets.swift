import AppKit
import Combine

extension Desktop {
    @MainActor func startWidgets() {
        guard let bridge = WidgetBridge(beside: file.url) else { return }
        bridge.obey = { [weak self] in self?.obey($0) }
        bridge.readings = LimitSession.shared.$reading.merge(with: LimitSession.claude.$reading).receive(on: RunLoop.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshWidgets() }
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

    /// The study session that the widgets show: the running one, else a paused one.
    @MainActor private var widgetSession: Tile? {
        let cards = items.filter { $0.isStudyMode && !$0.studyBreak && !$0.isPreview }
        return cards.first { $0.timer.running } ?? cards.first { $0.timer.paused }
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
        case .countdown: return shown.first { $0.kind == .countdown }
        case .day: return shown.first { $0.kind == .day }
        }
    }
    /// A click beside the buttons of a widget opens what stands behind it: the
    /// history of today, the card, or the place in the catalog to add it.
    @MainActor func open(_ kind: SystemWidget) {
        guard !quitting else { return }
        if let admissionWindow { admissionWindow.makeKeyAndOrderFront(nil); return }
        if kind == .study { showFocusHistory(on: focus.now()) }
        else if let card = card(for: kind) { if kind == .nova { revealInkFocus(card) } else { show(card) } }
        else { query = kind.title; show(preserveSelection: true) }
    }

    @MainActor func widgetFeed(at now: Date) -> WidgetFeed {
        let archive = focus.report(), palette = focus.palette()
        func topic(_ name: String?) -> WidgetFeed.Topic { .init(name: name, slot: palette[name] ?? palette.preview(name, at: now)) }
        var feed = WidgetFeed(written: now, language: board.languageChoice, zone: archive.timeZone, goal: archive.goal)
        feed.days = StudyPage(now, at: now, archive: archive, live: []).days.map { day in
            .init(start: day.day, pieces: day.pieces.map { .init(topic: topic($0.topic), seconds: $0.seconds) })
        }
        if let tile = widgetSession {
            let name = tile.inkDesign == .gap ? tile.gapTopic(at: now) : StudyTopic.named(tile.label), left = tile.timer.remaining(at: now)
            feed.session = .init(topic: topic(name), ends: tile.timer.running ? now + left : nil, left: left, total: Double(tile.timer.activeDuration))
        }
        feed.minutes = widgetNova?.options["gapMinutes"].flatMap(Int.init) ?? 25
        feed.recent = focus.recentTopics().prefix(3).map(topic)
        feed.tasks = (widgetTasks?.studyBoard.today(now) ?? []).map {
            // The name of a linked reminder never enters a file of Orbit.
            .init(id: $0.id, title: $0.remoteID == nil ? $0.title : "", course: $0.course, done: $0.finished != nil, own: $0.remoteID == nil)
        }
        feed.limits = [LimitSession.shared, .claude].compactMap { session in
            guard session.connected, let reading = session.reading else { return nil }
            return .init(name: session.provider.name, windows: reading.windows.map { .init(minutes: $0.minutes, left: $0.remaining, reset: $0.reset) }, read: reading.date)
        }
        feed.targets = Array(items.compactMap { tile -> WidgetFeed.Target? in
            guard !tile.isPreview, tile.panel == .countdown || tile.panel == nil && tile.kind == .countdown,
                  let stamp = ClockMath.timestamp(tile.options[tile.panel == nil ? "target" : "pTarget"]) else { return nil }
            let name = tile.panel == nil ? tile.label : tile.options["pHeading"] ?? "", date = Date(timeIntervalSince1970: stamp)
            return date > now ? .init(title: name.isEmpty ? orbitText("Geri sayım", "Countdown") : String(name.prefix(80)), date: date) : nil
        }.sorted { $0.date < $1.date }.prefix(4))
        return feed
    }

    /// A click on a widget does what the same click on the card would do. What
    /// needs a decision of the person opens the card instead.
    @MainActor func obey(_ order: WidgetOrder) {
        guard hasStarted, writable, !quitting, !isDesktopIdle, let feed = widgets?.feed, WidgetOrder.all(feed).contains(order) else { return }
        let now = focus.now()
        switch order {
        case .start(let index):
            guard let card = widgetNova else { show(); return }
            if card.timer.ringing { card.acknowledge() }
            if card.timer.phase == .finished { resetGap(card) }
            if let index { setGapTopic(card, feed.recent[index].name ?? "") }
            let plan = gapPlan(for: card, at: now)
            if !startGap(card, minutes: min(feed.minutes, max(GapPlan.shortest, plan.capacity)), at: now) { revealInkFocus(card) }
        case .pause:
            if let active = runningCounter() { pauseCounter(matching: active) }
        case .resume:
            guard let card = widgetSession, card.timer.paused else { return }
            if card.inkDesign == .gap { if !resumeGap(card, at: now) { revealInkFocus(card) } } else { card.toggle() }
        case .task(let id):
            guard let card = widgetTasks, let row = card.studyBoard.today(now).first(where: { $0.id == id }), row.remoteID == nil else { return }
            card.studySession.mark(row, done: row.finished == nil, now: now)
        }
        refreshWidgets()
    }
}
