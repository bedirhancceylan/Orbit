import CoreGraphics

/// Feasible window origins on one display, in backing pixels. Build once per
/// drag (or geometry change). A pointer move only projects onto cached strips.
struct FreePlacement {
    private struct Strip {
        var x: ClosedRange<CGFloat>
        let runs: [ClosedRange<CGFloat>]

        /// Runs are sorted and disjoint. Only the two bordering a gap can win.
        func nearestY(_ y: CGFloat) -> CGFloat {
            var low = 0, high = runs.count
            while low < high {
                let mid = (low + high) / 2
                if runs[mid].upperBound < y { low = mid + 1 } else { high = mid }
            }
            if low == runs.count { return runs[low - 1].upperBound }
            let next = runs[low].lowerBound
            if next <= y { return y.rounded() }
            if low == 0 { return next }
            let previous = runs[low - 1].upperBound
            return y - previous <= next - y ? previous : next
        }
    }

    private let density: CGFloat
    private var strips = [Strip]()

    /// A group moves as a rigid shape. Its size constrains the outer frame;
    /// member rectangles relative to that frame leave the gaps usable.
    init(in bounds: CGRect, size: CGSize, avoiding: [CGRect], padding: CGFloat = 6,
         density: CGFloat = 1, members: [CGRect] = []) {
        self.density = density
        guard density.isFinite, density >= 1, padding.isFinite,
              !bounds.isEmpty, !bounds.isInfinite, size.width > 0, size.height > 0 else { return }
        let left = ceil(bounds.minX * density), endX = floor((bounds.maxX - size.width) * density) + 1
        let bottom = ceil(bounds.minY * density), endY = floor((bounds.maxY - size.height) * density) + 1
        guard left < endX, bottom < endY, left.isFinite, endX.isFinite, bottom.isFinite, endY.isFinite else { return }

        let extent = CGRect(origin: .zero, size: size)
        let parts = members.isEmpty ? [extent] : members
        guard parts.allSatisfy({ !$0.isEmpty && extent.contains($0) }) else { return }

        // An obstacle excludes translations strictly between its minimum
        // minus a member's maximum and its maximum minus the member's minimum.
        // Half-open integer intervals keep exact edge contact legal.
        let gap = max(0, padding)
        var events = [(x: CGFloat, from: CGFloat, to: CGFloat, delta: Int)]()
        var edges: Set<CGFloat> = [bottom, endY]
        for box in avoiding where !box.isEmpty && !box.isInfinite {
            guard box.minX.isFinite, box.minY.isFinite, box.maxX.isFinite, box.maxY.isFinite else { continue }
            for part in parts {
                let x0 = max(left, floor((box.minX - gap - part.maxX) * density) + 1)
                let x1 = min(endX, ceil((box.maxX + gap - part.minX) * density))
                let y0 = max(bottom, floor((box.minY - gap - part.maxY) * density) + 1)
                let y1 = min(endY, ceil((box.maxY + gap - part.minY) * density))
                guard x0 < x1, y0 < y1 else { continue }
                if x0 == left && x1 == endX && y0 == bottom && y1 == endY { return }
                events.append((x0, y0, y1, 1))
                events.append((x1, y0, y1, -1))
                edges.insert(y0)
                edges.insert(y1)
            }
        }
        guard !events.isEmpty else {
            strips = [Strip(x: left...(endX - 1), runs: [bottom...(endY - 1)])]
            return
        }

        // Sweep between distinct x edges. Prefix sums over compressed y edges
        // count overlapping icons, including coincident items in Finder stacks.
        events.sort { $0.x < $1.x }
        events.append((endX, bottom, endY, 0))
        let ys = edges.sorted()
        let index = Dictionary(uniqueKeysWithValues: ys.enumerated().map { ($1, $0) })
        var changes = [Int](repeating: 0, count: ys.count)
        var start = left
        for event in events {
            if start < event.x {
                var runs = [ClosedRange<CGFloat>]()
                var depth = 0, lower = bottom
                for i in ys.indices {
                    let newDepth = depth + changes[i]
                    if depth == 0, newDepth > 0, lower < ys[i] { runs.append(lower...(ys[i] - 1)) }
                    if depth > 0, newDepth == 0 { lower = ys[i] }
                    depth = newDepth
                }
                if lower < endY { runs.append(lower...(endY - 1)) }
                if !runs.isEmpty {
                    if let last = strips.last, last.x.upperBound + 1 == start, last.runs == runs {
                        strips[strips.count - 1].x = last.x.lowerBound...(event.x - 1)
                    } else {
                        strips.append(Strip(x: start...(event.x - 1), runs: runs))
                    }
                }
                start = event.x
            }
            // Each event inserted both endpoints in edges above.
            changes[index[event.from]!] += event.delta
            changes[index[event.to]!] -= event.delta
        }
    }

    /// Exact squared Euclidean distance from the requested origin. Ascending
    /// strip order breaks ties consistently, independent of Finder item order.
    func nearest(to proposedOrigin: CGPoint) -> CGPoint? {
        let px = proposedOrigin.x * density, py = proposedOrigin.y * density
        guard px.isFinite, py.isFinite else { return nil }
        let rounded = px.rounded()
        var best: CGPoint?
        var distance = CGFloat.infinity
        for strip in strips {
            let x = max(strip.x.lowerBound, min(strip.x.upperBound, rounded))
            let dx = x - px
            if dx * dx >= distance { continue }
            let y = strip.nearestY(py)
            let dy = y - py
            let cost = dx * dx + dy * dy
            if cost < distance {
                distance = cost
                best = CGPoint(x: x / density, y: y / density)
            }
        }
        return best
    }
}
