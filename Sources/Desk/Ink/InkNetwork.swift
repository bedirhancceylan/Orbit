import Foundation

extension InkState {
    // Existing fixture callers can supply one measurement in megabits/sec.
    // A single point never creates a synthetic history or a looping layer.
    static func network(_ down: Double, _ up: Double) -> InkState {
        guard down.isFinite, up.isFinite, down >= 0, up >= 0 else { return .network(.warming) }
        let reading = NetworkTrafficFrame.Reading(end: 1, span: 0, down: down, up: up)
        return .network(.init(samples: [reading], now: 1, status: reading.peak == 0 ? .quiet : .active,
                              ceiling: NetworkTrafficFrame.tier(reading.peak)))
    }
}
