import CoreGraphics

/// Where the tiles of a card stand. The number of names decides alone, so there
/// is no page, nothing scrolls and no cell stays empty without a reason.
struct WorkSceneGrid: Equatable {
    enum Size { case large, medium, small }
    enum Way { case left, right, up, down }
    static let room = CGSize(width: 288, height: 248)
    /// Names that get a tile. The card allows no more than twelve.
    let count: Int
    let columns: Int
    let rows: Int
    let height: CGFloat
    let gap: CGFloat

    init(_ names: Int) {
        count = min(12, max(1, names))
        columns = count < 3 ? 1 : 2
        rows = count < 5 ? 2 : (count + 1) / 2
        height = [2: 120, 3: 77, 4: 56, 5: 44, 6: 36][rows] ?? 36
        gap = rows < 5 ? 8 : 6
    }

    var size: Size { height > 100 ? .large : height > 60 ? .medium : .small }
    var radius: CGFloat { height > 60 ? 20 : 14 }
    /// Lines of a name.
    var lines: Int { height > 50 ? 2 : 1 }

    func frame(_ index: Int) -> CGRect {
        let width = columns == 1 ? Self.room.width : (Self.room.width - 8) / 2
        return CGRect(x: CGFloat(index % columns) * (width + 8), y: CGFloat(index / columns) * (height + gap), width: width, height: height)
    }
    /// The cell that no name uses. It offers to add one.
    var spare: CGRect? { count < rows * columns ? frame(count) : nil }

    /// The tile that an arrow key reaches. At the edge the focus stays.
    func next(_ index: Int, _ way: Way) -> Int {
        let target = switch way {
        case .left: index - 1
        case .right: index + 1
        case .up: index - columns
        case .down: index + columns
        }
        return (0..<count).contains(target) ? target : index
    }
}
