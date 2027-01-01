import SwiftUI

/// One picker for profile defaults, individual widgets and local sky calculations.
struct PlaceChooser: View {
    let current: ForecastPlace?
    var shortcuts = PlaceMatch.shortcuts
    var needsZone = false
    var capsule = false
    let select: (PlaceMatch) -> Void
    @State private var visible = false

    var body: some View {
        Button { visible = true } label: {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(capsule ? .white : Color.accentColor)
                Text(current?.displayName ?? orbitText("Şehir seç", "Choose city"))
                    .lineLimit(1).truncationMode(.tail)
                    // A card can hand down white, which is unreadable on the light surface.
                    .foregroundStyle(capsule ? Color.white : Color.primary)
                Spacer(minLength: 2)
                Image(systemName: "chevron.down").font(.caption.weight(.medium)).opacity(0.7)
            }
            .font(.system(size: 13, weight: .medium)).padding(.horizontal, 11)
            .frame(maxWidth: .infinity).frame(height: 32)
            .background(.primary.opacity(capsule ? 0.13 : 0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(.primary.opacity(0.13)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(orbitText("Dünya genelinde şehir veya posta kodu ara", "Find a city or postal code worldwide"))
        .popover(isPresented: $visible) {
            PlaceBrowser(current: current, shortcuts: shortcuts, needsZone: needsZone) {
                visible = false
                select($0)
            } close: { visible = false }
        }
    }
}

struct PlaceBrowser: View {
    let current: ForecastPlace?
    let shortcuts: [PlaceMatch]
    let needsZone: Bool
    let choose: (PlaceMatch) -> Void
    let close: () -> Void
    @StateObject private var search = PlaceSearchSession()
    @FocusState private var focused: Bool
    @State private var manual = false
    @State private var name = ""
    @State private var coordinates = ""
    @State private var hovered: String?

    private var rows: [PlaceMatch] {
        if let results = search.results { return results.filter { !needsZone || $0.zone != nil } }
        let query = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        return shortcuts.filter { query.isEmpty || $0.place.name.localizedStandardContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "globe.europe.africa.fill").font(.title2).foregroundStyle(.blue.gradient)
                Text(orbitText("Konum seç", "Choose location")).font(.headline)
                Spacer()
                Button(action: close) { Image(systemName: "xmark.circle.fill").font(.title3) }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel(orbitText("Kapat", "Close"))
            }
            if manual { manualForm } else { searchForm }
            if !needsZone {
                Divider()
                Button {
                    manual.toggle()
                    search.cancel()
                    focused = !manual
                } label: {
                    Label(manual ? orbitText("Şehir aramaya dön", "Back to city search") :
                            orbitText("Koordinatla seç", "Use coordinates"),
                          systemImage: manual ? "chevron.backward" : "scope")
                }.buttonStyle(.link).font(.callout)
            }
        }
        .foregroundStyle(.primary).font(.body).tint(.blue)
        .padding(16).frame(width: 345)
        .onAppear {
            name = current?.name ?? ""
            coordinates = current?.coordinates ?? ""
            focused = true
        }
        .onDisappear { search.cancel() }
        .onExitCommand { close() }
    }

    private var searchForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(orbitText("Şehir, ilçe veya posta kodu", "City, town or postal code"), text: $search.query)
                        .textFieldStyle(.plain).focused($focused).onSubmit { search.submit() }
                    if !search.query.isEmpty {
                        Button { search.query = ""; focused = true } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .accessibilityLabel(orbitText("Aramayı temizle", "Clear search"))
                    }
                }.padding(8).background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                Button(orbitText("Ara", "Search")) { search.submit() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(PlaceSearch.term(search.query) == nil || search.loading)
            }
            Text(orbitText("Yalnızca Ara veya Return ile yazdığın metin Open-Meteo’ya gider. GPS kullanılmaz.",
                           "Only Search or Return sends the text to Open-Meteo. No GPS access."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            results.frame(height: 203)
            HStack(spacing: 5) {
                Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/en/docs/geocoding-api")!)
                Text("·")
                Link("GeoNames", destination: URL(string: "https://www.geonames.org/")!)
                Spacer()
                if let current { Text(current.displayName).foregroundStyle(.secondary).lineLimit(1) }
            }.font(.caption)
        }.submitScope()
    }

    @ViewBuilder private var results: some View {
        let matches = rows
        if search.loading {
            ProgressView(orbitText("Şehirler aranıyor…", "Searching cities…")).lateSign().frame(maxWidth: .infinity)
        } else if let message = search.problem {
            VStack(spacing: 9) {
                Image(systemName: "wifi.exclamationmark").font(.title)
                Text(message).multilineTextAlignment(.center)
                Button(orbitText("Tekrar dene", "Retry")) { search.submit() }.buttonStyle(.bordered)
                Button(orbitText("Hazır şehirleri göster", "Show quick picks")) { search.query = "" }.buttonStyle(.link)
            }.frame(maxWidth: .infinity)
        } else if matches.isEmpty {
            VStack(spacing: 7) {
                Image(systemName: "globe").font(.largeTitle).foregroundStyle(.secondary)
                if search.results != nil {
                    Text(orbitText("Konum bulunamadı", "No locations found")).font(.headline)
                    Text(orbitText("Şehir adından sonra ülkeyi eklemeyi dene.\nParis, France", "Try adding the country after the city.\nParis, France"))
                } else if PlaceSearch.term(search.query) == nil {
                    Text(orbitText("Şehir adı 2–100 karakter olmalı.", "Enter a name with 2–100 characters."))
                } else {
                    Text(orbitText("Tüm dünyada aramak için Return’a bas.", "Press Return to search worldwide."))
                }
            }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(search.results == nil ? orbitText("Hazır şehirler", "Quick picks") : orbitText("Sonuçlar", "Results"))
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(matches) { option in
                            Button { choose(option) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: option.place.coordinates == current?.coordinates ? "checkmark.circle.fill" : "mappin.circle")
                                        .font(.title3).foregroundStyle(.blue)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(option.place.name).font(.body.weight(.medium)).lineLimit(1)
                                        Text(option.region).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(.tertiary)
                                }.padding(.horizontal, 9).padding(.vertical, 5)
                                .background(.blue.opacity(hovered == option.id ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 9))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain).onHover { hovered = $0 ? option.id : nil }
                        }
                    }
                }.id(search.results == nil)
            }
        }
    }

    private var manualForm: some View {
        let point = ForecastPlace.parse(coordinates, name: name)
        return VStack(alignment: .leading, spacing: 8) {
            TextField(orbitText("Konum adı (isteğe bağlı)", "Location label (optional)"), text: $name)
            TextField(orbitText("Enlem, boylam", "Latitude, longitude"), text: $coordinates)
            Text(orbitText("Örnek 41.0082, 28.9784", "Example 41.0082, 28.9784"))
                .font(.caption).foregroundStyle(point == nil && !coordinates.isEmpty ? Color.orange : Color.secondary)
            Button(orbitText("Bu konumu seç", "Use this location")) {
                if let point { choose(.init(place: point, region: "")) }
            }.buttonStyle(.borderedProminent).disabled(point == nil)
        }.textFieldStyle(.roundedBorder)
    }
}
