import SwiftUI
import UniformTypeIdentifiers

/// Buttons keep the same hit area while the label responds to pointer and key presses.
struct UtilityButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InteractiveLabel(label: configuration.label, pressed: configuration.isPressed)
    }

    private struct InteractiveLabel: View {
        let label: ButtonStyleConfiguration.Label
        let pressed: Bool
        @State private var hovering = false
        @Environment(\.accessibilityReduceMotion) private var reduced
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            label
                .brightness(enabled && hovering ? 0.09 : 0)
                .scaleEffect(reduced || !pressed ? 1 : 0.965)
                .opacity(pressed ? 0.8 : 1)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .animation(reduced ? nil : .easeOut(duration: 0.13), value: hovering)
                .animation(reduced ? nil : .easeOut(duration: 0.09), value: pressed)
        }
    }
}

/// Render file types from names alone. Never read a file, thumbnail or network URL
/// during layout. All objects share a 64 × 64 design space.
enum UtilityIllustration: Equatable {
    case pdf, image, text, other, clipboard, folder

    static func document(_ name: String) -> Self {
        let ext = (name as NSString).pathExtension.lowercased()
        if ext == "pdf" { return .pdf }
        if ["txt", "md", "rtf", "doc", "docx", "pages"].contains(ext) { return .text }
        if let type = UTType(filenameExtension: ext), type.conforms(to: .image) { return .image }
        return .other
    }
}

