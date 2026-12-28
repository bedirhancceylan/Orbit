import SwiftUI

private struct ClockPlace: Identifiable {
    let name: String
    let zone: TimeZone
    let lat: Double
    let lon: Double
    var id: String { name }
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return cal
    }

    init(_ name: String, _ zone: String, _ lat: Double, _ lon: Double) {
        self.name = name
        self.zone = TimeZone(identifier: zone) ?? .gmt
        self.lat = lat
        self.lon = lon
    }

    static let places = [
        ClockPlace("İstanbul","Europe/Istanbul",41.01,28.98),
        ClockPlace("Ankara","Europe/Istanbul",39.93,32.86),
        ClockPlace("İzmir","Europe/Istanbul",38.42,27.14),
        ClockPlace("Antalya","Europe/Istanbul",36.89,30.71),
        ClockPlace("Bursa","Europe/Istanbul",40.19,29.06),
        ClockPlace("Trabzon","Europe/Istanbul",41.0,39.72),
        ClockPlace("Londra","Europe/London",51.51,-0.12),
        ClockPlace("Paris","Europe/Paris",48.86,2.35),
        ClockPlace("Berlin","Europe/Berlin",52.52,13.4),
        ClockPlace("Roma","Europe/Rome",41.9,12.5),
        ClockPlace("New York","America/New_York",40.71,-74.01),
        ClockPlace("San Francisco","America/Los_Angeles",37.77,-122.42),
        ClockPlace("São Paulo","America/Sao_Paulo",-23.55,-46.63),
        ClockPlace("Kahire","Africa/Cairo",30.04,31.24),
        ClockPlace("Cape Town","Africa/Johannesburg",-33.92,18.42),
        ClockPlace("Dubai","Asia/Dubai",25.2,55.27),
        ClockPlace("Yeni Delhi","Asia/Kolkata",28.61,77.21),
        ClockPlace("Tokyo","Asia/Tokyo",35.68,139.69),
        ClockPlace("Seul","Asia/Seoul",37.57,126.98),
        ClockPlace("Singapur","Asia/Singapore",1.35,103.82),
        ClockPlace("Sidney","Australia/Sydney",-33.87,151.21)
    ]
}

extension ClockTile {
    private var place: ClockPlace {
        if let zone = tile.options["skyZone"], TimeZone(identifier: zone) != nil,
           let point = ForecastPlace.parse(tile.options["skyCoordinates"] ?? "", name: tile.options["city"] ?? "") {
            return ClockPlace(point.displayName, zone, point.latitude, point.longitude)
        }
        return ClockPlace.places.first { $0.id == tile.options["city"] } ?? ClockPlace.places[0]
    }

    private var placeMenu: some View {
        let city = place
        let current = ForecastPlace(name: city.name, latitude: city.lat, longitude: city.lon)
        let shortcuts = ClockPlace.places.map {
            PlaceMatch(place: .init(name: $0.name, latitude: $0.lat, longitude: $0.lon),
                       region: $0.zone.identifier, zone: $0.zone.identifier)
        }
        return PlaceChooser(current: current, shortcuts: shortcuts, needsZone: true) { match in
            guard let zone = match.zone else { return }
            var copy = tile.options
            copy["city"] = match.place.displayName
            copy["skyZone"] = zone
            copy["skyCoordinates"] = match.place.coordinates
            tile.options = copy
        }.frame(maxWidth: 190)
    }

