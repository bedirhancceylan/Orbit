import AppKit
import SwiftUI

/// Places on the card of 320 by 168 points. The deck is drawn on a sheet of its own, which lies on the card as one
/// piece. The metal of the reels ends at the inset of the card on the left, on the right and at the top.
enum TapeLabelLayout {
    static let sheet = CGSize(width: 324, height: 148)
    private static let reel = TapeGeometry(0.5).left.center
    private static let metal: CGFloat = TapeGeometry.rim + 0.7
    static let zoom = (WidgetSize.width - 2 * CardLook.inset) / (sheet.width - 2 * (reel.x - metal))
    /// A height of the sheet on the card.
    static func height(_ y: CGFloat) -> CGFloat { CardLook.inset + (y - reel.y + metal) * zoom }
    /// The middle of the reels, of the cover and of the song.
    static let middle = height(reel.y)
    static let side: CGFloat = 44
    static let gap: CGFloat = 8
    static let textWidth: CGFloat = 76
    static var width: CGFloat {side + gap + textWidth}
    /// The times stand under the two ends of the line, the controls end at the inset.
    static let times = height(TapeGeometry.rail) + 13
    static let controls: CGFloat = 138

    /// Text beside the title. The roles are made for the dark faces, the light finish has a grey of its own.
    static func quiet(_ scheme: ColorScheme) -> Color? { scheme == .light ? Color.black.opacity(0.66) : nil }

    /// Two lines for a long name, unless a word would be torn apart. Then it is better cut at its end.
    static func lines(_ title: String) -> Int {
        let font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        let widest = title.split(separator: " ").map { (String($0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return widest <= textWidth ? 2 : 1
    }
}

struct TapeSleeve: View {
    let cover: CGImage?
    let example: Bool
    /// The player has been told to go on. Until it names the next song this one keeps its cover.
    var waits = false
    /// Offered only while the cover exists online and nobody has said yes yet.
    var request: (()->Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var last: CGImage?

    var body: some View {
        let shape=RoundedRectangle(cornerRadius:8,style:.continuous), cover=self.cover ?? (waits ? last:nil)
        ZStack {
            if example {
                SunlitSleeve()
            } else {
                Image(systemName:"music.note").font(.system(size:18,weight:.medium))
                    .foregroundStyle(InkColor.hex(CardLook.quiet))
                if let cover {
                    // A new picture dissolves in above the old one. Its
                    // identity is the image, so two songs never share it.
                    Image(decorative:cover,scale:2)
                        .resizable().interpolation(.high).scaledToFill()
                        .frame(width:TapeLabelLayout.side,height:TapeLabelLayout.side).background(InkColor.hex(CardLook.active))
                        .id(ObjectIdentifier(cover)).transition(.opacity)
                }
            }
        }
        .frame(width:TapeLabelLayout.side,height:TapeLabelLayout.side)
        .background(InkColor.hex(CardLook.active),in:shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.1),lineWidth:0.75))
        .animation(CardLook.motion(.arrive,reduced:reduced),value:cover.map(ObjectIdentifier.init))
        .onChange(of:self.cover.map(ObjectIdentifier.init),initial:true) {
            if let cover=self.cover {last=cover} else if !waits {last=nil}
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .overlay(alignment:.bottomTrailing) {
            if let request {
                Button(action:request) {
                    Image(systemName:"arrow.down.circle.fill").font(.system(size:14,weight:.semibold))
                        .symbolRenderingMode(.palette).foregroundStyle(InkColor.hex(CardLook.onAccent),InkColor.hex(CardLook.accent))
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