struct UtilityArtwork: View {
    let kind: UtilityIllustration
    let side: CGFloat

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 64, y: size.height / 64)
            let drawing = PaperDrawing(context: context)
            switch kind {
            case .pdf, .text, .other: drawing.page(kind)
            case .image: drawing.photo()
            case .clipboard: drawing.clipboard()
            case .folder: drawing.folder()
            }
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct PaperDrawing {
    var context: GraphicsContext
    typealias Point = CGPoint

    private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    private func coat(_ shape: Path, _ colors: [Int], rim: Double = 0.5) {
        let bounds = shape.boundingRect
        let gradient = Gradient(colors: colors.map { Color.rgb($0) })
        context.fill(shape, with: .linearGradient(gradient, startPoint: bounds.origin,
                                                   endPoint: Point(x: bounds.maxX, y: bounds.maxY)))
        context.stroke(shape, with: .color(.white.opacity(rim)), lineWidth: 0.85)
    }

    private func backplate(_ path: Path, tint: Int, angle: Double) {
        var copy = context
        copy.translateBy(x: 32, y: 32)
        copy.rotate(by: .degrees(angle))
        copy.translateBy(x: -32, y: -32)
        copy.fill(path, with: .color(.rgb(tint)))
        copy.stroke(path, with: .color(.white.opacity(0.34)), lineWidth: 0.85)
    }

    func page(_ kind: UtilityIllustration) {
        let red = kind == .pdf
        let ink = red ? 0xe04757 : kind == .text ? 0x7856e4 : 0x287bcc
        backplate(rect(11, 7, 39, 51, 5), tint: ink, angle: -10)
        var paper = Path()
        paper.move(to: Point(x: 18, y: 4))
        paper.addLine(to: Point(x: 39, y: 4))
        paper.addLine(to: Point(x: 54, y: 19))
        paper.addLine(to: Point(x: 54, y: 54))
        paper.addQuadCurve(to: Point(x: 49, y: 59), control: Point(x: 54, y: 59))
        paper.addLine(to: Point(x: 18, y: 59))
        paper.addQuadCurve(to: Point(x: 13, y: 54), control: Point(x: 13, y: 59))
        paper.addLine(to: Point(x: 13, y: 9))
        paper.addQuadCurve(to: Point(x: 18, y: 4), control: Point(x: 13, y: 4))
        coat(paper, red ? [0xffffff, 0xffe3d9, 0xffacaa] : [0xffffff, 0xe5e5ff, 0xb8b7fa])
        var dogear = Path()
        dogear.move(to: Point(x: 39, y: 4))
        dogear.addLine(to: Point(x: 39, y: 15))
        dogear.addQuadCurve(to: Point(x: 43, y: 19), control: Point(x: 39, y: 19))
        dogear.addLine(to: Point(x: 54, y: 19))
        dogear.closeSubpath()
        coat(dogear, [0xffffff, red ? 0xfd8787 : 0xa494ee])
        context.fill(rect(19, 14, 14, 3, 1.5), with: .color(.rgb(ink)))
        for i in 0..<(red ? 2 : 5) {
            let y = CGFloat(i) * 6 + 24
            context.fill(rect(19, y, i == 4 ? 17 : 28, 2.5, 1.25), with: .color(.rgb(ink).opacity(0.64)))
        }
        if red {
            coat(rect(6, 36, 39, 18, 4), [0xff6d51, 0xea2542, 0xb20642])
            context.draw(Text(verbatim: "PDF").font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundColor(.white), at: Point(x: 25.5, y: 45))
        }
    }

    func photo() {
        backplate(rect(7, 8, 48, 46, 5), tint: 0x6f80fd, angle: -12)
        coat(rect(7, 11, 51, 46, 5), [0xffffff, 0xf2f5ff, 0xc4ceea])
        let frame = rect(10, 14, 45, 38, 3)
        var art = context
        art.clip(to: frame)
        let sky = Gradient(colors: [.rgb(0x6337c8), .rgb(0xff7968), .rgb(0xffdb82)])
        art.fill(frame, with: .linearGradient(sky, startPoint: .init(x: 18, y: 14), endPoint: .init(x: 18, y: 44)))
        art.fill(Path(ellipseIn: CGRect(x: 35, y: 20, width: 12, height: 12)), with: .color(.rgb(0xfff2ac)))
        for (y, hue) in [(CGFloat(29), 0x824099), (CGFloat(35), 0x432e77), (CGFloat(42), 0x1f205f)] {
            var ridge = Path()
            ridge.move(to: .init(x: 8, y: y))
            ridge.addCurve(to: .init(x: 59, y: y - 3), control1: .init(x: 34, y: y - 11),
                           control2: .init(x: 28, y: y + 22))
            ridge.addLine(to: .init(x: 59, y: 54))
            ridge.addLine(to: .init(x: 8, y: 54))
            art.fill(ridge, with: .color(.rgb(hue)))
        }
    }

    func clipboard() {
        backplate(rect(12, 10, 42, 50, 7), tint: 0x4330a0, angle: 10)
        coat(rect(9, 7, 45, 53, 6), [0xd5acff, 0x9874ff, 0x6741de, 0x4b2ba4])
        coat(rect(13, 12, 37, 43, 3), [0xffffff, 0xdadfff, 0xbbb1ed])
        for row in 0..<4 {
            let y = 24 + CGFloat(row) * 7
            context.fill(rect(18, y, 3, 3, 1.5), with: .color(.rgb(0xa184f4)))
            context.fill(rect(24, y, row == 3 ? 13 : 20, 2.5, 1.25), with: .color(.rgb(0x6f5cba)))
        }
        coat(rect(25, 3, 13, 12, 6), [0xefffff, 0x8b94ba])
        coat(rect(20, 8, 23, 9, 3), [0x8287a6, 0xf3fbff, 0x919bb8, 0xdbedff])
        context.fill(rect(29.5, 4.5, 4, 3, 1.5), with: .color(.rgb(0x504974)))
    }

    func folder() {
        var back = Path()
        back.move(to: .init(x: 5, y: 49))
        back.addLine(to: .init(x: 5, y: 16))
        back.addQuadCurve(to: .init(x: 10, y: 11), control: .init(x: 5, y: 11))
        back.addLine(to: .init(x: 24, y: 11))
        back.addLine(to: .init(x: 30, y: 16))
        back.addLine(to: .init(x: 54, y: 16))
        back.addQuadCurve(to: .init(x: 59, y: 21), control: .init(x: 59, y: 16))
        back.addLine(to: .init(x: 59, y: 49))
        coat(back, [0x81d4ff, 0x385bef])
        backplate(rect(11, 20, 41, 22, 3), tint: 0xbbdcff, angle: -7)
        coat(rect(12, 22, 43, 23, 3), [0xffffff, 0x85cbff])
        coat(rect(4, 26, 56, 28, 5), [0x98eeff, 0x4fb5ff, 0x2b6bf2])
        context.fill(rect(26, 39, 12, 2, 1), with: .color(.white))
        context.fill(rect(31, 34, 2, 12, 1), with: .color(.white))
    }
}
