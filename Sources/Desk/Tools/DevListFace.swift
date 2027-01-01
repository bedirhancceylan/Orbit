import SwiftUI

/// The face of the news, repository and pull request cards. It sends nothing
/// itself, so every state can be drawn from plain values.
struct DevListFace: View {
    enum Command { case connect, refresh, edit, forget, undo, open(DevEntry) }

    let state: DevListState
    var now = Date.now
    var example = false
    @Binding var address: String
    /// An address is kept on this Mac.
    var saved = false
    /// What is wrong with the typed address.
    var error: String?
    /// The address was just forgotten and can come back.
    var forgotten = false
    let act: (Command) -> Void
    private var kind: Kind { state.kind }

    var body: some View {
        switch state.phase {
        case .setup: setup
        case .failed: failed
        case .empty: empty
        case .open: opened
        }
    }

    // MARK: Before the first answer

    private var setup: some View {
        let loading = state.busy
        // While the first answer is on its way this is the way back.
        let menu = loading ? [WorkCommand(orbitText("Vazgeç", "Cancel"), "xmark") { act(.edit) }] : []
        return WorkIntro(art: .drawing(kind, active: false), title: title, text: disclosure, label: label, error: error,
                         primary: (orbitText("Bağlan", "Connect"), nil, { act(.connect) }), enabled: !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                         secondary: forgotten ? (orbitText("Geri al", "Undo"), nil, { act(.undo) }) : nil, busy: loading, menu: menu) {
            WorkField(prompt: kind == .news ? "https://…" : orbitText("sahip/depo", "owner/repository"), text: $address, label: label,
                      clear: saved && !loading ? (orbitText("Adresi unut", "Forget address"), { act(.forget) }) : nil, submit: { act(.connect) })
        }.onExitCommand(perform: loading ? { act(.edit) } : nil)
    }
    private var title: String {
        switch kind {
        case .github: return orbitText("GitHub deposu", "GitHub repository")
        case .pulls: return orbitText("Açık PR’lar", "Open pull requests")
        default: return orbitText("Haber akışı", "News feed")
        }
    }
    private var label: String {
        kind == .news ? orbitText("Akış adresi (RSS veya Atom)", "Feed address (RSS or Atom)") : orbitText("Herkese açık depo", "Public repository")
    }
    private var disclosure: String {
        let who = kind == .news ? orbitText("RSS veya Atom yayıncısı IP adresini görebilir.", "The RSS or Atom publisher can see your IP address.")
            : orbitText("Depo adı GitHub’a gönderilir.", "The repository name is sent to GitHub.")
        return who + " " + orbitText("Bu Mac’te saklanır. Her açılışta sen başlatırsın.", "Saved on this Mac. You start it each time.")
    }

    // MARK: Without data

    private var failed: some View {
        let problems = state.broken
        let offline = problems.allSatisfy { $0.failure.cause == .offline }
        let wrong = problems.contains { $0.failure.wrongAddress }
        return WorkIntro(art: .symbol(offline ? "wifi.slash" : "exclamationmark.triangle", WorkInk.ember),
                         title: kind == .news ? orbitText("Akış alınamadı", "Feed unavailable") : orbitText("Depo alınamadı", "Repository unavailable"),
                         text: problems.map { $0.text(kind, now: now) }.joined(separator: "\n"), style: .failure,
                         primary: (orbitText("Tekrar dene", "Retry"), nil, { act(.refresh) }),
                         secondary: wrong ? (edit.title, nil, edit.action) : nil, busy: state.busy, menu: [edit, forget])
    }
    /// The source answered and has nothing to list.
    @ViewBuilder private var empty: some View {
        let age = state.age(example: example, now: now)
        let origin = name.full + "\n" + age.text(now)
        if kind == .news {
            WorkIntro(art: .symbol("newspaper", WorkInk.gray), title: orbitText("Bu akışta başlık yok", "No headlines in this feed"), text: origin,
                      error: age.reason, primary: (orbitText("Tekrar dene", "Retry"), nil, { act(.refresh) }), busy: state.busy, menu: [edit, forget])
        } else {
            WorkIntro(art: .symbol("checkmark.circle", WorkInk.mint), title: orbitText("Açık PR yok", "No open PRs"), text: origin, style: .answer,
                      error: age.reason, busy: state.busy,
                      menu: [WorkCommand(orbitText("Yenile", "Refresh"), "arrow.clockwise", enabled: !state.busy) { act(.refresh) }, edit, forget])
        }
    }
    private var edit: WorkCommand {
        WorkCommand(kind == .news ? orbitText("Adresi düzenle", "Edit address") : orbitText("Depoyu düzenle", "Edit repository"), "pencil") { act(.edit) }
    }
    private var forget: WorkCommand {
        WorkCommand(orbitText("Adresi unut", "Forget address"), "trash", destructive: true, separated: true) { act(.forget) }
    }

