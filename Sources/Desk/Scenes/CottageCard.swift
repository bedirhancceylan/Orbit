import SwiftUI

/// What stands in the sky over the cottage.
enum CottageSky: Equatable {
    case clear, partly, overcast, heavy

    struct Spot { let x, y, z: CGFloat }
    /// The sun or the moon, in units of the scene.
    static let ball = Spot(x: -1.75, y: 2.75, z: -1)
    static let radius: CGFloat = 0.40
    /// From there to the cloud, beside it or in its place.
    static let beside = Spot(x: -0.22, y: -0.18, z: 0.5)
    static let cover = Spot(x: -0.2, y: 0.02, z: 0.3)

    /// Codes of the World Meteorological Organization. The card shows how
    /// closed the sky is, never falling rain or snow.
    init(code: Int?) {
        switch code ?? 0 {
        case ..<1: self = .clear
        case 1, 2: self = .partly
        case 3...50: self = .overcast
        default: self = .heavy
        }
    }
    /// The same words as on the other weather cards. An unknown code has none.
    static func condition(_ code: Int?) -> String? {
        let name: String
        switch code ?? -1 {
        case 0: name = "Clear sky"
        case 1, 2: name = "Partly cloudy"
        case 3: name = "Overcast"
        case 45, 48: name = "Fog"
        case 51...67, 80...82: name = "Rain"
        case 71...77, 85, 86: name = "Snow"
        case 95...99: name = "Thunderstorms"
        default: return nil
        }
        return ForecastLabels.condition(name)
    }
}

/// Everything the card writes, from plain values.
struct CottageModel {
    enum Action { case choose, connect, retry, refresh, waiting }
    enum Foot { case note(String), problem(String), age(WorkAge) }
    var night = false
    /// The chosen city.
    var city: String?
    /// The temperature of the last reading, for example 21,4°.
    var degrees: String?
    var code: Int?
    var age = WorkAge()
    /// Why the last request failed.
    var issue: String?
    var busy = false

    /// Without a reading the card still says something true: the light outside.
    var value: String { degrees ?? (night ? orbitText("Gece", "Night") : orbitText("Gündüz", "Day")) }
    var line: String {
        guard let city else { return orbitText("Mac’in saatine göre", "By this Mac’s clock") }
        return [degrees == nil ? nil : CottageSky.condition(code), city].compactMap(\.self).joined(separator: " · ")
    }
    var action: Action {
        if busy { return .waiting }
        if degrees != nil { return .refresh }
        if city == nil { return .choose }
        return issue == nil ? .connect : .retry
    }
    /// What is sent, how old the reading is, or why there is none.
    var foot: Foot {
        if busy { return .note(orbitText("Alınıyor…", "Fetching…")) }
        if degrees != nil { return .age(age) }
        if city == nil { return .note(orbitText("Hava durumu isteğe bağlı", "Weather is optional")) }
        if let issue { return .problem(issue) }
        return .note(orbitText("Şehrin koordinatları Open-Meteo’ya gönderilir", "Sends this city’s coordinates to Open-Meteo"))
    }
    /// The picture in words.
    var spoken: String {
        let light = night ? orbitText("gece", "night") : orbitText("gündüz", "day")
        let sky = degrees == nil ? nil : CottageSky.condition(code)?.lowercased(with: OrbitFormat.current.locale)
        return [orbitText("Kır evi", "Cottage"), light, sky].compactMap(\.self).joined(separator: ", ")
    }

    /// The example of the catalog.
    static var example: CottageModel {
        .init(city: orbitText("İstanbul", "Istanbul"), degrees: "21°", code: 2, age: WorkAge(example: true))
    }
}

/// The cottage in the light of the hour. The weather over it comes from
/// Open-Meteo, but only after a person has chosen a city and connected.
struct CottageCard: View {
    @ObservedObject var tile: Tile
    let stage: IslandPresentation
    let now: Date
    /// Fixed values for pictures.
    var fixed: CottageModel?
    var load: (Kind, String) async throws -> Reading = { try await Feed.fetch($0, input: $1) }
    /// The pointer is on the card.
    @State var over = false
    @State private var angle = IslandPose.front
    @State private var session = SourceSession()
    @State private var choosing = false
    @State private var opener: Control?
    @State private var way = CardNumber.Way()
    @Environment(\.workStill) private var still
    @FocusState private var focused: Control?
    private enum Control: Hashable { case line, action }
    private static let credit = (title: "Open-Meteo · CC BY 4.0", url: URL(string: "https://open-meteo.com/")!)

