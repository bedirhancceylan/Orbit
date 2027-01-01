import AppKit
import SwiftUI

/// Weather, air, pollen and radar of one chosen city. Nothing is sent before the
/// person connects. A failed refresh keeps the values that are on the card.
struct PlaceTool: View {
    @ObservedObject var tile: Tile
    @State private var session = SourceSession()
    @State private var settings = false
    @State private var browsing = false
    @State private var notice: WorkNotice?
    /// A new city is asked for at once if the last one had values on the card.
    @State private var follow: String?

    private var place: ForecastPlace? { tile.isPreview ? PlaceExample.place(tile.kind) : tile.sourcePlace }
    private var reading: Reading? { tile.isPreview ? SourceExamples.reading(tile.kind) : session.reading }
    private var age: WorkAge {
        var age = session.age(limit: tile.kind == .radar ? 1200 : 3600, example: tile.isPreview)
        age.reason = session.issue.map { PlaceStart.reason($0) }
        return age
    }

    var body: some View {
        // A stack keeps its identity while the start gives way to the values. Only
        // the end of the card itself may end the connection.
        ZStack(alignment: .topLeading) {
            if let place, let reading {
                PlaceCard(kind: tile.kind, reading: reading, place: place, tint: tile.tint, age: age, busy: session.busy, automatic: session.automatic,
                          preview: tile.isPreview, moment: tile.isPreview ? PlaceExample.moment : nil, notice: $notice,
                          open: { settings = true }, refresh: refresh)
            } else {
                PlaceIntro(kind: tile.kind, place: place, tint: tile.tint, busy: session.busy, issue: session.issue, browsing: $browsing, choose: choose, connect: refresh)
            }
        }
        .frame(width: 288, height: 288)
        .background { if !tile.isPreview { Color.clear.workCommands(commands).accessibilityHidden(true) } }
        .popover(isPresented: $settings, attachmentAnchor: .point(UnitPoint(x: 0.2, y: 0.11)), arrowEdge: .bottom) { panel }
        .environment(\.openURL, opener)
        .sourceSession(session, tile, input: tile.sourcePlace?.coordinates)
        .onChange(of: tile.options["query"]) { _, query in
            let next = follow
            follow = nil
            session.clear()
            if let query, query == next { session.refresh(tile.kind, query) }
        }
        // The sky of the weather card goes on moving.
        .onChange(of: tile.kind == .weather && session.reading != nil, initial: true) { _, moves in if !tile.isPreview { tile.motionAvailable = moves } }
        .allowsHitTesting(!tile.isPreview)
    }

    private func refresh() {
        guard !tile.isPreview else { return }
        notice = nil
        session.refresh(tile.kind, tile.sourcePlace?.coordinates)
    }
    private func choose(_ match: PlaceMatch) {
        let place = match.place
        guard place.isValid else { return }
        settings = false
        browsing = false
        // The stored text decides, because a change of it ends the connection.
        if place.coordinates != tile.options["query"] {
            let shown = session.reading != nil
            session.clear()
            follow = shown ? place.coordinates : nil
        }
        tile.chooseSourcePlace(place)
    }
    private func close() {
        settings = false
        session.clear()
    }

    private var panel: some View {
        WorkSourcePanel(title: orbitText("Konum", "Location"), automatic: Binding(get: { session.automatic }, set: { session.automatic = $0 }),
                        connected: session.reading != nil, age: age, issue: age.reason, close: close) {
            PlaceChooser(current: tile.sourcePlace, select: choose)
            if tile.kind == .radar {
                Text(orbitText("Boş alan, yağış olmadığını veya radar kapsaması bulunmadığını gösterebilir.", "An empty area can mean no rain or no radar coverage."))
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                ForEach(PlaceSource.links(tile.kind), id: \.name) { page in Link(page.name, destination: page.url) }
            }.font(.system(size: 12))
        }
        .environment(\.openURL, opener)
        .onExitCommand { settings = false }
    }
    /// The same three steps on a right click.
    private var commands: [WorkCommand] {
        guard session.reading != nil else { return [] }
        return [WorkCommand(orbitText("Yenile", "Refresh"), "arrow.clockwise", enabled: !session.busy, action: refresh),
                WorkCommand(orbitText("15 dakikada bir yenile", "Refresh every 15 minutes"), checked: session.automatic) { session.automatic.toggle() },
                WorkCommand(orbitText("Bağlantıyı kes", "Disconnect"), "xmark.circle", action: close)]
    }
    /// A link that does not open says so on the card, in the place of the city.
    private var opener: OpenURLAction {
        OpenURLAction { url in
            if !NSWorkspace.shared.open(url) { notice = .failed(SourceCredit.failure(english: OrbitLanguage.english)) }
            return .handled
        }
    }
}