    // MARK: With data

    private var name: DevListName { DevListName(kind, source: state.source, feed: state.session.result?.feedTitle) }

    private var opened: some View {
        Arriving(ready: true) { run in
            VStack(spacing: 6) {
                header
                switch kind {
                case .github: RepositoryFace(state: state, now: now, run: run) { act(.open($0)) }
                case .pulls: PullsFace(state: state, run: run) { act(.open($0)) }
                default: NewsFace(entries: state.entries, now: now, run: run) { act(.open($0)) }
                }
            }
        // The card already leaves 16 points around its content, and the header two above its buttons.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset - 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private var header: some View {
        let age = state.age(example: example, now: now)
        return WorkHeader(name.title, detail: detail(age), middle: kind != .news, hint: hint(age)) {
            WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: state.busy) { act(.refresh) }
            WorkMenu(kind == .news ? orbitText("Akış seçenekleri", "Feed options") : orbitText("Depo seçenekleri", "Repository options"), [edit, forget])
        }
        // A long owner or host gives way in the middle, the time stays.
        .truncationMode(.middle)
    }
    private func detail(_ age: WorkAge) -> Text {
        if !state.busy, age.caution(now) {
            // The warning needs the whole line. Where the list comes from is in the help.
            let sign = Text(Image(systemName: "exclamationmark.triangle.fill")).font(.system(size: 11))
            return (sign + Text(verbatim: " " + age.text(now))).foregroundStyle(WorkInk.gold)
        }
        let time = state.busy ? orbitText("Yenileniyor…", "Refreshing…") : age.text(now)
        return Text(verbatim: [name.origin, time].compactMap { $0 }.joined(separator: " · "))
    }
    private func hint(_ age: WorkAge) -> String {
        [name.full, example ? "" : age.help(now)].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// A sentence in the place of a part that did not arrive.
private struct DevListGap: View {
    let title: String
    let reason: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).cardText(.title, WorkInk.white)
            Text(verbatim: reason).font(.system(size: 12, weight: .medium)).foregroundStyle(WorkInk.ember).lineLimit(2).multilineTextAlignment(.leading)
        }.frame(maxWidth: .infinity, alignment: .leading).help(reason).accessibilityElement(children: .combine)
    }
}

private struct DevListLine: View {
    var body: some View { Rectangle().fill(WorkInk.track).frame(height: 1).accessibilityHidden(true) }
}

// MARK: News

