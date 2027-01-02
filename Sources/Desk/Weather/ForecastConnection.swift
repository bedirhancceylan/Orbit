import SwiftUI
import Combine

struct ForecastPlace: Equatable, Hashable {
    let name: String
    let latitude: Double
    let longitude: Double
    static let presets: [Self] = [
        .init(name:"İstanbul",latitude:41.0082,longitude:28.9784),
        .init(name:"Tuzla",latitude:40.8167,longitude:29.3),
        .init(name:"Ankara",latitude:39.9334,longitude:32.8597),
        .init(name:"İzmir",latitude:38.4237,longitude:27.1428),
        .init(name:"Bursa",latitude:40.195,longitude:29.06),
        .init(name:"Antalya",latitude:36.8969,longitude:30.7133),
        .init(name:"Eskişehir",latitude:39.7767,longitude:30.5206),
        .init(name:"Adana",latitude:36.99,longitude:35.33),
        .init(name:"Konya",latitude:37.8714,longitude:32.4846),
        .init(name:"Trabzon",latitude:41.0027,longitude:39.7168),
        .init(name:"Gaziantep",latitude:37.0662,longitude:37.3833),
        .init(name:"Kayseri",latitude:38.7225,longitude:35.4875)
    ]
    var coordinates: String { "\(latitude), \(longitude)" }
    var displayName: String { name.isEmpty ? coordinates : name }
    var isValid: Bool { (-90...90).contains(latitude) && (-180...180).contains(longitude) }
    static func parse(_ coordinates:String, name:String="") -> Self? {
        guard coordinates.utf8.count <= 80 else{return nil}
        let parts = coordinates.components(separatedBy:",")
        guard parts.count == 2,
              let lat = Double(parts[0].trimmingCharacters(in:.whitespacesAndNewlines)),
              let lon = Double(parts[1].trimmingCharacters(in:.whitespacesAndNewlines)) else{return nil}
        let point = Self(name:String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(40)),latitude:lat,longitude:lon)
        return point.isValid ? point : nil
    }
}

extension Tile {
    // Old layouts may contain coordinates from a one-time request. They
    // cannot opt a user in to periodic downloads.
    var forecastPlace: ForecastPlace? {
        guard options["forecastEnabled"] == "1",let coordinates=options["forecastLocation"] else{return nil}
        return ForecastPlace.parse(coordinates,name:options["forecastLabel"] ?? "")
    }
    var forecastStateLabel: String {
        guard forecastPlace != nil else{return orbitText("Konum seç","Choose location")}
        if forecasts.loading {return orbitText("Yenileniyor","Refreshing")}
        if !forecasts.error.isEmpty {
            return forecasts.value == nil ? orbitText("Bağlanamadı","Disconnected") : orbitText("Güncel değil","Stale")
        }
        if forecasts.value == nil {return orbitText("Konum hazır","Location ready")}
        return orbitText("Bağlı","Connected")
    }
    @MainActor func connectForecast(name:String,latitude:Double,longitude:Double) {
        guard let panel, [.weather,.air,.radar].contains(panel) else{return}
        let place=ForecastPlace(name:name,latitude:latitude,longitude:longitude)
        guard place.isValid else{return}
        var copy=options
        copy.removeValue(forKey:"forecastDeclined")
        copy["forecastEnabled"]="1"
        copy["forecastLocation"]=place.coordinates
        copy["forecastLabel"]=String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(40))
        options=copy
        if !isPreview {forecasts.configure(panel,place:place)}
    }
    @MainActor func disconnectForecast() {
        var copy=options
        for key in ["forecastLocation","forecastLabel","forecastEnabled"] {copy.removeValue(forKey:key)}
        copy["forecastDeclined"]="1"
        options=copy
        forecasts.disconnect()
    }
}

enum ForecastSource {
    static func name(_ id:PanelID) -> String {
        switch id {
        case .air:return "CAMS · Open-Meteo"
        case .radar:return "RainViewer · Apple Maps"
        default:return "Open-Meteo"
        }
    }
    static func minutes(_ id:PanelID) -> Int {
        switch id {
        case .air:return 60
        case .radar:return 10
        default:return 15
        }
    }
}

// One request and one deferred refresh per placed tile, shared by the
// desktop, Hub and inspector. Leaving the last view stops both.
final class ForecastSession:ObservableObject {
    @Published var value:ForecastResult?
    @Published private var issue: SourceIssue?
    var error:String {issue?.message ?? ""}
    /// When the values came. Each card reads again by itself, so twice that time is late.
    func age(_ id:PanelID)->WorkAge {
        WorkAge(date:updated,limit:Double(ForecastSource.minutes(id)*120),failed:!error.isEmpty,reason:error.isEmpty ? nil:error)
    }
    @Published var loading=false
    @Published var updated:Date?
    var stamp:String {updated.map { Self.stamp($0) } ?? ""}
    /// A reading from another day carries its date, so it is never taken for one of today.
    static func stamp(_ date:Date,now:Date = .now,calendar:Calendar = .current,format:OrbitFormat = .current)->String {
        let time=format.time(date,zone:calendar.timeZone)
        if calendar.isDate(date,inSameDayAs:now) {return time}
        return format.date(date,zone:calendar.timeZone,template:"d MMM")+" "+time
    }
    var request:Task<Void,Never>?
    var generation=UUID()
    var location=""
    var listeners=0
    var provider:ForecastProviding = ForecastWebProvider()
    private var nextRefresh:Task<Void,Never>?
    private var channel:PanelID?
    private var lastAttempt:Date?