    func sun(_ now: Date) -> some View {
        let city = place
        let noon = city.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        // Use the solar date even when local noon falls on another UTC date.
        let solarDate = noon.addingTimeInterval(city.lon * 240)
        let sky = ClockSun(solarDate)
        let yesterday = ClockSun(solarDate.addingTimeInterval(-86400))
        let interval = sky.interval(city.lat, city.lon)
        let previous = yesterday.interval(city.lat, city.lon)
        let day = sky.interval(city.lat, city.lon, altitude: 6)
        let twilight = sky.interval(city.lat, city.lon, altitude: -4)
        return VStack(spacing: 12) {
            HStack {
                placeMenu
                Spacer()
                Text(time(now, zone: city.zone)).font(.title2.bold()).monospacedDigit()
            }
            if let interval, let previous {
                let minutes = Int((interval.duration / 60).rounded())
                let change = Int((interval.duration - previous.duration).rounded())
                let progress = min(1, max(0, now.timeIntervalSince(interval.start) / interval.duration))
                ClockArc(fraction: progress, solar: true).frame(height: 93)
                    .opacity(interval.contains(now) ? 1 : 0.44)
                HStack {
                    Label(time(interval.start, zone: city.zone), systemImage: "sunrise.fill")
                    Spacer()
                    Label(time(interval.end, zone: city.zone), systemImage: "sunset.fill")
                }.font(.title3.bold())
                Divider()
                HStack {
                    Text("Gündüz  \(minutes/60) sa \(minutes%60) dk")
                    Spacer()
                    Text(String(format: "%@%d dk %d sn", change < 0 ? "−" : "+",abs(change)/60,abs(change)%60))
                        .foregroundStyle(.secondary).help("Düne göre değişim")
                }.fontWeight(.semibold)
                if let day, let twilight {
                    Text("ALTIN SAATLER").font(.caption.bold()).foregroundStyle(.secondary)
                    HStack {
                        Text("\(time(twilight.start, zone: city.zone)) – \(time(day.start, zone: city.zone))")
                        Spacer()
                        Image(systemName: "sun.max.fill").foregroundStyle(.orange)
                        Spacer()
                        Text("\(time(day.end, zone: city.zone)) – \(time(twilight.end, zone: city.zone))")
                    }.monospacedDigit()
                }
                Text("Yaklaşık yerel saatler").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Bu tarihte güneş ufku geçmiyor.")
            }
        }
    }

    func moon(_ now: Date) -> some View {
        let city = place
        let phase = ClockMoon(now).phase
        let lit = 0.5 * (1 - cos(2 * .pi * phase))
        let names = ["Yeni ay","Büyüyen hilal","İlk dördün","Büyüyen şişkin ay","Dolunay","Küçülen şişkin ay","Son dördün","Küçülen hilal"]
        let day = city.calendar.dateInterval(of: .day, for: now) ?? DateInterval(start: now,duration: 86400)
        let crossing = ClockMoon.horizon(during: day, lat: city.lat, lon: city.lon)
        return VStack(spacing: 12) {
            HStack {
                placeMenu
                Spacer()
                Text("Ay takvimi").foregroundStyle(.secondary)
            }
            HStack(spacing: 18) {
                ClockMoonDisk(fraction: phase, south: city.lat < 0).frame(width: 115, height: 115)
                VStack(alignment: .leading, spacing: 6) {
                    Text(names[Int((phase*8).rounded())%8]).font(.title3.bold())
                    Text(String(format: "%%%.1f aydınlık", lit*100)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Label(crossing.rise.map { time($0, zone: city.zone) } ?? "—", systemImage: "moonrise.fill")
                Spacer()
                Label(crossing.set.map { time($0, zone: city.zone) } ?? "—", systemImage: "moonset.fill")
            }.font(.title3.bold())
            Divider()
            ForEach([0.5, 0.0], id: \.self) { target in
                let date = ClockMoon.next(target, after: now)
                HStack {
                    Text(target == 0.5 ? "Sonraki dolunay" : "Sonraki yeni ay")
                    Spacer()
                    Text(date.formatted(Date.FormatStyle(timeZone: city.zone).day().month(.wide).locale(ClockMath.tr))).fontWeight(.semibold)
                }
            }
            Text("Yaklaşık yerel saatler").font(.caption).foregroundStyle(.secondary)
        }
    }

    func map(_ now: Date) -> some View {
        let city = place
        let sky = ClockSun(now)
        return VStack(spacing: 14) {
            HStack {
                Label("Dünya", systemImage: "globe.europe.africa").font(.headline)
                Spacer()
                Text("UTC  " + time(now, zone: .gmt)).fontWeight(.medium)
            }
            ClockEarth(sky: sky, place: city, accent: tile.tint)
                .frame(height: 161).background(Color.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
            HStack {
                placeMenu
                Spacer()
                Image(systemName: sky.elevation(city.lat, city.lon) > 0 ? "sun.max.fill" : "moon.stars.fill").foregroundStyle(tile.tint)
                Text(time(now, zone: city.zone)).font(.title2.bold())
            }
            HStack {
                ForEach([6,10,17], id: \.self) { i in
                    let city = ClockPlace.places[i]
                    VStack {
                        Text(city.name).font(.caption).foregroundStyle(.secondary)
                        Text(time(now, zone: city.zone)).font(.headline)
                    }.frame(maxWidth: .infinity)
                }
            }
        }.monospacedDigit()
    }

    func stars(_ now: Date) -> some View {
        let paused = reduceMotion || int("pause", 0) == 1
        let t = paused ? 0 : now.timeIntervalSinceReferenceDate
        return Button {
            tile.options["pause"] = paused ? "0" : "1"
        } label: {
            Canvas { context, size in
                let field = Path(roundedRect: CGRect(origin: .zero, size: size),cornerRadius: 17)
                context.clip(to: field)
                let sky = Gradient(colors: [Color(red:0.04,green:0.06,blue:0.15), tile.tint.opacity(0.42),.indigo.opacity(0.48)])
                context.fill(field,with: .linearGradient(sky,startPoint: .zero,endPoint: CGPoint(x:size.width*0.1,y:size.height*1.4)))
                for i in 1...112 {
                    let x = Double((i*173) % 307) / 307 * size.width
                    let y = (sin(Double(i*i*73)) * 0.49 + 0.5) * size.height
                    let glow = 0.63 + 0.35*sin(t * Double(i%7+1)/4 + Double(i))
                    let r = i % 11 == 0 ? 1.6 : 0.85
                    let star = Path(ellipseIn: CGRect(x: x-r,y: y-r,width: 2*r,height: 2*r))
                    context.fill(star,with: .color(.white.opacity(glow)))
                    if i % 11 == 0 {
                        let glowSpot = Path(ellipseIn: CGRect(x: x-4,y: y-4,width: 8,height: 8))
                        context.fill(glowSpot,with: .color(.white.opacity(glow*0.12)))
                    }
                }
                let fly = t.truncatingRemainder(dividingBy: 11)
                if fly < 1.2 && !paused {
                    let start = CGPoint(x: size.width - (fly-0.2)*size.width, y: (fly-0.2)*size.height)
                    let end = CGPoint(x: size.width - fly*size.width, y: fly*size.height)
                    var streak = Path()
                    streak.move(to: start); streak.addLine(to: end)
                    context.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, .white]),startPoint: start,endPoint: end),lineWidth: 1.5)
                }
            }.contentShape(Rectangle())
        }.help(paused ? "Yıldızları hareket ettir" : "Gökyüzünü duraklat")
    }
}