/// A front page: the first headline large, the next ones below it with their day. A new headline comes from above and
/// pushes the others down.
private struct NewsFace: View {
    let entries: [DevEntry]
    let now: Date
    /// Where the arrival of the card stands.
    let run: Double
    let open: (DevEntry) -> Void
    @State private var over = false
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let layout = DevListLayout.news(entries.count), rows = DevListRow.all(entries)
        VStack(spacing: 0) {
            if let first = rows.first {
                ZStack {
                    lead(first.entry, layout).id(first.id)
                        .transition(.asymmetric(insertion: .offset(y: -12).combined(with: .opacity), removal: .opacity))
                }.frame(height: layout.top).sourceArrival(run, 0, of: layout.rows + 1)
            }
            if layout.rows > 0 {
                DevListLine().padding(.vertical, 4)
                WorkRows(items: Array(rows.dropFirst()), height: layout.row, visible: layout.rows, lined: true) { row in
                    NewsRow(entry: row.entry, day: day(row.entry)) { open(row.entry) }.sourceArrival(run, row.place, of: layout.rows + 1)
                }
            }
        }.animation(CardLook.travel(reduced: still || reduced), value: entries)
    }
    private func day(_ entry: DevEntry) -> String? { entry.publicationDate.map { DevListText.day($0, now: now) } }

    @ViewBuilder private func lead(_ entry: DevEntry, _ layout: DevListLayout) -> some View {
        let words = [orbitText("İlk haber", "First headline"), entry.title, day(entry)].compactMap { $0 }.joined(separator: ", ")
        let face = headline(entry, layout).contentShape(Rectangle()).help(DevListFace.help(entry))
            .accessibilityElement(children: .ignore).accessibilityLabel(words)
        if entry.url == nil { face } else {
            Button { open(entry) } label: { face }.buttonStyle(ClockPressure()).workHover($over)
                .accessibilityHint(orbitText("Tarayıcıda aç", "Open in browser"))
        }
    }
    private func headline(_ entry: DevEntry, _ layout: DevListLayout) -> some View {
        // The card shows one headline and the rows. More than that is named.
        let more = entries.count > layout.rows + 1
        let day = day(entry)
        return VStack(alignment: .leading, spacing: 2) {
            if day != nil || more {
                HStack(spacing: 8) {
                    Text(verbatim: day.map { orbitText("Yayın", "Published") + " · " + $0 } ?? "").cardText(.label, WorkInk.gray)
                    Spacer(minLength: 0)
                    if more { Text(verbatim: orbitText("\(entries.count) başlık", "\(entries.count) headlines")).cardText(.note, WorkInk.gray).fixedSize() }
                }.frame(height: 16)
            }
            ViewThatFits(in: .vertical) {
                story(entry.title, 28).fixedSize(horizontal: false, vertical: true)
                story(entry.title, 22).lineLimit(max(3, Int((layout.top - 18) / 27)))
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
    private func story(_ title: String, _ size: CGFloat) -> some View {
        Text(verbatim: title).font(.system(size: size, weight: .semibold, design: .serif)).foregroundStyle(WorkInk.white).multilineTextAlignment(.leading)
    }
}

/// The shared row keeps no distance between a title without a mark and its day,
/// and it dims an entry without an address. A headline needs both.
private struct NewsRow: View {
    let entry: DevEntry
    let day: String?
    let open: () -> Void
    @State private var over = false

    var body: some View {
        if entry.url == nil { line } else {
            Button(action: open) { line }.buttonStyle(ClockPressure()).workHover($over).accessibilityHint(orbitText("Tarayıcıda aç", "Open in browser"))
        }
    }
    private var line: some View {
        HStack(spacing: 10) {
            Text(verbatim: entry.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(WorkInk.white)
                .lineLimit(2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if let day { Text(verbatim: day).cardText(.note, WorkInk.gray).fixedSize() }
        }
        .frame(height: 44).contentShape(Rectangle()).help(DevListFace.help(entry))
        .accessibilityElement(children: .ignore).accessibilityLabel([entry.title, day].compactMap { $0 }.joined(separator: ", "))
    }
}

extension DevListFace {
    /// The whole title, the exact day and where a click leads.
    static func help(_ entry: DevEntry, fresh: Bool = false) -> String {
        let day = entry.publicationDate.map { OrbitFormat.current.date($0, template: "d MMMM y") }
        let added = fresh ? orbitText("Son bakıştan beri eklendi", "Added since your last check") : nil
        return [entry.title, day, added, entry.url?.absoluteString].compactMap { $0 }.joined(separator: "\n")
    }
}

// MARK: Repository

/// The stars lead, forks and the main branch stand beside them. Below are the
/// newest open issues.
private struct RepositoryFace: View {
    let state: DevListState
    let now: Date
    /// Where the arrival of the card stands.
    let run: Double
    let open: (DevEntry) -> Void
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let layout = DevListLayout.repository(state.entries.count)
        let full = state.session.result?.pageFull == true
        VStack(spacing: 0) {
            summary.frame(height: layout.top)
            if layout.rows > 0 {
                DevListLine().padding(.top, 4).padding(.bottom, 3)
                HStack {
                    Text(orbitText("Açık issue’lar", "Open issues"))
                    Spacer(minLength: 8)
                    Text(verbatim: DevListText.count(state.entries.count, full: full))
                }
                .cardText(.label, WorkInk.gray).frame(height: 16).accessibilityElement(children: .combine)
                .help(full ? orbitText("İlk 30 kayıt okundu.", "The first 30 records were read.") : "")
                .padding(.bottom, 4)
                rows(layout)
            } else {
                DevListLine().padding(.top, 8).padding(.bottom, 5)
                rest.frame(height: layout.list)
            }
        }
    }
    @ViewBuilder private var summary: some View {
        if let repo = state.repo {
            let forks = DevListText.forks(repo.forks_count)
            let words = DevListText.stars(repo.stargazers_count)
            HStack(spacing: 8) {
                Image(systemName: "star.fill").font(.system(size: 17, weight: .medium)).foregroundStyle(WorkInk.gray).frame(width: 24)
                // Six digits need the smaller one of the two sizes beside the forks.
                CardNumber(run: run, value: Double(repo.stargazers_count), role: repo.stargazers_count > 99_999 ? .figure : .hero, color: WorkInk.white) {
                    OrbitFormat.current.number($0, grouping: true)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    detail("tuningfork", forks).workReading(repo.forks_count)
                    detail("arrow.triangle.branch", repo.default_branch)
                }.frame(width: 84, alignment: .trailing)
            }
            .help([words, DevListText.forks(repo.forks_count, exact: true), repo.default_branch].joined(separator: "\n"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(orbitText("\(words), \(forks), ana dal \(repo.default_branch)", "\(words), \(forks), main branch \(repo.default_branch)"))
        } else {
            DevListGap(title: orbitText("Özet alınamadı", "Summary unavailable"), reason: reason(state.session.result?.metadataError))
        }
    }
    private func detail(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
            Text(verbatim: text).truncationMode(.middle)
        }.cardText(.label, WorkInk.gray, minimum: 0.86)
    }
    private func rows(_ layout: DevListLayout) -> some View {
        let added = state.session.comparison.added
        return WorkRows(items: DevListRow.all(state.entries), height: layout.row, visible: layout.rows) { row in
            let entry = row.entry
            let fresh = entry.stableID.map { added.contains($0) } ?? false
            WorkRow(title: entry.title, lines: 2, detail: entry.caption, fresh: fresh, height: layout.row, help: DevListFace.help(entry, fresh: fresh),
                    action: (orbitText("Tarayıcıda aç", "Open in browser"), { open(entry) })) { IssueMark(fresh: fresh) }
                .truncationMode(.middle).sourceArrival(run, row.place + 1, of: layout.rows + 1)
        }.animation(CardLook.travel(reduced: still || reduced), value: state.entries)
    }
    @ViewBuilder private var rest: some View {
        if state.listed {
            Text(verbatim: DevListText.none(full: state.session.result?.pageFull == true)).cardText(.label, WorkInk.gray)
        } else {
            DevListGap(title: orbitText("Liste alınamadı", "List unavailable"), reason: reason(state.session.result?.listError))
        }
    }
    private func reason(_ failure: DevFailure?) -> String { failure?.sentence(.github, now: now) ?? "" }
}

/// The familiar sign of an open issue. Only one that was added since the last check is lit.
private struct IssueMark: View {
    let fresh: Bool
    var body: some View {
        let color = fresh ? WorkInk.mint : WorkInk.gray
        ZStack {
            Circle().strokeBorder(color, lineWidth: 2).frame(width: 12, height: 12)
            Circle().fill(color).frame(width: 4, height: 4)
        }.frame(width: 16, height: 16).accessibilityHidden(true)
    }
}

// MARK: Pull requests

/// How many are open and how many are ready, with the newest ones as stations
/// on a branch.
private struct PullsFace: View {
    let state: DevListState
    /// Where the arrival of the card stands.
    let run: Double
    let open: (DevEntry) -> Void
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let entries = state.entries, added = state.session.comparison.added
        let layout = DevListLayout.pulls(entries.count)
        let tally = DevListTally(entries, fresh: added, full: state.session.result?.pageFull == true)
        VStack(spacing: 0) {
            count(tally).frame(height: layout.top).padding(.bottom, layout.seam)
            WorkRows(items: DevListRow.all(entries), height: layout.row, visible: layout.rows) { row in
                let entry = row.entry
                let fresh = entry.stableID.map { added.contains($0) } ?? false
                WorkRow(title: entry.title, lines: 2, detail: entry.caption, fresh: fresh, height: layout.row, help: DevListFace.help(entry, fresh: fresh),
                        action: (orbitText("Tarayıcıda aç", "Open in browser"), { open(entry) })) {
                    PullMark(draft: entry.draft, line: DevListLayout.branch(row.place, of: entries.count), height: layout.row)
                }.truncationMode(.middle).sourceArrival(run, row.place + 1, of: layout.rows + 1)
            }.animation(CardLook.travel(reduced: still || reduced), value: entries)
        }
    }
    private func count(_ tally: DevListTally) -> some View {
        HStack(spacing: 12) {
            CardNumber(run: run, value: Double(tally.ready + tally.drafts), color: WorkInk.white) { OrbitFormat.current.number($0) + (tally.full ? "+" : "") }
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(verbatim: tally.name).cardText(.title, WorkInk.white)
                    if let added = tally.added { Text(verbatim: "· " + added).cardText(.label, WorkInk.mint).fixedSize() }
                }
                Text(verbatim: tally.detail).cardText(.label, WorkInk.gray, minimum: 0.86)
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .help(tally.full ? orbitText("Daha fazlası GitHub’da olabilir.", "GitHub may have more.") : "")
        .accessibilityElement(children: .ignore).accessibilityLabel(tally.spoken)
    }
}

/// A station of the branch: full when it is ready, an open ring for a draft. The ring closes when a draft gets ready.
/// The line leaves a gap around it, so a ring stays empty on every finish.
private struct PullMark: View {
    let draft: Bool
    let line: (up: Bool, down: Bool)
    let height: CGFloat
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        VStack(spacing: 3) {
            Rectangle().fill(line.up ? WorkInk.track : .clear).frame(width: 2)
            Circle().strokeBorder(draft ? WorkInk.gray : WorkInk.white, lineWidth: draft ? 2 : 6).frame(width: 12, height: 12)
                .animation(CardLook.motion(.arrive, reduced: still || reduced), value: draft)
            Rectangle().fill(line.down ? WorkInk.track : .clear).frame(width: 2)
        }.frame(width: 16, height: height).accessibilityHidden(true)
    }
}
