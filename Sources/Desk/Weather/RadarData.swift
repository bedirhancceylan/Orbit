import Foundation
import ImageIO

/// The last radar pictures as a row of times. A picture that did not arrive keeps
/// its place, so a gap is never passed over in silence.
struct RadarTrack: Equatable {
    struct Step: Equatable {
        let time: Date
        let available: Bool
    }
    let steps: [Step]

    /// The source takes a picture every ten minutes.
    private static let interval: TimeInterval = 600

    init(_ slots: [(time: Date, available: Bool)]) {
        var steps = [Step]()
        for slot in slots {
            // A time that the source left out of its list is a gap as well.
            if let last = steps.last?.time {
                let missing = Int((slot.time.timeIntervalSince(last) / Self.interval).rounded()) - 1
                for step in 0..<min(6, max(0, missing)) {
                    steps.append(Step(time: last.addingTimeInterval(Double(step + 1) * Self.interval), available: false))
                }
            }
            steps.append(Step(time: slot.time, available: slot.available))
        }
        self.steps = steps
    }

    var first: Int? { steps.firstIndex { $0.available } }
    var last: Int? { steps.lastIndex { $0.available } }
    /// How many pictures can be shown.
    var count: Int { steps.filter(\.available).count }

    func after(_ index: Int) -> Int? { steps.indices.first { $0 > index && steps[$0].available } }
    func before(_ index: Int) -> Int? { steps.indices.last { $0 < index && steps[$0].available } }
    /// The chosen picture while it exists, otherwise the newest one.
    func shown(_ chosen: Int?) -> Int? {
        if let chosen, steps.indices.contains(chosen), steps[chosen].available { return chosen }
        return last
    }
    /// Minutes between a picture and the newest one.
    func behind(_ index: Int) -> Int {
        guard let last, steps.indices.contains(index) else { return 0 }
        return Int((steps[last].time.timeIntervalSince(steps[index].time) / 60).rounded())
    }
    /// The words beside the time, the whole ones first.
    func relation(_ index: Int, format: OrbitFormat = .current) -> [String] {
        let minutes = behind(index)
        if minutes == 0 { return [format.english ? "Latest frame" : "Son görüntü"] }
        let span = format.minutes(minutes)
        return format.english ? [span + " earlier", "−" + span] : ["Sondan " + span + " önce", span + " önce"]
    }
}

/// How far a picture reaches. It is one tile of zoom level 7 with the city in its middle.
enum RadarScale {
    static let picture: CGFloat = 288
    struct Ring: Equatable {
        let kilometers: Int
        let radius: CGFloat
    }
    /// The projection of the pictures ends there.
    static func covers(_ place: ForecastPlace) -> Bool { abs(place.latitude) <= 84.9 }

    static func pointsPerKilometer(_ latitude: Double) -> CGFloat {
        let tile = 40_075 * cos(latitude * Double.pi / 180) / 128
        return picture / CGFloat(tile)
    }
    /// The two widest round distances that fit, the inner one first.
    static func rings(_ latitude: Double, within room: ClosedRange<CGFloat> = 20...76) -> [Ring] {
        let scale = pointsPerKilometer(latitude)
        let all = [5, 10, 25, 50].map { Ring(kilometers: $0, radius: CGFloat($0) * scale) }
        return Array(all.filter { room.contains($0.radius) }.suffix(2))
    }
}

/// A radar picture. It is read once when it arrives, never on the main thread.
struct RadarPicture {
    /// Nil if the picture could not be read.
    let image: CGImage?
    /// False if no pixel shows rain. The city may also lie outside the coverage.
    let wet: Bool

    init(image: CGImage?, wet: Bool) {
        self.image = image
        self.wet = wet
    }
    init(_ data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let file = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: file.width, height: file.height, bitsPerComponent: 8, bytesPerRow: file.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let memory = context.data else {
            self.init(image: nil, wet: false)
            return
        }
        let area = CGRect(x: 0, y: 0, width: file.width, height: file.height)
        context.clear(area)
        context.draw(file, in: area)
        let size = file.width * file.height * 4
        let bytes = memory.bindMemory(to: UInt8.self, capacity: size)
        let wet = stride(from: 3, to: size, by: 4).contains { bytes[$0] > 0 }
        self.init(image: context.makeImage(), wet: wet)
    }
}