private struct ClockMoonDisk: View {
    let fraction: Double
    let south: Bool
    var body: some View {
        Canvas { context, size in
            let r = size.width / 2 - 1
            context.translateBy(x: size.width/2, y: size.height/2)
            if (fraction > 0.5) != south { context.scaleBy(x: -1, y: 1) }
            let disk = Path(ellipseIn: CGRect(x: -r,y: -r,width: 2*r,height: 2*r))
            context.fill(disk, with: .color(Color(red: 0.14,green: 0.16,blue: 0.26)))
            var lit = Path()
            lit.move(to: CGPoint(x: 0,y: -r))
            lit.addArc(center: .zero, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            for n in 0...60 {
                let a = Double(n) * .pi / 60
                lit.addLine(to: CGPoint(x: r * sin(a) * cos(fraction * 2 * .pi), y: r*cos(a)))
            }
            lit.closeSubpath()
            context.fill(lit, with: .linearGradient(Gradient(colors: [.white, Color(red:0.82,green:0.8,blue:0.68)]),
                                                    startPoint: CGPoint(x:r,y:-r),endPoint: CGPoint(x:0,y:r)))
            context.clip(to: lit)
            for i in 1...23 {
                let x = sin(Double(i*41)) * r, y = cos(Double(i*7)) * r
                let radius = Double(i%6+1) * 1.5
                context.fill(Path(ellipseIn: CGRect(x:x-radius,y:y-radius,width: 2*radius,height:2*radius)),with: .color(.gray.opacity(0.14)))
            }
        }.shadow(color: .white.opacity(0.18),radius: 8)
    }
}

private struct ClockEarth: View {
    let sky: ClockSun
    let place: ClockPlace
    let accent: Color

