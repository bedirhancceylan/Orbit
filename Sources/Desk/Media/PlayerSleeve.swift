import SwiftUI

/// Local illustration shown when no player artwork is available.
struct PlayerSleeve: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x:size.width/100,y:size.height/100)
            let cover = Path(CGRect(x:0,y:0,width:100,height:100))
            c.fill(cover,with:.linearGradient(Gradient(colors:[.rgb(0xffc36d),.rgb(0xf04d4c),.rgb(0x772aab)]),
                 startPoint:.zero,endPoint:.init(x:95,y:92)))
            c.translateBy(x:50,y:50)
            func disk(_ r:CGFloat) -> Path { Path(ellipseIn:.init(x:-r,y:-r,width:2*r,height:2*r)) }
            c.fill(disk(44),with:.conicGradient(Gradient(colors:[
                .rgb(0x11111A),.rgb(0x5A546D),.rgb(0x161827),.black,.rgb(0x4B465E),.rgb(0x0D0D16),.rgb(0x11111A)
            ]),center:.zero,angle:.degrees(36)))
            for i in 0..<19 {
                c.stroke(disk(18+CGFloat(i)*1.34),with:.color(.white.opacity(i.isMultiple(of:6) ? 0.39:0.17)),lineWidth:0.4)
            }
            c.fill(disk(16.5),with:.linearGradient(Gradient(colors:[.rgb(0xFFEF96),.rgb(0xFF583F)]),
                startPoint:.init(x:0,y:-16),endPoint:.init(x:0,y:16)))
            c.rotate(by:.degrees(-32))
            c.fill(Path(roundedRect:.init(x:-12,y:-2,width:24,height:4),cornerRadius:2),with:.color(.black))
            c.fill(disk(1.6),with:.color(.white))
        }.accessibilityHidden(true)
    }
}