    var body: some View {
        let model = self.model
        ZStack(alignment: .topLeading) {
            SceneStage(tile: tile, stage: stage, pose: .init(angle: angle, sky: CottageSky(code: model.code), night: model.night), label: model.spoken, angle: $angle)
                .frame(width: 288, height: 176).padding(.top, 26)
            VStack(alignment: .leading, spacing: 0) {
                SceneHeader(title: tile.title, over: over, knobs: stage.supports3D && (over || !tile.isPreview) ? [.turn($angle)] : [])
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    value(model).frame(maxWidth: .infinity, alignment: .leading)
                    action(model.action)
                }.frame(height: 44)
                line(model).frame(height: 18).padding(.top, 2)
                foot(model.foot).frame(height: 20).padding(.top, 4)
            }.padding(.horizontal, CardLook.inset - WidgetSize.inset)
        }
        .sceneRoom($over)
        .onChange(of: tile.sourcePlace) { _, _ in session.clear() }
        .onDisappear { session.clear() }
        .onChange(of: choosing) { _, open in
            guard !open else { return }
            focused = opener
            opener = nil
        }
    }

    private var model: CottageModel {
        if let fixed { return fixed }
        if tile.isPreview { return .example }
        let reading = session.reading
        return CottageModel(night: night, city: tile.sourcePlace?.displayName,
                            degrees: reading?.display().headline.replacingOccurrences(of: " °C", with: "°"), code: reading?.weatherCode,
                            age: session.age(limit: 3600, example: false), issue: session.issue?.message, busy: session.busy)
    }

    /// The height of the sun over the chosen city, or the clock of this Mac.
    private var night: Bool {
        if let place = tile.sourcePlace { return ClockSun(now).elevation(place.latitude, place.longitude) < -0.833 }
        return !(7...18).contains(Calendar.current.component(.hour, from: now))
    }

    private func fetch() {
        guard !tile.isPreview, let place = tile.sourcePlace else { return }
        session.refresh(.landscape, place.coordinates, load: load)
    }
    private func choose() {
        guard !tile.isPreview else { return }
        opener = focused
        choosing = true
    }

    // MARK: Parts

    /// A temperature rolls on to the next one. Without a reading the light outside stands there as a word.
    @ViewBuilder private func value(_ model: CottageModel) -> some View {
        if let degrees = model.degrees {
            RollingDigits(text: degrees, height: 44, down: way.falls(Self.number(degrees)), still: still).cardText(.hero, WorkInk.white, minimum: 0.7)
        } else {
            Text(verbatim: model.value).cardText(.hero, WorkInk.white, minimum: 0.7)
        }
    }
    /// The digits of a temperature as it is written, only to know whether it rises or falls.
    nonisolated static func number(_ degrees: String) -> Double {
        Double(degrees.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-").filter { "0123456789.-".contains($0) }) ?? 0
    }

    private func action(_ action: CottageModel.Action) -> some View {
        HStack(spacing: 0) {
            switch action {
            case .choose: WorkButton(orbitText("Şehir seç", "Choose city"), WorkInk.ice, size: .regular, action: choose)
            case .connect: WorkButton(orbitText("Bağlan", "Connect"), WorkInk.ice, size: .regular, action: fetch)
            case .retry: WorkButton(orbitText("Tekrar dene", "Retry"), WorkInk.ice, size: .regular, action: fetch)
            case .refresh, .waiting:
                WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: action == .waiting, action: fetch)
            }
        }.focused($focused, equals: .action)
    }

    private func line(_ model: CottageModel) -> some View {
        HStack(spacing: 0) {
            if model.city == nil {
                Text(verbatim: model.line).cardText(.label, WorkInk.gray)
            } else {
                Button(action: choose) {
                    HStack(spacing: 5) {
                        Text(verbatim: model.line).cardText(.label, WorkInk.gray).workReading(model.line, numeric: false)
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                    }.foregroundStyle(WorkInk.gray).frame(height: 18).contentShape(Rectangle())
                }
                .focused($focused, equals: .line)
                .accessibilityLabel(model.line).accessibilityHint(orbitText("Şehri değiştir", "Change city"))
                .help(model.line + "\n" + orbitText("Şehri değiştir", "Change city"))
            }
        }
        .popover(isPresented: $choosing) {
            PlaceBrowser(current: tile.sourcePlace, shortcuts: PlaceMatch.shortcuts, needsZone: false) { match in
                choosing = false
                // The weather of the old city must not stand over the new one, not even for a moment.
                if match.place.coordinates != tile.sourcePlace?.coordinates { session.clear() }
                tile.chooseSourcePlace(match.place)
            } close: { choosing = false }.buttonStyle(.automatic)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func foot(_ foot: CottageModel.Foot) -> some View {
        switch foot {
        case .note(let text): Text(verbatim: text).cardText(.note, WorkInk.gray, minimum: 0.9).help(text)
        case .problem(let text): Text(verbatim: text).cardText(.note, WorkInk.ember, minimum: 0.9).help(text)
        case .age(let age): WorkFooter(age: age, credit: age.example ? nil : Self.credit)
        }
    }
}