    // Hand sketched continent outlines. The tile is a time display, not navigation data.
    private static let land: [(Int,Int)] = {
        let shapes: [[(Int,Int)]] = [
            [(-170,66),(-154,72),(-127,69),(-109,75),(-93,72),(-79,78),(-65,70),(-83,58),(-78,52),(-65,62),(-53,48),(-75,40),(-81,26),(-98,28),(-89,20),(-77,8),(-85,8),(-105,20),(-117,33),(-126,52),(-143,59),(-169,55)],
            [(-74,79),(-28,84),(-17,74),(-42,59),(-53,66)],
            [(-80,8),(-70,12),(-58,7),(-50,0),(-34,-6),(-48,-24),(-54,-31),(-68,-55),(-74,-48),(-74,-18),(-82,-5)],
            [(-17,15),(-8,35),(10,37),(35,31),(43,11),(51,12),(40,-4),(35,-23),(27,-34),(15,-34),(10,-4),(3,5),(-12,6)],
            [(44,-13),(50,-15),(46,-26),(43,-25)],
            [(-10,36),(-9,44),(2,49),(15,55),(6,61),(24,71),(43,67),(64,70),(91,77),(115,73),(143,72),(177,67),(166,55),(155,50),(145,57),(129,35),(119,21),(107,11),(101,3),(94,20),(86,23),(77,8),(68,23),(57,25),(46,13),(36,32),(24,37),(21,43),(16,39),(8,44),(2,42)],
            [(-8,50),(-6,58),(2,55),(0,50)], [(-24,64),(-17,67),(-14,64)],
            [(130,31),(140,41),(145,44),(140,35)],
            [(99,5),(107,-5),(122,-8),(120,6),(113,7),(109,0)],
            [(130,-2),(153,-5),(145,-10),(135,-7)],
            [(112,-22),(114,-35),(129,-31),(141,-39),(154,-30),(150,-16),(142,-11),(138,-18),(131,-12)],
            [(166,-47),(172,-39),(178,-36),(175,-44)]
        ]
        var path = Path()
        for polygon in shapes {
            for (i,p) in polygon.enumerated() {
                let xy = CGPoint(x:p.0, y:p.1)
                if i == 0 { path.move(to: xy) } else { path.addLine(to: xy) }
            }
            path.closeSubpath()
        }
        var dots: [(Int,Int)] = []
        for lat in stride(from:-80,through:80,by:4) {
            for lon in stride(from:-176,through:176,by:4) where path.contains(CGPoint(x:lon,y:lat)) {
                dots.append((lat,lon))
            }
        }
        return dots
    }()

    var body: some View {
        Canvas { context, size in
            func xy(_ lat: Double, _ lon: Double) -> CGPoint {
                CGPoint(x:(lon+180)/360*size.width, y:(90-lat)/180*size.height)
            }
            var night = Path()
            for x in stride(from:-180, to:180, by:2) {
                let lon = Double(x)
                let h = (lon-sky.longitude)*ClockSun.degree
                let boundary = atan(-cos(h)/tan(sky.declination))/ClockSun.degree
                let y = xy(boundary,lon).y
                night.addRect(CGRect(x:xy(0,lon).x,y:sky.declination > 0 ? y : 0,
                                    width:size.width/180+0.25,height:sky.declination > 0 ? size.height-y : y))
            }
            context.fill(night,with: .color(.black.opacity(0.27)))
            for (lat,lon) in Self.land {
                let p = xy(Double(lat),Double(lon))
                let day = sky.elevation(Double(lat),Double(lon)) > 0
                context.fill(Path(ellipseIn: CGRect(x:p.x-1.23,y:p.y-1.23,width:2.46,height:2.46)),
                             with:.color(day ? accent : .primary.opacity(0.34)))
            }
            let sun = xy(sky.declination/ClockSun.degree, sky.longitude)
            context.draw(Image(systemName:"sun.max.fill"), in:CGRect(x:sun.x-8,y:sun.y-8,width:16,height:16))
            let location = xy(place.lat,place.lon)
            context.fill(Path(ellipseIn: CGRect(x:location.x-3,y:location.y-3,width:6,height:6)),with: .color(.orange))
        }.clipShape(RoundedRectangle(cornerRadius: 15))
    }
}
