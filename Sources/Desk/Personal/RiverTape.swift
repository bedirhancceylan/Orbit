import QuartzCore
import SwiftUI

/// How a mark is filled. The painted scene and the pictures of the layers share it.
enum RiverInk: Equatable {
    case plain(RiverTint)
    /// Sky or water, from one height to another.
    case band([RiverTint], Double, Double)
    /// A light that fades out towards the radius.
    case glow(RiverTint, Double)
    /// A line that fades out towards its end.
    case streak(RiverTint, CGPoint)

    private static func fade(_ tint: RiverTint) -> [RiverTint] { [tint, tint.opacity(0.42), tint.opacity(0)] }

    /// Nothing of it can be seen, like light on water where land lies.
    var isClear: Bool {
        switch self {
        case let .plain(tint), let .glow(tint, _), let .streak(tint, _): return tint.alpha <= 0
        case .band: return false
        }
    }

    var shading: GraphicsContext.Shading {
        switch self {
        case let .plain(tint): return .color(tint.color)
        case let .band(tints, top, bottom):
            return .linearGradient(Gradient(colors: tints.map(\.color)), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom))
        case let .glow(tint, radius):
            return .radialGradient(Gradient(colors: Self.fade(tint).map(\.color)), center: .zero, startRadius: 0, endRadius: radius)
        case let .streak(tint, end):
            return .linearGradient(Gradient(colors: [tint.color, tint.opacity(0).color]), startPoint: .zero, endPoint: end)
        }
    }

    func draw(_ path: CGPath, _ width: Double, in context: CGContext) {
        context.addPath(path)
        if width > 0 {
            context.setLineWidth(width)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.replacePathWithStrokedPath()
        }
        func gradient(_ tints: [RiverTint]) -> CGGradient? {
            CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: tints.map(\.cgColor) as CFArray, locations: nil)
        }
        switch self {
        case let .plain(tint):
            context.setFillColor(tint.cgColor)
            context.fillPath()
        case let .band(tints, top, bottom):
            context.clip()
            guard let light = gradient(tints) else { return }
            context.drawLinearGradient(light, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        case let .glow(tint, radius):
            context.clip()
            guard let light = gradient(Self.fade(tint)) else { return }
            context.drawRadialGradient(light, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        case let .streak(tint, end):
            context.clip()
            guard let light = gradient([tint, tint.opacity(0)]) else { return }
            context.drawLinearGradient(light, start: .zero, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }
}

extension RiverTint {
    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}

/// What a brush writes down when it does not paint: the marks once, and for every asked
/// moment where each of them lies.
final class RiverTape {
    struct Place {
        var matrix = CGAffineTransform.identity
        var opacity = 1.0
        /// Only a window has one.
        var height = 0.0
    }
    enum Mark {
        case shape(Path, RiverInk, Double), film(RiverFilm, from: Double), reel(RiverReel), window(CGRect, RiverReel)
    }
    private(set) var writing = true
    private(set) var marks: [Mark] = []
    private(set) var places: [Place] = []

    func rewind(writing: Bool) {
        self.writing = writing
        places.removeAll(keepingCapacity: true)
    }
    func note(_ place: Place, _ mark: Mark? = nil) {
        places.append(place)
        if writing, let mark { marks.append(mark) }
    }
}

/// A short loop in which the shapes themselves change, like a wing, a blink or a ring on the
/// water: a strip of small pictures, side by side. Core Animation shows one after the other. A
/// line with a new outline would have to be drawn again by the Mac for every frame.
final class RiverFilm {
    let period: Double
    /// When each picture begins, as a share of the round, and the end of the last one.
    let times: [Double]
    /// Where a picture lies on the sheet of the loop.
    private(set) var rect = CGRect.zero
    private(set) var image: CGImage?
    fileprivate let inks: [RiverInk], density: Double

    /// `span` is the part of a round in which something changes. Then its last picture stays.
    init(_ page: RiverBrush, period: Double, span: Double, cells: Int, like old: RiverFilm?, _ draw: (RiverBrush, Double) -> Void) {
        self.period = period
        let end = span / period
        // A strip that does not fill its round needs one more picture for the rest.
        let moments = (0..<cells).map { end * (Double($0) + 0.5) / Double(cells) } + (end < 1 ? [end] : [])
        times = (0...cells).map { end * Double($0) / Double(cells) } + (end < 1 ? [1] : [])
        let tapes = moments.map { share -> RiverTape in
            let tape = RiverTape()
            draw(page.onto(tape, at: share * period), share)
            return tape
        }
        density = page.density
        inks = tapes.first?.marks.compactMap { if case let .shape(_, ink, _) = $0 { return ink } else { return nil } } ?? []
        // The shapes never depend on the light. At night their colours stay for hours.
        if let old, old.inks == inks, old.density == density { (rect, image) = (old.rect, old.image); return }
        rect = tapes.reduce(CGRect.null) { $0.union(RiverReel.bounds($1.marks, $1.places, $1.marks.indices, in: .infinite)) }
        guard !rect.isNull else { rect = .zero; return }
        image = RiverReel.strip(tapes.map { ($0.marks, $0.places) }, rect, density)
    }

    /// The share of the strip that shows one picture.
    func cell(_ i: Int) -> CGRect {
        let count = Double(times.count - 1)
        return CGRect(x: Double(i) / count, y: 0, width: 1 / count, height: 1)
    }
    /// Seconds of the round that have passed at `now`, for a loop that began at `from`.
    func passed(at now: Double, from: Double) -> Double {
        let rounds = (now - from) / period
        return (rounds - rounds.rounded(.down)) * period
    }
    func cell(at now: Double, from: Double) -> CGRect {
        let share = passed(at: now, from: from) / period
        return cell(max(0, (times.firstIndex { $0 > share } ?? times.count - 1) - 1))
    }
}

/// The recordings of one visitor. Those with a name do not depend on the light and stay as
/// long as the visitor. They are made on one queue, never by the thread of the cards.
final class RiverShelf {
    static let painter = DispatchQueue(label: "orbit.river", qos: .userInitiated)
    /// With Reduce Motion the whole scene is one moment. Its loops need no recording.
    let frozen: Bool
    /// Pixels for one point of the sheet.
    var density = 2.0
    /// The clock of the scene at which the layers are built.
    var now = 0.0
    private var kept: [String: RiverReel] = [:], films: [String: RiverFilm] = [:]
    private var ready: Set<String> = []
    /// How often a motion was recorded from its start to its end.
    private(set) var recordings = 0

    init(frozen: Bool = false) { self.frozen = frozen }

    /// A new light paints every picture again.
    func open(now: Double, density: Double) {
        self.now = now
        self.density = density
        ready = []
    }
    func reel(_ name: String?, _ record: (RiverReel?) -> RiverReel) -> RiverReel {
        guard let name else { return record(nil) }
        if ready.contains(name), let reel = kept[name] { return reel }
        let old = kept[name], reel = record(old)
        if reel.isNew { recordings += 1 }
        kept[name] = reel
        ready.insert(name)
        return reel
    }
    /// The same strip serves every place that asks for it in this size.
    func film(_ name: String, _ density: Double, _ record: (RiverFilm?) -> RiverFilm) -> RiverFilm {
        let key = "film \(name) \(density)"
        if ready.contains(key), let film = films[key] { return film }
        let film = record(films[key])
        films[key] = film
        ready.insert(key)
        return film
    }
}

/// One loop of the scene, ready for layers. Marks that never move against each other are
/// one picture. Of the moments only those are kept that a straight way would miss.
final class RiverReel {
    struct Track: Equatable {
        let key: String
        let times: [Double]
        /// What the values show, in numbers. Two equal tracks need no new animation.
        let numbers: [Double]
        let values: [Any]
        static func == (a: Track, b: Track) -> Bool { a.key == b.key && a.times == b.times && a.numbers == b.numbers }
    }
    enum Kind { case picture, film, reel, window }
    fileprivate struct Look: Equatable {
        let ink: RiverInk, width: Double, matrix: CGAffineTransform, opacity: Double
    }
    struct Part {
        let kind: Kind
        /// Where a picture lies at rest, or what a window shows.
        var rect = CGRect.zero
        var image: CGImage?
        /// A strip of pictures and the second at which it began.
        var film: RiverFilm?, start = 0.0
        var reel: RiverReel?
        var tracks: [Track] = []
        /// The place at the moment of the recording.
        var place = RiverTape.Place()
        fileprivate var marks = 0..<0
        /// What the picture shows. The same look needs no new picture.
        fileprivate var look: [Look] = []
        fileprivate var density = 0.0
        /// A steady opacity is already in the picture, another one belongs to the layer.
        fileprivate var fades = false
        /// The most that the motion enlarges the picture.
        fileprivate var growth = CGSize(width: 1, height: 1)
    }
    let period: Double, from: Double
    let parts: [Part]
    /// False if the ways of an older recording were good for this one too.
    let isNew: Bool
    /// For a long recorded motion, like a visit: how far anything in it moves from each step to
    /// the next, in points of its sheet for a second. Less than zero where nothing is to be seen.
    private let haste: [Double]
    /// How far the kept way may be from the drawn one, in points.
    static let slack = 0.05

    /// Everything stands still, apart from the loops in it. Nothing outside of `room` is kept.
    convenience init(_ page: RiverBrush, room: CGRect = .infinite, _ draw: (RiverBrush) -> Void) {
        self.init(page, period: 0, from: 0, steps: 0, room: room, like: nil, draw)
    }

    init(_ page: RiverBrush, period: Double, from: Double, steps: Int, room: CGRect = .infinite, like old: RiverReel?, _ draw: (RiverBrush) -> Void) {
        self.period = period
        self.from = from
        let tape = RiverTape()
        func play(_ time: Double, writing: Bool = false) {
            tape.rewind(writing: writing)
            draw(page.onto(tape, at: time))
        }
        // The ends stay a little inside, on their own side of a jump.
        func moment(_ step: Int) -> Double { from + period * Double(step) / Double(max(1, steps)) + (step == steps && steps > 0 ? -1e-6 : 1e-6) }
        play(moment(0), writing: true)
        let marks = tape.marks, rest = tape.places, count = marks.count
        guard rest.count == count else { assertionFailure("Every mark needs one place"); parts = []; isNew = false; haste = []; return }

        var built: [Part], haste: [Double] = []
        if let old, old.parts.last?.marks.upperBound == count {
            built = old.parts
            haste = old.haste
            isNew = false
        } else {
            isNew = true
            built = Self.stiff(marks, rest) { visit in for step in 0...steps { play(moment(step)); visit(tape.places) } }
            for i in built.indices {
                if built[i].kind == .picture { built[i].rect = Self.bounds(marks, rest, built[i].marks, in: room) }
                if case let .film(film, _) = marks[built[i].marks.lowerBound] { built[i].rect = film.rect }
            }
            if steps > 0 {
                var ways = built.map { _ in Way() }
                for step in 0...steps {
                    play(moment(step))
                    guard tape.places.count == count else { assertionFailure("A loop may not hide a mark"); continue }
                    for i in built.indices {
                        let first = built[i].marks.lowerBound
                        ways[i].add(tape.places[first], from: rest[first], built[i])
                    }
                }
                for i in built.indices { (built[i].tracks, built[i].growth) = ways[i].tracks(built[i]) }
                // One recorded in fine steps, like a visit, has calm and quick seconds.
                if period >= 30, period / Double(steps) <= 0.1 {
                    haste = (1...steps).map { step in
                        built.indices.map { i -> Double in
                            var inner: RiverReel?
                            if case let .reel(reel) = marks[built[i].marks.lowerBound] { inner = reel }
                            if case let .window(_, reel) = marks[built[i].marks.lowerBound] { inner = reel }
                            return ways[i].haste(step, built[i], inner?.haste(at: moment(step)), period / Double(steps))
                        }.max() ?? -1
                    }
                }
            }
        }
        for i in built.indices {
            let first = built[i].marks.lowerBound
            switch marks[first] {
            case .shape:
                let look = built[i].marks.compactMap { j -> Look? in
                    guard case let .shape(_, ink, width) = marks[j] else { return nil }
                    return Look(ink: ink, width: width, matrix: rest[j].matrix, opacity: rest[j].opacity)
                }
                // At night most of the colours are the same for hours.
                guard built[i].look != look || built[i].density != page.density else { break }
                (built[i].look, built[i].density) = (look, page.density)
                built[i].rect = Self.bounds(marks, rest, built[i].marks, in: room)
                built[i].image = Self.picture(marks, rest, built[i], page.density)
            case let .film(film, from): (built[i].film, built[i].start, built[i].rect, built[i].image) = (film, from, film.rect, film.image)
            case let .reel(reel): built[i].reel = reel
            case let .window(rect, reel): (built[i].rect, built[i].reel) = (rect, reel)
            }
        }
        if steps > 0 {
            let passed = (page.now - from) / period
            play(min(max(from + (passed - passed.rounded(.down)) * period, moment(0)), moment(steps)))
        }
        for i in built.indices where tape.places.count == count {
            let first = built[i].marks.lowerBound
            built[i].place = tape.places[first].moved(from: rest[first], built[i])
        }
        parts = built
        self.haste = haste
    }

    /// Nothing if this is no long motion and holds none.
    private func haste(at time: Double) -> Double? {
        guard !haste.isEmpty else { return parts.compactMap { $0.reel?.haste(at: time) }.max() }
        let passed = (time - from) / period
        return haste[min(haste.count - 1, Int((passed - passed.rounded(.down)) * Double(haste.count)))]
    }

    /// The seconds of the scene between `now` and `end` in which something moves faster than
    /// `limit`, in points of this sheet. What is over at once, or goes no further than a few
    /// points, is not followed by any eye.
    func quick(from now: Double, to end: Double, over limit: Double) -> [Range<Double>] {
        guard !haste.isEmpty else { return Self.joined(parts.flatMap { $0.reel?.quick(from: now, to: end, over: limit) ?? [] }) }
        let step = period / Double(haste.count)
        var found: [Range<Double>] = [], begin: Double?, way = 0.0
        var k = ((now - from) / step).rounded(.down)
        while true {
            let at = from + k * step, speed = at < end ? haste[Int(k - (k / Double(haste.count)).rounded(.down) * Double(haste.count))] : -1
            if speed > limit {
                if begin == nil { (begin, way) = (at, 0) }
                way += speed * step
            } else if let first = begin {
                if way > 3 { found.append(first - 0.1..<at + 0.1) }
                begin = nil
            }
            if at >= end { break }
            k += 1
        }
        return Self.joined(found)
    }
    private static func joined(_ ranges: [Range<Double>]) -> [Range<Double>] {
        ranges.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { all, next in
            if let last = all.last, next.lowerBound - last.upperBound < 0.5 {
                all[all.count - 1] = last.lowerBound..<max(last.upperBound, next.upperBound)
            } else { all.append(next) }
        }
    }

    /// Neighbours that keep their distance at every moment are one picture. Those that fade have
    /// to do it together, like a light and its halo.
    private static func stiff(_ marks: [RiverTape.Mark], _ rest: [RiverTape.Place], _ moments: (([RiverTape.Place]) -> Void) -> Void) -> [Part] {
        var joined = marks.indices.map { $0 > 0 && marks[$0].kind == .picture && marks[$0 - 1].kind == .picture }
        var fades = marks.map { _ in false }, alike = marks.map { _ in true }
        let back = rest.map { $0.matrix.inverted() }
        moments { places in
            guard places.count == marks.count else { assertionFailure("A loop may not hide a mark"); return }
            var last = CGAffineTransform.identity
            for i in marks.indices where marks[i].kind == .picture {
                let way = back[i].concatenating(places[i].matrix)
                if joined[i], !way.isNear(last) { joined[i] = false }
                if places[i].opacity != rest[i].opacity { fades[i] = true }
                if i > 0, places[i].opacity != places[i - 1].opacity { alike[i] = false }
                last = way
            }
        }
        var groups: [Range<Int>] = []
        for i in marks.indices {
            if joined[i], alike[i] || !fades[i] && !fades[i - 1], let last = groups.popLast() { groups.append(last.lowerBound..<i + 1) } else { groups.append(i..<i + 1) }
        }
        return groups.map { Part(kind: marks[$0.lowerBound].kind, marks: $0, fades: fades[$0.lowerBound]) }
    }

    fileprivate static func bounds(_ marks: [RiverTape.Mark], _ rest: [RiverTape.Place], _ range: Range<Int>, in room: CGRect) -> CGRect {
        let whole = range.reduce(CGRect.null) { all, i in
            guard case let .shape(path, _, width) = marks[i] else { return all }
            return all.union(path.boundingRect.insetBy(dx: -width / 2, dy: -width / 2).applying(rest[i].matrix))
        }
        // A clear border, so that the edge of a turned layer is never the edge of a shape.
        let seen = whole.insetBy(dx: -0.5, dy: -0.5).intersection(room)
        return seen.isEmpty ? .zero : seen
    }

    /// What is painted from the corner of a picture on, with its first row at the top.
    private static func canvas(_ width: Double, _ height: Double, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      // The order of a display. Core Animation would have to turn another one around.
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: 1, y: -1)
        draw(context)
        return context.makeImage()
    }
    private static func paint(_ mark: RiverTape.Mark, _ place: RiverTape.Place, _ opacity: Double, in context: CGContext) {
        guard case let .shape(path, ink, width) = mark else { return }
        context.saveGState()
        context.concatenate(place.matrix)
        context.setAlpha(opacity)
        ink.draw(path.cgPath, width, in: context)
        context.restoreGState()
    }

    fileprivate static func strip(_ cells: [(marks: [RiverTape.Mark], places: [RiverTape.Place])], _ rect: CGRect, _ density: Double) -> CGImage? {
        let width = max(1, (rect.width * density).rounded(.up)), height = max(1, (rect.height * density).rounded(.up))
        return canvas(width * Double(cells.count), height) { context in
            for (i, cell) in cells.enumerated() {
                context.saveGState()
                context.translateBy(x: width * Double(i), y: 0)
                context.scaleBy(x: width / rect.width, y: height / rect.height)
                context.translateBy(x: -rect.minX, y: -rect.minY)
                for (mark, place) in zip(cell.marks, cell.places) { paint(mark, place, place.opacity, in: context) }
                context.restoreGState()
            }
        }
    }

    private static func picture(_ marks: [RiverTape.Mark], _ rest: [RiverTape.Place], _ part: Part, _ density: Double) -> CGImage? {
        let seen = part.marks.contains { i in
            guard case let .shape(_, ink, _) = marks[i] else { return false }
            return !ink.isClear && (part.fades || rest[i].opacity > 0)
        }
        guard seen, part.rect.width > 0, part.rect.height > 0 else { return nil }
        let width = max(1, (part.rect.width * density * part.growth.width).rounded(.up))
        let height = max(1, (part.rect.height * density * part.growth.height).rounded(.up))
        return canvas(width, height) { context in
            context.scaleBy(x: width / part.rect.width, y: height / part.rect.height)
            context.translateBy(x: -part.rect.minX, y: -part.rect.minY)
            for i in part.marks { paint(marks[i], rest[i], part.fades ? 1 : rest[i].opacity, in: context) }
        }
    }

    /// The places of one part at every moment.
    private struct Way {
        private var places: [RiverTape.Place] = []

        mutating func add(_ place: RiverTape.Place, from rest: RiverTape.Place, _ part: Part) {
            places.append(place.moved(from: rest, part))
        }

        /// Points in a second from the step before to this one. `inner` is that of a sheet or a window.
        func haste(_ step: Int, _ part: Part, _ inner: Double?, _ seconds: Double) -> Double {
            let old = places[step - 1], new = places[step], leaf = part.kind == .picture || part.kind == .film
            guard min(old.opacity, new.opacity) > 0.05, inner.map({ $0 >= 0 }) != false else { return -1 }
            let half = leaf ? CGSize(width: part.rect.width / 2, height: part.rect.height / 2) : CGSize(width: 50, height: 50)
            // An eye or a hoof moves with the body around it.
            if leaf, max(half.width, half.height) < 3 { return 0 }
            var a: [Double] = [], b: [Double] = []
            old.corners(half, &a)
            new.corners(half, &b)
            let x = new.matrix.tx - old.matrix.tx, y = new.matrix.ty - old.matrix.ty
            let way = max(hypot(b[0] - a[0] + x, b[1] - a[1] + y), hypot(b[2] - a[2] + x, b[3] - a[3] + y),
                          hypot(a[0] - b[0] + x, a[1] - b[1] + y), hypot(a[2] - b[2] + x, a[3] - b[3] + y))
            return way / seconds + (inner ?? 0) * max(hypot(new.matrix.a, new.matrix.b), hypot(new.matrix.c, new.matrix.d))
        }

        func tracks(_ part: Part) -> (tracks: [Track], growth: CGSize) {
            let steps = places.count - 1
            func track(_ key: String, _ slack: Double, _ number: (Int, inout [Double]) -> Void, _ value: (Int) -> Any) -> Track? {
                var all: [Double] = []
                for step in places.indices { number(step, &all) }
                let size = all.count / places.count, kept = Self.corners(all, size, slack)
                guard !kept.isEmpty else { return nil }
                return Track(key: key, times: kept.map { Double($0) / Double(steps) },
                             numbers: kept.flatMap { all[$0 * size..<($0 + 1) * size] }, values: kept.map(value))
            }
            func line(_ key: String, _ slack: Double = RiverReel.slack, _ number: (RiverTape.Place) -> Double) -> Track? {
                track(key, slack, { $1.append(number(places[$0])) }, { NSNumber(value: number(places[$0])) })
            }
            /// A body that turns around ends in a mirrored matrix, and nobody can say which way
            /// Core Animation takes there. So it jumps across while the body stands edge-on.
            func turning(_ half: CGSize) -> Track? {
                func stretch(_ x: Double, _ y: Double) -> Any { NSValue(caTransform3D: CATransform3DMakeScale((x < 0 ? -1 : 1) * max(0.01, abs(x)), y, 1)) }
                guard let way = track("transform", RiverReel.slack, { $1 += [places[$0].matrix.a * half.width, places[$0].matrix.d * half.height] },
                                      { stretch(places[$0].matrix.a, places[$0].matrix.d) }) else { return nil }
                var times = [way.times[0]], values = [way.values[0]]
                for i in 1..<way.times.count {
                    let from = way.numbers[2 * i - 2], to = way.numbers[2 * i], tall = way.numbers[2 * i + 1] / half.height
                    if from * to < 0 {
                        let edge = way.times[i - 1] + (way.times[i] - way.times[i - 1]) * from / (from - to)
                        times += [edge - 1e-7, edge + 1e-7]
                        values += [stretch(from < 0 ? -0.01 : 0.01, tall), stretch(to < 0 ? -0.01 : 0.01, tall)]
                    }
                    times.append(way.times[i])
                    values.append(way.values[i])
                }
                return Track(key: way.key, times: times, numbers: way.numbers, values: values)
            }
            var growth = CGSize(width: 1, height: 1), moves = [line("opacity", 0.006) { $0.opacity }]
            // The slack holds at the edge of a picture. The sheet of a whole animal has no edge.
            let edged = part.kind == .picture || part.kind == .film
            let half = edged ? CGSize(width: max(1, part.rect.width / 2), height: max(1, part.rect.height / 2)) : CGSize(width: 50, height: 50)
            moves += [line("position.x") { $0.matrix.tx }, line("position.y") { $0.matrix.ty }]
            if let first = places.first?.matrix.a, places.contains(where: { $0.matrix.a * first < 0 }) {
                moves.append(turning(half))
            } else if places.allSatisfy({ !$0.turns }) {
                moves += [line("transform.scale.x", RiverReel.slack / half.width) { $0.matrix.a },
                          line("transform.scale.y", RiverReel.slack / half.height) { $0.matrix.d }]
            } else if places.allSatisfy(\.isStiff) {
                moves.append(line("transform.rotation.z", RiverReel.slack / hypot(half.width, half.height)) { atan2($0.matrix.b, $0.matrix.a) })
            } else {
                moves.append(track("transform", RiverReel.slack, { places[$0].corners(half, &$1) }, { NSValue(caTransform3D: places[$0].transform) }))
            }
            if part.kind == .window { moves.append(line("bounds.size.height") { $0.height }) }
            if part.kind == .picture {
                for place in places {
                    growth.width = max(growth.width, hypot(place.matrix.a, place.matrix.b))
                    growth.height = max(growth.height, hypot(place.matrix.c, place.matrix.d))
                }
            }
            return (moves.compactMap { $0 }, growth)
        }

        /// The moments at which a line has to bend to stay within `slack` of all numbers.
        static func corners(_ all: [Double], _ size: Int, _ slack: Double) -> [Int] {
            let count = all.count / max(1, size)
            guard count > 1, (size..<all.count).contains(where: { abs(all[$0] - all[$0 - size]) > slack * 1e-4 }) else { return [] }
            var kept = [0]
            while let start = kept.last, start < count - 1 {
                var low = [Double](repeating: -.infinity, count: size), high = [Double](repeating: .infinity, count: size)
                var end = start + 1
                search: for step in start + 1..<count {
                    let span = Double(step - start)
                    var fits = true, open = true
                    for i in 0..<size {
                        let rise = (all[step * size + i] - all[start * size + i]) / span
                        if rise < low[i] || rise > high[i] { fits = false }
                        low[i] = max(low[i], rise - slack / span)
                        high[i] = min(high[i], rise + slack / span)
                        if low[i] > high[i] { open = false }
                    }
                    if fits { end = step }
                    if !open { break search }
                }
                kept.append(end)
            }
            return kept
        }
    }
}

extension RiverTape.Mark {
    var kind: RiverReel.Kind {
        switch self {
        case .shape: return .picture
        case .film: return .film
        case .reel: return .reel
        case .window: return .window
        }
    }
}

extension RiverTape.Place {
    /// A picture is moved around its middle, away from where it was at rest. A strip of them, a
    /// sheet and a window carry their whole place.
    fileprivate func moved(from rest: Self, _ part: RiverReel.Part) -> Self {
        var copy = self
        switch part.kind {
        case .picture:
            let way = rest.matrix.inverted().concatenating(matrix), middle = CGPoint(x: part.rect.midX, y: part.rect.midY).applying(way)
            copy.matrix = CGAffineTransform(a: way.a, b: way.b, c: way.c, d: way.d, tx: middle.x, ty: middle.y)
            if !part.fades { copy.opacity = 1 }
        case .film:
            let middle = CGPoint(x: part.rect.midX, y: part.rect.midY).applying(matrix)
            (copy.matrix.tx, copy.matrix.ty) = (middle.x, middle.y)
        case .reel: break
        case .window:
            let corner = part.rect.origin.applying(matrix)
            (copy.matrix.tx, copy.matrix.ty) = (corner.x, corner.y)
        }
        return copy
    }
    var turns: Bool { abs(matrix.b) > 1e-7 || abs(matrix.c) > 1e-7 }
    /// Only turned, without any stretch.
    var isStiff: Bool { abs(matrix.a - matrix.d) < 1e-6 && abs(matrix.b + matrix.c) < 1e-6 && abs(hypot(matrix.a, matrix.b) - 1) < 1e-6 }
    /// A layer carries the way to its place on its own.
    var transform: CATransform3D {
        CATransform3DMakeAffineTransform(CGAffineTransform(a: matrix.a, b: matrix.b, c: matrix.c, d: matrix.d, tx: 0, ty: 0))
    }
    /// Two corners show how far a turned or slanted picture is from where it should be.
    fileprivate func corners(_ half: CGSize, _ numbers: inout [Double]) {
        for side in [1.0, -1.0] {
            numbers.append(half.width * matrix.a + side * half.height * matrix.c)
            numbers.append(half.width * matrix.b + side * half.height * matrix.d)
        }
    }
}

extension CGAffineTransform {
    fileprivate func isNear(_ other: Self) -> Bool {
        abs(a - other.a) < 1e-6 && abs(b - other.b) < 1e-6 && abs(c - other.c) < 1e-6 && abs(d - other.d) < 1e-6
            && abs(tx - other.tx) < 1e-4 && abs(ty - other.ty) < 1e-4
    }
}