/// The city above, the age of the data below. The four cards differ in between.
struct PlaceCard: View {
    let kind: Kind
    let reading: Reading
    let place: ForecastPlace
    let tint: Color
    let age: WorkAge
    var busy = false
    var automatic = false
    /// An example has no control that can be reached.
    var preview = false
    /// Stands still at this moment. Nil follows the clock.
    var moment: Date?
    var notice: Binding<WorkNotice?> = .constant(nil)
    var open: () -> Void = {}
    var refresh: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            WorkHeader(place.displayName, role: .label, symbol: "location.fill", tint: tint,
                       hint: place.displayName + " · " + orbitText("Konum ve ayarlar", "Location and settings"), open: open, notice: notice) {
                WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: busy, automatic: automatic, action: refresh)
            }
            PlaceClock(moment: moment) { face($0) }.frame(width: 288 - 2 * edge, height: 228 - 2 * edge, alignment: .top).padding(.top, 8)
            PlaceClock(moment: moment) { now in
                WorkFooter(age: age, credit: preview ? nil : PlaceSource.credit(kind, short: age.caution(now)))
            }
        }.padding(edge)
    }
    /// The card already leaves 16 points around its content.
    private var edge: CGFloat { kind == .weather ? CardLook.inset - WidgetSize.inset : 0 }
    /// Whether the values are too old for the word "now". A failed refresh alone does not make them so.
    private func old(_ now: Date) -> Bool {
        guard !preview, let date = age.date, let limit = age.limit else { return false }
        return now.timeIntervalSince(date) > limit
    }
    @ViewBuilder private func face(_ now: Date) -> some View {
        switch kind {
        case .air: AirFace(reading: reading, old: old(now), preview: preview)
        case .pollen: PollenFace(reading: reading, now: now, preview: preview)
        case .radar: RadarFace(reading: reading, place: place, tint: tint, preview: preview)
        default: WeatherFace(reading: reading, place: place, now: now, old: old(now), preview: preview)
        }
    }
}

/// The time once a minute. An example stands still.
private struct PlaceClock<Content: View>: View {
    let moment: Date?
    @ViewBuilder let content: (Date) -> Content
    var body: some View {
        if let moment { content(moment) } else { TimelineView(.everyMinute) { content($0.date) } }
    }
}

/// The first start, waiting, and every answer without values.
struct PlaceIntro: View {
    let kind: Kind
    let place: ForecastPlace?
    let tint: Color
    var busy = false
    var issue: SourceIssue?
    @Binding var browsing: Bool
    let choose: (PlaceMatch) -> Void
    let connect: () -> Void

    var body: some View {
        let start = PlaceStart(kind, place: place, busy: busy, issue: issue)
        let failed = start.step == .failed
        WorkIntro(art: .symbol(failed ? (start.offline ? "wifi.slash" : "exclamationmark.triangle") : kind.icon, tint), title: kind.localizedToolName, text: start.text,
                  style: failed ? .failure : .setup, primary: command(start), busy: busy) {
            PlaceChooser(current: place, select: choose)
                .popover(isPresented: $browsing) {
                    PlaceBrowser(current: place, shortcuts: PlaceMatch.shortcuts, needsZone: false, choose: choose) { browsing = false }
                }
        }
    }
    private func command(_ start: PlaceStart) -> (title: String, symbol: String?, perform: () -> Void)? {
        guard let button = start.button else { return nil }
        // Another city is the only thing that helps where the source has nothing.
        if start.step == .empty { return (button, nil, { browsing = true }) }
        return (button, nil, connect)
    }
}

/// Fixed pages of the sources. No city, coordinate or query ever becomes part of them.
enum PlaceSource {
    struct Page {
        let name: String
        let url: URL
    }
    static let weather = Page(name: "Open-Meteo", url: URL(string: "https://open-meteo.com/")!)
    static let air = Page(name: "CAMS ENSEMBLE", url: URL(string: "https://open-meteo.com/en/docs/air-quality-api")!)
    static let licence = Page(name: "CC BY 4.0", url: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
    static let rain = Page(name: SourceDestination.rain.name, url: SourceDestination.rain.url)

    static func links(_ kind: Kind) -> [Page] {
        switch kind {
        case .radar: return [rain]
        case .weather: return [weather, licence]
        default: return [weather, air, licence]
        }
    }
    /// The line on the card. The warning beside it is longer than a time, the full names then stand in the panel.
    static func credit(_ kind: Kind, short: Bool) -> (title: String, url: URL) {
        switch kind {
        case .radar: return (rain.name, rain.url)
        case .weather: return ("Open-Meteo · CC BY 4.0", weather.url)
        default: return ((short ? "" : "CAMS · ") + "Open-Meteo · CC BY 4.0", air.url)
        }
    }
}

/// The city and the moment of the examples. No profile and no clock is asked.
enum PlaceExample {
    static func place(_ kind: Kind) -> ForecastPlace {
        kind == .radar ? ForecastPlace(name: orbitText("Münih", "Munich"), latitude: 48.14, longitude: 11.58)
            : ForecastPlace(name: ForecastExamples.weather.place, latitude: 47.57, longitude: 10.29)
    }
    /// Tuesday, 29 December 2026 at 10:00, the day of the hourly card.
    static let moment = Date(timeIntervalSince1970: 1_798_538_400)
}