    func cancel() {
        request?.cancel();request=nil;generation=UUID();loading=false
        nextRefresh?.cancel();nextRefresh=nil
    }
    func disconnect() {
        channel=nil
        clear()
    }
    private func clear() {
        cancel();value=nil;updated=nil;location="";issue=nil;lastAttempt=nil
    }
    func appear(_ id:PanelID,place:ForecastPlace?) {
        listeners += 1
        guard let place else{return}
        configure(id,place:place)
    }
    func disappear() {
        listeners=max(0,listeners-1)
        if listeners==0 {
            if loading {lastAttempt=nil}
            cancel()
        }
    }
    func configure(_ id:PanelID,place:ForecastPlace) {
        if channel != id || place.coordinates != location {clear()}
        channel=id
        location=place.coordinates
        resume()
    }
    func resume() {
        guard let channel,listeners>0,!loading,!location.isEmpty else{return}
        let elapsed=Date().timeIntervalSince(lastAttempt ?? .distantPast)
        let interval=error.isEmpty ? Double(ForecastSource.minutes(channel)*60) : 180
        if elapsed < 0 || elapsed >= interval {load(channel,location);return}
        nextRefresh?.cancel()
        nextRefresh=Task { @MainActor [weak self] in
            do {try await Task.sleep(for:.seconds(interval-elapsed))} catch{return}
            guard !Task.isCancelled else{return}
            self?.resume()
        }
    }
    func load(_ id:PanelID,_ address:String) {
        guard !loading || address != location else{return}
        if location != address {clear()} else {cancel()}
        // A failure stays until an answer comes, so old values do not look fresh while they are asked for again.
        location=address;loading=true
        let identity=generation, provider=self.provider
        request=Task { @MainActor [weak self] in
            let result:Result<ForecastResult,Error>
            do {result = .success(try await provider.read(id,at:address))}
            catch {result = .failure(error)}
            guard let self,!Task.isCancelled,identity==generation else{return}
            switch result {
            case .success(let reading):value=reading;updated=Date();issue=nil
            case .failure(let problem):issue=SourceIssue(problem)
            }
            lastAttempt=Date()
            loading=false
            resume()
        }
    }
    deinit {request?.cancel();nextRefresh?.cancel()}
}

struct ForecastSettings:View {
    @ObservedObject var tile:Tile
    let id:PanelID
    @State private var point: ForecastPlace?
    @ObservedObject var feed:ForecastSession
    init(tile:Tile,id:PanelID){self.tile=tile;self.id=id;self.feed=tile.forecasts}
    /// The moment in the city that the values on the card belong to.
    private var measured:ForecastCityTime? {
        guard id == .weather,let place=tile.forecastPlace,feed.location==place.coordinates,
              case .weather(let model)? = feed.value else {return nil}
        return model.measured
    }
    var body:some View {
        if id != .desk {
            VStack(alignment:.leading,spacing:9) {
                Text(orbitText("Konum","Location")).font(.headline)
                PlaceChooser(current:point) { point = $0.place }
                let service=ForecastSource.name(id)
                let minutes=ForecastSource.minutes(id)
                if let point {
                    let same = tile.forecastPlace == point
                    if !same {
                        Text(orbitText("Kart açıkken koordinatlar \(service) ile \(minutes) dakikada bir paylaşılır.",
                                       "While the card is open, coordinates are shared with \(service) every \(minutes) minutes."))
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    HStack {
                        if tile.forecastPlace != nil {
                            Button(orbitText("Bağlantıyı kes","Disconnect")){tile.disconnectForecast()}
                        }
                        Spacer()
                        if feed.loading {ProgressView().controlSize(.small)}
                        if !tile.isPreview || !same {
                            Button(action:{
                                if same {feed.load(id,point.coordinates)}
                                else {tile.connectForecast(name:point.name,latitude:point.latitude,longitude:point.longitude)}
                            }) {
                                Text(tile.isPreview ? orbitText("Eklenince bağlan","Connect on placement") :
                                        (same ? orbitText("Yenile","Refresh") : orbitText("Bağlan","Connect")))
                            }.disabled(same && feed.loading)
                        }
                    }
                }
                if tile.isPreview,let place=tile.forecastPlace {
                    Label(place.displayName,systemImage:"checkmark.circle").foregroundStyle(.green)
                }
                if let measured {
                    LabeledContent(orbitText("Veri zamanı","Data time"),value:measured.label(year:true)).font(.callout).monospacedDigit()
                }
                if !feed.error.isEmpty {Text(feed.error).font(.caption).foregroundStyle(.orange)}
                if id == .radar {
                    Link("RainViewer",destination:URL(string:"https://www.rainviewer.com/")!)
                } else {
                    HStack {
                        Link("Open-Meteo",destination:URL(string:"https://open-meteo.com/")!)
                        if id == .air {Link("CAMS ENSEMBLE",destination:URL(string:"https://open-meteo.com/en/docs/air-quality-api")!)}
                        Link("CC BY 4.0",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!)
                    }.font(.caption)
                    Text(orbitText("Veriler yuvarlanarak grafikle gösterilir.","Values are rounded and charted."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .onAppear {
                point = tile.forecastPlace ?? ForecastPlace.parse(tile.options["forecastLocation"] ?? "", name:tile.options["forecastLabel"] ?? "")
            }
            .onChange(of:tile.forecastPlace){_,value in point = value}
        }
    }
}
