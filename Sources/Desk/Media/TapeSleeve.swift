import SwiftUI

/// The deck flanges end at 87 and 237. Keep the tape rail clear at y = 91.
enum TapeLabelLayout {
    static let side: CGFloat = 44
    static let gap: CGFloat = 8
    static let textWidth: CGFloat = 88
    static func pointSize(for duration:Double?)->CGFloat {
        switch duration ?? 0 {
        case 360_000...:return 16
        case 36_000...:return 19
        case 3_600...:return 22
        default:return 29
        }
    }
    static var width: CGFloat {side + gap + textWidth}
}

struct TapeSleeve: View {
    let cover: CGImage?
    let example: Bool
    /// Offered only while the cover exists online and nobody has said yes yet.
    var request: (()->Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let shape=RoundedRectangle(cornerRadius:6,style:.continuous)
        ZStack {
            if example {
                SunlitSleeve()
            } else {
                shape.fill(LinearGradient(colors:[.rgb(0x493036),.rgb(0x271e28)],
                                            startPoint:.topLeading,endPoint:.bottomTrailing))
                Image(systemName:"music.note").font(.system(size:20,weight:.medium))
                    .foregroundStyle(Color.rgb(0xffbcaf))
                if let cover {
                    // A new picture dissolves in above the old one. Its
                    // identity is the image, so two songs never share it.
                    Image(decorative:cover,scale:2)
                        .resizable().interpolation(.high).scaledToFill()
                        .frame(width:TapeLabelLayout.side,height:TapeLabelLayout.side).background(Color.rgb(0x271e28))
                        .id(ObjectIdentifier(cover)).transition(.opacity)
                }
            }
        }
        .frame(width:TapeLabelLayout.side,height:TapeLabelLayout.side)
        .background(Color.rgb(0x271e28),in:shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.17),lineWidth:0.75))
        .animation(reduced ? nil:.easeInOut(duration:0.32),value:cover.map(ObjectIdentifier.init))
        .allowsHitTesting(false).accessibilityHidden(true)
        .overlay(alignment:.bottomTrailing) {
            if let request {
                Button(action:request) {
                    Image(systemName:"arrow.down.circle.fill").font(.system(size:14,weight:.semibold))
                        .symbolRenderingMode(.palette).foregroundStyle(.black,Color.rgb(0xffbcaf))
                        .frame(width:22,height:22).contentShape(Rectangle())
                }.buttonStyle(.plain).offset(x:4,y:4)
                    .help(orbitText("Kapağı internetten al","Load the cover online"))
                    .accessibilityLabel(orbitText("Kapağı internetten al","Load the cover online"))
            }
        }
    }
}

/// Fictional album artwork confined to the offline Sunlit example.
struct SunlitSleeve: View {
    var body: some View {
        Canvas { context,size in
            context.scaleBy(x:size.width/100,y:size.height/100)
            let field=Path(CGRect(x:0,y:0,width:100,height:100))
            context.fill(field,with:.linearGradient(.init(colors:[.rgb(0xa2474d),.rgb(0xff8769),.rgb(0xffc277),.rgb(0xc74e42),.rgb(0x4f2439)]),startPoint:.zero,endPoint:CGPoint(x:8,y:103)))
            context.fill(Path(ellipseIn:CGRect(x:30,y:23,width:43,height:43)),with:.color(.rgb(0xffefa9)))
            func ridge(_ points:[CGPoint], _ color:Color) {
                var path=Path()
                path.addLines(points)
                path.addLine(to:.init(x:100,y:100));path.addLine(to:.init(x:0,y:100));path.closeSubpath()
                context.fill(path,with:.color(color))
            }
            ridge([.init(x:0,y:41),.init(x:17,y:51),.init(x:24,y:48),.init(x:52,y:64),
                   .init(x:72,y:54),.init(x:83,y:55),.init(x:100,y:45)],.rgb(0xdb584a))
            ridge([.init(x:0,y:50),.init(x:31,y:62),.init(x:38,y:61),.init(x:52,y:67),
                   .init(x:70,y:61),.init(x:86,y:62),.init(x:100,y:56)],.rgb(0x802c43))
            context.fill(Path(CGRect(x:0,y:67,width:100,height:33)),with:.linearGradient(
                .init(colors:[.rgb(0xff9e69),.rgb(0xa23148)]),startPoint:.init(x:0,y:67),endPoint:.init(x:0,y:100)))
            for i in 0..<8 {
                let width=Double(21-i*2)
                let x=51-width/2+sin(Double(i)*3.7)*4
                context.fill(Path(CGRect(x:x,y:68+Double(i)*3.7,width:width,height:1.4)),
                             with:.color(Color.rgb(0xffefad).opacity(1-Double(i)*0.105)))
            }
            ridge([.init(x:0,y:63),.init(x:20,y:76),.init(x:40,y:84),.init(x:13,y:89),
                   .init(x:60,y:98),.init(x:91,y:87),.init(x:69,y:83),.init(x:100,y:70)],.rgb(0x321c31))
        }
    }
}
