import SwiftUI

/// A static 320 × 168 composition per catalogue identity. All instants,
/// places and samples are fixtures. No desktop, timer or provider is created.
struct CatalogToolArt:View {
    let entry:CatalogEntry
    var detail=false
    @Environment(\.catalogPulse) private var pulse
    @ViewBuilder var body:some View {
        switch entry {
        case .tool(let kind):
            let format=OrbitFormat.current
            let emphasis=pulse
            let page=detail && kind == .web
            Canvas {context,_ in
                let art=ToolIllustration(canvas:context,format:format,pulse:emphasis)
                if page {art.webPage()}
                else {art.draw(kind,detail:detail)}
            }.frame(width:page ? 352:320,height:page ? 352:168)
                .accessibilityHidden(true).allowsHitTesting(false)
        default:EmptyView()
        }
    }
}

private struct ToolIllustration {
    let canvas:GraphicsContext
    let format:OrbitFormat
    let pulse:CGFloat
    private let light=Color.rgb(0xf7f9fc),muted=Color.rgb(0xbbc2cf),faint=Color.rgb(0x303645)
    private let aqua=Color.rgb(0x66e8f1),mint=Color.rgb(0x7cf2c4),gold=Color.rgb(0xffd779)
    private let blue=Color.rgb(0x88b9ff),rose=Color.rgb(0xff839d),peach=Color.rgb(0xffac71),dim=Color.rgb(0x242933)
    private let coral=Color.rgb(0xff8762),violet=Color.rgb(0xc0a8ff),ink=Color.rgb(0x090b10)
    private func tr(_ turkish:String,_ english:String)->String {format.english ? english:turkish}
    private var calendar:Calendar {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        cal.firstWeekday=format.firstWeekday
        return cal
    }
    private func fixture(_ day:Int=29,_ hour:Int=14,_ minute:Int=53,_ second:Int=36)->Date {
        calendar.date(from:.init(year:2026,month:12,day:day,hour:hour,minute:minute,second:second))
            ?? Date(timeIntervalSinceReferenceDate:0)
    }
    private func time(_ date:Date)->String {format.time(date,zone:.gmt)}
    private func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Color,
                       _ weight:Font.Weight = .semibold,_ anchor:UnitPoint = .leading,
                       maxWidth:CGFloat=280,design:Font.Design = .default) {
        let text=Text(text).font(.system(size:size,weight:weight,design:design)).monospacedDigit()
            .tracking(size>=28 ? -size*0.037:0).foregroundColor(color)
        let resolved=canvas.resolve(text)
        let width=resolved.measure(in:CGSize(width:4096,height:120)).width
        let f=min(1,maxWidth/max(1,width))
        var c=canvas
        c.translateBy(x:x,y:y)
        c.scaleBy(x:f,y:f)
        c.draw(resolved,at:.zero,anchor:anchor)
    }
    private func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ color:Color) {
        canvas.fill(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r,style:.continuous),with:.color(color))
    }
    private func circle(_ x:Double,_ y:Double,_ r:Double,_ color:Color) {
        canvas.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)),with:.color(color))
    }
    private func glow(_ x:Double,_ y:Double,_ r:Double,_ color:Color) {
        let circle=Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
        canvas.fill(circle,with:.radialGradient(Gradient(colors:[color,.clear]),center:.init(x:x,y:y),startRadius:0,endRadius:r))
    }
    private func line(_ a:CGPoint,_ b:CGPoint,_ width:Double,_ color:Color) {
        var p=Path();p.move(to:a);p.addLine(to:b)
        canvas.stroke(p,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
    }
    private func polar(_ center:CGPoint,_ radius:Double,_ degrees:Double)->CGPoint {
        let radians=degrees*Double.pi/180
        return CGPoint(x:center.x+radius*sin(radians),y:center.y-radius*cos(radians))
    }
    private func ring(_ center:CGPoint,_ radius:Double,_ start:Double,_ end:Double,_ width:Double,_ color:Color) {
        guard end>start else{return}
        var p=Path()
        p.addArc(center:center,radius:radius,startAngle:.degrees(start-90),endAngle:.degrees(end-90),clockwise:false)
        canvas.stroke(p,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
    }

    func draw(_ kind:Kind,detail:Bool) {
        switch kind {
        case .note:note()
        case .quote:quote()
        case .photos:photos()
        case .apps:apps()
        case .shortcut:shortcut()
        case .home:home()
        case .git:git()
        case .reading:reading()
        case .clipboard:clipboard()
        case .dropZone:dropZone()
        case .folder:folder()
        case .trash:trash()
        case .calculator:calculator()
        case .convert:convert()
        case .password:password()
        case .dropTools:dropTools(detail:detail)
        case .terminal:terminal()
        case .compare:compare()
        case .reminders:reminders()
        case .github:github()
        case .pulls:pulls()
        case .uptime:uptime()
        case .web:web()
        case .news:news()
        case .revenue:revenue()
        case .mirror:mirror()
        default:break
        }
    }
    private func path(_ points:[(Double,Double)],close:Bool=true)->Path {
        var p=Path()
        for (n,value) in points.enumerated() {
            let point=CGPoint(x:value.0,y:value.1)
            if n==0 {p.move(to:point)} else {p.addLine(to:point)}
        }
        if close {p.closeSubpath()}
        return p
    }
    private func trace(_ points:[(Double,Double)],_ color:Color,_ width:Double=1.8) {
        canvas.stroke(path(points,close:false),with:.color(color),
                      style:.init(lineWidth:width,lineCap:.round,lineJoin:.round))
    }
    private func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ r:Double)->Path {
        Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r,style:.continuous)
    }
    private func outline(_ shape:Path,_ color:Color,_ width:Double=1.5) {
        canvas.stroke(shape,with:.color(color),style:.init(lineWidth:width,lineCap:.round,lineJoin:.round))
    }
    private func paint(_ shape:Path,_ colors:[Color],horizontal:Bool=false) {
        let bounds=shape.boundingRect
        let end=CGPoint(x:horizontal ? bounds.maxX:bounds.minX,y:horizontal ? bounds.minY:bounds.maxY)
        canvas.fill(shape,with:.linearGradient(Gradient(colors:colors),startPoint:bounds.origin,endPoint:end))
    }
    private func place(_ x:Double,_ y:Double,scaleX:Double=1,scaleY:Double=1,angle:Double=0,
                       clip:Path?=nil,content:(Self)->Void) {
        var c=canvas
        c.translateBy(x:x,y:y)
        if angle != 0 {c.rotate(by:.degrees(angle))}
        c.scaleBy(x:scaleX,y:scaleY)
        if let clip {c.clip(to:clip)}
        content(Self(canvas:c,format:format,pulse:pulse))
    }
    private func art(_ shape:Path,_ color:Color) {
        canvas.fill(shape,with:.color(color))
    }
    private func divider(_ y:Double,_ x:Double=22,_ end:Double=298) {rect(x,y,end-x,1,0,dim)}
    private func copy(_ x:Double,_ y:Double,_ tint:Color) {
        outline(box(x,y,11,12,2),tint)
        trace([(x+4,y-4),(x+15,y-4),(x+15,y+8)],tint,1.3)
    }
    private func mark(_ x:Double,_ y:Double,_ tint:Color,_ radius:Double=17) {
        if pulse>0 {glow(x,y,radius,tint.opacity(0.55*Double(pulse)))}
    }
    private func landscape(_ w:Double,_ h:Double,r:Double=0) {
        place(0,0,scaleX:w/104,scaleY:h/66,clip:box(0,0,104,66,r)){c in
            c.paint(box(0,0,104,66,0),[.rgb(0x342e79),.rgb(0xca668f),.rgb(0xffbd82),.rgb(0xffdb8e)])
            c.circle(71,35,14,.rgb(0xffefaf))
            c.art(path([(0,19),(14,27),(23,17),(40,39),(57,25),(75,42),(98,19),(104,22),(104,66),(0,66)]),.rgb(0x76527d))
            c.art(path([(0,18),(18,35),(31,27),(53,45),(79,40),(90,34),(104,22),(104,66),(0,66)]),.rgb(0x3c386f))
            c.paint(path([(0,47),(104,47),(104,66),(0,66)]),[.rgb(0xffb18a),.rgb(0x6491bd),.rgb(0x172043)])
            for i in 0..<16 {
                let x=69+7*sin(Double(i*31))
                c.rect(x,48+Double(i),Double(i%4+1),0.4,0,light.opacity(0.85))
            }
            c.art(path([(0,37),(27,50),(14,53),(44,66),(0,66)]),.rgb(0x151e40))
            c.art(path([(104,37),(88,48),(94,50),(74,66),(104,66)]),.rgb(0x151e40))
        }
    }

    // Reading, writing and local media.
    private func note() {
        place(19,26,angle:-2.2){$0.rect(0,0,280,127,12,.rgb(0xff9e60))}
        let brown=Color.rgb(0x43280c)
        paint(box(23,20,275,127,13),[.rgb(0xffdc79),.rgb(0xffcb73)])
        rect(23,20,275,20,11,.rgb(0xffefb7))
        for n in 0..<3 {rect(37+Double(n)*38,27,32,5,2.5,n==0 ? .rgb(0xb36921):.rgb(0xedc786))}
        for n in 0..<3 {rect(37,79+Double(n)*28,241,1,0,brown.opacity(0.13))}
        label(tr("Atölye notları","Studio notes"),39,64,20,brown,.bold)
        rect(35,83,188,22,5,light.opacity(0.42*Double(pulse)))
        label(tr("Sergi afişini bitir.","Finish the poster."),39,95,17,brown)
        label(tr("Baskı için iki renk seç.","Pick two colors for print."),39,123,16,brown,.medium)
        art(path([(269,147),(298,119),(296,138),(290,147)]),.rgb(0xd98a1f))
        var fold=Path()
        fold.move(to:.init(x:269,y:147))
        fold.addQuadCurve(to:.init(x:272,y:123),control:.init(x:275,y:138))
        fold.addQuadCurve(to:.init(x:298,y:119),control:.init(x:283,y:124))
        fold.closeSubpath()
        paint(fold,[.rgb(0xfff7bd),.rgb(0xffdf86)])
        glow(248,27,17,ink.opacity(0.7));circle(248,24,10,.rgb(0xc72e21))
        glow(245,20,13,.rgb(0xffc483))
    }
    private func quote() {
        label("“",25,43,54,violet,.bold,.leading,design:.serif)
        label(tr("En son ne zaman bir","When did you last try"),25,83,25,light,.semibold,maxWidth:274,design:.serif)
        label(tr("şeyi ilk kez denedin?","something new?"),25,116,25,light,.semibold,maxWidth:274,design:.serif)
        glow(263,33,63,violet.opacity(0.11+0.12*Double(pulse)))
        for (x,y,r) in [(264.0,37.0,16.0),(239,38,7),(278,49,4)] {
            var star=Path()
            let center=CGPoint(x:x,y:y)
            star.move(to:polar(center,r,0))
            for i in 1...4 {star.addQuadCurve(to:polar(center,r,Double(i)*90),control:center)}
            star.closeSubpath()
            art(star,r==16 ? .rgb(0xd7c9ff):violet)
        }
    }
    private func alpine() {
        art(path([(-8,65),(20,48),(39,57),(62,40),(80,57),(105,64),(130,77),(154,70),(161,76),
                  (204,61),(243,73),(264,59),(288,63),(328,48),(328,112),(-8,112)]),.rgb(0x8177aa))
        art(path([(-8,81),(27,62),(45,71),(77,58),(112,81),(136,89),(160,83),(173,88),(206,74),
                  (235,59),(243,53),(250,55),(264,35),(268,33),(293,57),(311,49),(330,63),
                  (330,110),(-8,110)]),.rgb(0x475782))
        art(path([(20,48),(39,57),(62,40),(80,57),(105,64),(130,77),(84,64),(72,56),
                  (68,58),(62,48),(59,54),(55,54),(44,60),(39,59)]),.rgb(0xf8c1cd))
        art(path([(210,72),(235,59),(243,53),(250,55),(264,35),(268,33),(293,57),(279,49),
                  (273,49),(267,39),(262,51),(260,50),(248,62),(243,58),(237,64)]),.rgb(0xffcbcb))
        art(path([(208,78),(241,59),(231,72),(248,64),(270,40),(262,57),(254,63),(267,57),
                  (258,69),(242,82),(246,72),(219,84),(227,76)]),.rgb(0x9795bb).opacity(0.68))
        art(path([(-6,56),(19,61),(57,80),(67,82),(80,91),(134,102),(208,98),(235,91),(273,81),
                  (279,74),(307,62),(337,60),(337,112),(-6,112)]),.rgb(0x23385a))
        var forest=Path()
        for i in 0..<117 {
            let right=i>53
            let j=Double(right ? i-54:i)
            let x=right ? 324-j*1.7:j*1.85
            let y=right ? 92+j*0.27:83+j*0.46
            let size=(0.19+0.91*(1-j/65))*(0.47+abs(cos(Double(i)*4.73))*0.56)
            forest.addPath(path([(x,y-29*size),(x-3*size,y-14*size),(x-1.6*size,y-14*size),
                                 (x-7*size,y),(x+7*size,y),(x+1.6*size,y-14*size),(x+3*size,y-14*size)]))
        }
        art(forest,.rgb(0x0e2335))
    }
    private func photos() {
        paint(box(0,0,320,110,0),[.rgb(0x071433),.rgb(0x213e71),.rgb(0x885f93),.rgb(0xe496a2),.rgb(0xffe1a6)])
        for i in 0..<82 {
            let x=(17+Double(i*i)*13.57).truncatingRemainder(dividingBy:320)
            circle(x,abs(sin(Double(i)*1.35))*44,i%9==0 ? 0.9:0.5,light.opacity(0.32+Double(i%5)*0.12))
        }
        glow(157,70,75,.rgb(0xffd7a2).opacity(0.85))
        circle(157,64,18,.rgb(0xfff2ce))
        alpine()
        paint(box(0,108,320,64,0),[.rgb(0xda96a0),.rgb(0x515f93),.rgb(0x22405f),.rgb(0x091932)])
        place(0,202,scaleY:-0.87,clip:box(0,0,320,108,0)){$0.alpine()}
        rect(0,108,320,60,0,ink.opacity(0.35))
        for i in 0..<160 {
            let x=(Double(i)*93.51).truncatingRemainder(dividingBy:320)
            let y=109+(Double(i)*7.45).truncatingRemainder(dividingBy:59)
            rect(x,y,2+Double(i%17),0.42+Double(i%4)*0.11,0.34,i%2==1 ? .rgb(0xffc5ad).opacity(0.25):ink.opacity(0.33))
        }
        for i in 0..<32 {
            let n=Double(i)
            rect(151+sin(n*2.7)*6-n*0.2,109+n*1.23,6+abs(cos(n))*18,0.46+n*0.024,0.55,.rgb(0xffe1b0).opacity(0.89-n*0.019))
        }
        art(path([(160,92),(160,121),(142,121)]),.rgb(0xfff3df))
        art(path([(162,100),(162,121),(173,121)]),.rgb(0xeaa685))
        trace([(160,91),(160,125)],.rgb(0x182338),1.2)
        art(path([(139,123),(176,122),(171,128),(145,128)]),.rgb(0x09152a))
        rect(227,16,63,25,12.5,ink.opacity(0.65))
        label("3 / 12",259,28,13,light,.semibold,.center)
        outline(box(8,8,304,152,29),light.opacity(0.65*Double(pulse)),1.5)
    }
    private func reading() {
        let names=[tr("Gün ışığında renk","Color in daylight"),tr("Kent çizimleri","City sketches")]
        for (i,name) in names.enumerated() {
            let y=20+Double(i)*68
            let color=i==0 ? mint:violet
            place(25,y+4,angle:-7){c in
                c.paint(box(0,0,45,50,5),[color,.rgb(0x11234c)])
                c.rect(3,45,40,5,2,gold)
                c.circle(22,24,9,color.opacity(0.79))
                c.trace([(11,30),(21,20),(35,30)],light,1.3)
                c.art(path([(32,-1),(38,-1),(38,16),(35,13),(32,16)]),gold)
            }
            label(name,94,y+16,16.5,light,.semibold,maxWidth:172)
            label("example.org/"+(i==0 ? "light":"city"),94,y+38,13,muted,.medium)
            trace([(280,y+16),(287,y+23),(280,y+30)],muted)
            if i==0 {mark(58,y+6,gold)}
        }
        divider(80,85,296)
    }
    private func news() {
        label(tr("Kampüs Bülteni","Campus Bulletin"),21,29,15,aqua,.semibold,maxWidth:165)
        label(tr("Kış sergisi","Winter exhibit"),21,62,19,light,.bold,maxWidth:163)
        label(tr("kapılarını açtı","opens today"),21,84,19,light,.bold,maxWidth:163)
        divider(105,21,183)
        label(tr("Yeni dönem takvimi","New term calendar"),21,124,14,muted,.semibold,maxWidth:164)
        label(tr("Kütüphane saatleri","Library hours"),21,144,14,muted,.semibold,maxWidth:164)
        place(211,19,angle:6){c in
            c.rect(11,11,81,98,6,light)
            c.rect(14,16,75,94,4,.rgb(0x738ca3))
            c.paint(box(0,0,82,110,3),[light,.rgb(0xd5dce6)])
            c.rect(8,10,66,3,0,faint)
            c.rect(8,16,66,1,0,faint)
            c.rect(9,24,33,32,0,.rgb(0x8dbacf))
            c.circle(32,32,5,gold)
            c.art(path([(9,56),(18,36),(29,48),(36,41),(42,49),(42,56)]),.rgb(0x405f74))
            for n in 0..<6 {c.rect(47,24+Double(n)*5,n%3==2 ? 18:26,1.5,0.5,.rgb(0x697490))}
            for n in 0..<6 {
                c.rect(9,62+Double(n)*6,n==5 ? 21:31,n==0 ? 2.6:1.5,0.5,n==0 ? faint:.rgb(0x697490))
                c.rect(45,62+Double(n)*6,n%3==2 ? 17:26,1.5,0.5,.rgb(0x697490))
            }
            c.mark(31,32,gold)
        }
    }
    private func reminders() {
        label(format.date(fixture(),zone:.gmt,template:"EEE d MMM"),21,29,15,muted,.semibold,maxWidth:157)
        let entries=[tr("Kitabı iade et","Return book"),tr("Çiçekleri sula","Water plants")]
        for (i,entry) in entries.enumerated() {
            let y=59+Double(i)*55
            let date=i==0 ? fixture(29,16,0):fixture(29,18,30)
            label(time(date),21,y,23,gold,.bold,maxWidth:156)
            label(entry,21,y+24,15,light,.semibold,maxWidth:156)
        }
        let center=CGPoint(x:243,y:86)
        glow(243,86,66,gold.opacity(0.1))
        for n in 0..<60 {
            let a=Double(n)*6
            traceAt(center,n%5==0 ? 42:46,50,a,(120...195).contains(a) ? gold:muted.opacity(n%5==0 ? 0.7:0.25))
        }
        ring(center,57,120,195,2.2,gold)
        ring(center,3,0,360,1.5,muted.opacity(0.6))
        for angle in [120.0,195] {
            traceAt(center,14,49,angle,gold)
            let p=polar(center,49,angle)
            circle(p.x,p.y,4.4,angle==120 ? light:gold)
            if angle==120 {mark(p.x,p.y,gold,25)}
        }
    }
    private func traceAt(_ center:CGPoint,_ inner:Double,_ outer:Double,_ degrees:Double,_ tint:Color) {
        line(polar(center,inner,degrees),polar(center,outer,degrees),1.55,tint)
    }
    func webPage() {
        place(20,24,clip:box(0,0,312,304,22)){c in
            c.rect(0,0,312,304,0,dim)
            for i in 0..<3 {c.circle(18+Double(i)*13,23,4,[rose,gold,mint][i])}
            c.label("example.org",156,23,15,light,.semibold,.center)
            c.place(0,46){$0.landscape(312,198)}
            c.rect(0,207,312,97,0,dim)
            c.label(tr("Kıyı atölyesi","Coast studio"),20,238,24,light,.bold)
            c.label(format.date(fixture(),zone:.gmt,template:"MMMM y"),20,272,16,muted,.medium)
        }
    }
    private func web() {
        place(19,17,clip:box(0,0,282,134,17)){c in
            c.rect(0,0,282,134,0,dim)
            for i in 0..<3 {c.circle(16+Double(i)*11,15,3,[rose,gold,mint][i])}
            c.label("example.org",141,15,13,light,.semibold,.center)
            c.place(0,31){$0.landscape(282,103)}
            c.label(tr("Kıyı atölyesi","Coast studio"),15,57,18,light,.bold)
            c.label(format.date(fixture(),zone:.gmt,template:"MMMM y"),15,78,13,light,.medium)
            c.mark(193,85,gold,48)
        }
    }

    // Local launching, clipboard and file handling.
    private func apps() {
        let names=[tr("Çizim","Sketch"),tr("Kamera","Camera"),tr("Ses","Audio")]
        for (i,name) in names.enumerated() {
            let x=25+Double(i)*98
            let colors:[[Color]]=[[.rgb(0x83cfff),.rgb(0x3151be)],[.rgb(0xffe598),.rgb(0xf54e59)],
                                  [.rgb(0xd099ff),.rgb(0x593bc3)]]
            paint(box(x,26,74,77,18),colors[i])
            outline(box(x+2,28,70,72,16),light.opacity(0.15),0.8)
            label(name,x+37,122,15,light,.semibold,.center,maxWidth:88)
        }
        place(75,34,angle:38){c in
            c.paint(box(0,0,17,47,3),[.rgb(0x8596b6),light,.rgb(0xd3deff)],horizontal:true)
            c.art(path([(0,47),(17,47),(8.5,63)]),.rgb(0xf2d095))
            c.art(path([(5,57),(12,57),(8.5,63)]),ink)
            c.rect(0,0,17,7,1.8,.rgb(0xf36967))
        }
        rect(136,42,14,14,4,.rgb(0x313347));rect(132,47,56,36,9,.rgb(0x32344c))
        circle(161,65,15,.rgb(0x97abc2));circle(161,65,12,.rgb(0x1d204c))
        glow(157,61,14,.rgb(0x80d8f6));circle(157,61,2.4,light);circle(181,53,2,gold)
        for (i,h) in [16.0,30,48,24,36,20,13].enumerated() {
            rect(234+Double(i)*7.5,63-h/2,4.5,h,2.3,light.opacity(i%2==0 ? 1:0.83))
        }
        circle(62,140,2.8,mint)
        outline(box(25,26,74,77,18),light.opacity(0.62*Double(pulse)),1.5)
    }
    private func shortcut() {
        let titles=[tr("Odak","Focus"),tr("Akşam","Evening"),tr("Not al","Note"),tr("Sunum","Present")]
        for (i,title) in titles.enumerated() {
            let tint=[mint,violet,peach,blue][i]
            let x=20+144*Double(i%2),y=19+61*Double(i/2)
            rect(x,y,136,54,14,tint.opacity(0.12+(i==0 ? 0.08*Double(pulse):0)))
            for n in 0..<3 {
                let k=y+33-Double(n)*6
                let layer=path([(x+10,k),(x+23,k-6),(x+36,k),(x+23,k+6)])
                paint(layer,[light,tint]);outline(layer,ink,0.55)
            }
            label(title,x+44,y+27,14,light,.semibold,maxWidth:66)
            art(path([(x+115,y+21),(x+124,y+27),(x+115,y+33)]),tint)
        }
        circle(155,149,3,light);circle(165,149,3,muted.opacity(0.5))
    }
    private func home() {
        let titles=[tr("Masa","Desk"),tr("Salon","Lounge"),tr("Gece","Night"),
                    tr("Perde","Curtain"),tr("Kahve","Coffee"),tr("Ev","Home")]
        for (i,title) in titles.enumerated() {
            let tint=[gold,aqua,violet,blue,peach,rose][i]
            let x=20+Double(i%3)*95,y=14+Double(i/3)*70
            rect(x,y,89,65,17,tint.opacity(0.12))
            label(title,x+44.5,y+48,13.5,light,.semibold,.center,maxWidth:79)
            place(x+30,y+5,scaleX:0.8,scaleY:0.8){c in
                switch i {
                case 0:
                    c.trace([(10,32),(10,5),(24,5),(24,11)],tint)
                    c.trace([(3,32),(18,32)],tint)
                    c.art(path([(19,15),(23,6),(31,7),(34,13),(30,20)]),tint)
                    c.trace([(22,22),(20,27)],tint);c.trace([(29,24),(28,29)],tint)
                    c.mark(25,23,tint,25)
                case 1:
                    c.trace([(4,19),(4,8),(14,8),(14,19)],tint)
                    c.trace([(24,19),(24,8),(34,8),(34,19)],tint)
                    c.trace([(10,28),(5,33)],tint);c.trace([(28,28),(33,33)],tint)
                    c.outline(box(1,17,36,11,3),tint)
                    c.rect(10,18,18,5,0,tint)
                case 2:
                    var shape=Path()
                    shape.move(to:.init(x:27,y:4))
                    shape.addQuadCurve(to:.init(x:31,y:29),control:.init(x:11,y:18))
                    shape.addCurve(to:.init(x:27,y:4),control1:.init(x:8,y:39),control2:.init(x:-4,y:3))
                    c.art(shape,tint);c.trace([(29,10),(29,19)],tint);c.trace([(24,14),(34,14)],tint)
                case 3:
                    c.trace([(3,7),(35,7)],tint);c.trace([(7,7),(7,33),(31,33),(31,7)],tint)
                    c.trace([(19,7),(19,33)],tint)
                    c.art(path([(5,8),(16,8),(9,21),(14,33),(5,33)]),tint)
                    c.art(path([(33,8),(22,8),(29,21),(24,33),(33,33)]),tint)
                case 4:
                    c.outline(box(7,15,22,16,6),tint)
                    c.trace([(4,34),(32,34)],tint);c.trace([(29,17),(34,17),(34,25),(29,25)],tint)
                    c.trace([(13,3),(15,6),(13,10)],tint);c.trace([(20,3),(22,6),(20,10)],tint)
                default:
                    c.outline(path([(4,32),(4,14),(18,3),(33,14),(33,32)]),tint)
                    c.trace([(14,32),(14,22),(23,22),(23,32)],tint)
                }
            }
        }
    }
    private func clipboard() {
        place(17,39,angle:-7){c in
            c.paint(box(0,0,76,99,10),[.rgb(0x9fa7c3),.rgb(0x52617a)])
            c.outline(box(0,0,76,99,10),light.opacity(0.3+Double(pulse)*0.6))
            c.paint(box(6,6,64,86,7),[.white,.rgb(0x9fcefa)])
            c.paint(box(20,-3,35,15,5),[light,.rgb(0xaeb8cb)])
            c.circle(37,-3,7,muted);c.circle(37,-3,3,faint)
            for (i,w) in [45.0,28,37,42,18].enumerated() {
                c.rect(13,22+Double(i)*12,w,4,2,.rgb(0x7f99c8))
            }
        }
        circle(94,116,18,violet)
        label("3",94,116,18,ink,.bold,.center)
        for (i,text) in [tr("Tasarım taslağı","Design draft"),"example.org",
                         tr("Yarın ","Tomorrow ")+time(fixture(30,10,0))].enumerated() {
            let y=39+Double(i)*45
            label(text,127,y,16,light,.semibold,maxWidth:149)
            copy(282,y-5,[mint,blue,violet][i])
            if i<2 {divider(y+21,127,297)}
        }
    }
    private func document(_ suffix:String,_ color:Color) {
        paint(path([(0,0),(18,0),(26,8),(26,33),(0,33)]),[light,.rgb(0xcbd5ed)])
        art(path([(18,0),(18,8),(26,8)]),muted)
        for (i,w) in [9.0,10,17,12].enumerated() {rect(4,6+Double(i)*3,w,1,0.5,.rgb(0x8291af))}
        rect(-2,19,20,10,2.2,color)
        label(suffix,8,24,6.4,light,.black,.center)
    }
    private func dropZone() {
        for (i,text) in [tr("Taslak.pdf","Draft.pdf"),tr("Deney.csv","Data.csv"),tr("Kıyı.jpg","Coast.jpg")].enumerated() {
            let x=23+Double(i)*5,y=19+Double(i)*44
            let tint=[rose,mint,violet][i]
            rect(x,y,274-Double(i)*10,41,12,tint.opacity(0.115))
            place(x+16,y+4-(i==0 ? Double(pulse)*2.5:0)){c in
                if i<2 {c.document(i==0 ? "PDF":"CSV",i==0 ? .rgb(0xad2639):.rgb(0x137254))}
                else {c.rect(0,3,31,27,2,light);c.place(2,5){$0.landscape(27,20)}}
            }
            label(text,x+61,y+21,15,light,.semibold,maxWidth:142)
            for n in 0..<6 {circle(273-Double(i)*5+Double(n%2)*5,y+15+Double(n/2)*5,1,muted)}
        }
    }
    private func folder() {
        paint(path([(24,52),(29,45),(60,45),(72,55),(122,55),(126,59),(126,112),(24,112)]),[aqua,.rgb(0x1575da)])
        place(38,56,angle:-7){$0.rect(0,0,54,37,4,light)}
        place(57,53,angle:8){$0.rect(0,0,42,30,3,light)}
        paint(box(23,67,104,58,7),[.rgb(0x86ddff),.rgb(0x50b7f5),.rgb(0x2377cf)])
        outline(box(23,67,104,58,7),light.opacity(0.35),1)
        label(tr("Stüdyo","Studio"),148,36,20,light,.bold)
        divider(54,148,296)
        for (i,entry) in [tr("Sunum.pdf","Slides.pdf"),"Atlas.png",tr("Notlar.txt","Notes.txt")].enumerated() {
            let y=72+Double(i)*29
            let tint=i==0 ? mint:muted
            circle(152,y,2.7,tint)
            if i==0 {mark(152,y,tint)}
            label(entry,164,y,14,i==0 ? tint:light,.semibold,maxWidth:130)
        }
    }
    private func trash() {
        art(Path(ellipseIn:CGRect(x:26,y:38,width:96,height:24)),.rgb(0x617080))
        for (i,tint) in [rose,blue,light,mint].enumerated() {
            let x=[30.0,77,45,64][i],y=[38.0,26,36,44][i]
            place(x,y,angle:[-10.0,17,6,-3][i]){c in
                c.paint(path([(0,13),(8,0),(32,4),(39,15),(28,36),(5,33)]),[tint,.rgb(0x6d8293)])
                c.art(path([(8,0),(18,17),(32,4),(28,23)]),light.opacity(0.47))
            }
        }
        var basket=Path()
        basket.move(to:.init(x:26,y:50))
        basket.addQuadCurve(to:.init(x:122,y:50),control:.init(x:74,y:71))
        basket.addLine(to:.init(x:110,y:132))
        basket.addQuadCurve(to:.init(x:38,y:132),control:.init(x:74,y:150))
        basket.closeSubpath()
        paint(basket,[muted.opacity(0.66),light.opacity(0.61),muted.opacity(0.33),light.opacity(0.58),blue.opacity(0.33)],horizontal:true)
        outline(basket,muted,1.4)
        for i in 0...8 {trace([(34+Double(i)*10,59),(42+Double(i)*8,131)],light.opacity(0.31),0.9)}
        glow(200,84,72,blue.opacity(0.05+Double(pulse)*0.18))
        label("12",149,84,59,light,.bold)
        label(tr("öğe","items"),226,92,18,muted)
    }

    // Development sources use fixture values and invented identifiers only.
    private func repo() {
        for (x,y) in [(29.0,23.0),(29,41),(42,26)] {ring(.init(x:x,y:y),2.6,0,360,1.6,violet)}
        trace([(29,26),(29,38)],violet)
        var fork=Path()
        fork.move(to:.init(x:42,y:29))
        fork.addQuadCurve(to:.init(x:29,y:35),control:.init(x:42,y:35))
        outline(fork,violet)
        label("studio / atlas",57,32,18,light)
    }
    private func github() {
        repo()
        rect(231,18,65,24,8,violet.opacity(0.14))
        label("main",263,30,13,violet,.semibold,.center)
        var star=Path()
        for i in 0..<10 {
            let p=polar(.init(x:35,y:72),i%2==0 ? 11:5,Double(i)*36)
            if i==0 {star.move(to:p)} else {star.addLine(to:p)}
        }
        star.closeSubpath()
        art(star,gold)
        label("128",57,72,20,gold,.bold)
        for (x,y) in [(125.0,62.0),(125,79),(138,65)] {ring(.init(x:x,y:y),2.6,0,360,1.5,aqua)}
        trace([(125,65),(125,76)],aqua)
        trace([(138,68),(135,72),(125,73)],aqua)
        label("16",153,72,20,aqua,.bold)
        divider(97)
        ring(.init(x:35,y:125),9,0,360,1.6,mint)
        circle(35,125,2.4,mint);mark(35,125,mint)
        label(tr("Harita kontrastı","Improve map contrast"),56,125,16,light,.medium,maxWidth:194)
        label("#37",294,125,14,muted,.semibold,.trailing)
    }
    private func git() {
        trace([(41,28),(41,138)],mint,2.8)
        var branch=Path()
        branch.move(to:.init(x:41,y:46))
        branch.addCurve(to:.init(x:81,y:73),control1:.init(x:41,y:61),control2:.init(x:81,y:51))
        branch.addLine(to:.init(x:81,y:101))
        branch.addCurve(to:.init(x:41,y:126),control1:.init(x:81,y:117),control2:.init(x:41,y:108))
        outline(branch,violet,2.8)
        for y in [28.0,46,83,126,138] {circle(41,y,5,mint);circle(41,y,2,ink)}
        for y in [73.0,101] {circle(81,y,5,violet);circle(81,y,2,ink)}
        mark(81,73,violet)
        label("feature/atlas",113,37,19,light)
        for (i,text) in ["Staged","Untracked",tr("Çakışma","Conflict")].enumerated() {
            let y=75+Double(i)*29
            label(text,115,y,15,muted)
            label(["3","2","! 1"][i],291,y,16,[mint,blue,rose][i],.bold,.trailing)
        }
    }
    private func pulls() {
        repo()
        divider(56)
        for (i,text) in [tr("Hafta görünümü","Week view"),tr("Saat dilimi","Time zone")].enumerated() {
            let y=81+Double(i)*43
            let tint=i==0 ? mint:muted
            for (x,v) in [(28.0,y-7),(28,y+7),(41,y+7)] {ring(.init(x:x,y:v),2.4,0,360,1.5,tint)}
            trace([(28,y-4),(28,y+4)],tint)
            trace([(41,y+4),(41,y-4),(38,y-7),(34,y-7)],tint)
            trace([(37,y-10),(34,y-7),(37,y-4)],tint)
            if i==0 {mark(38,y,mint,25)}
            label(i==0 ? "#48":"#46",57,y,14,muted)
            label(text,99,y,15,light,.semibold,maxWidth:131)
        }
        rect(237,110,58,24,7,dim)
        label(tr("Taslak","Draft"),266,122,12,muted,.semibold,.center)
    }
    private func uptime() {
        label("example.org",24,32,16,light)
        label(tr("Son kontrol","Last check")+" · "+time(fixture(29,14,5)),296,32,12,muted,.medium,.trailing,maxWidth:153)
        label("200",22,75,46,mint,.bold)
        label("OK",126,80,17,mint)
        for i in 0..<24 {
            let x=24+Double(i)*11.46
            if i==9 || i==10 {rect(x,123,7,2,1,muted)}
            else if i==6 || i==14 {
                art(path([(x,139),(x,111),(x+3.5,105),(x+7,111),(x+7,139)]),rose)
                rect(x+3,116,1,12,0.5,ink)
            } else {paint(box(x,107,7,32,3),[.rgb(0x95ffd4),.rgb(0x2ab892)])}
            if i==23 {outline(box(x-2,105,11,36,5),mint.opacity(Double(pulse)),1.2)}
        }
    }
    private func terminal() {
        trace([(23,27),(36,39),(23,51)],mint,3)
        trace([(41,52),(62,52)],mint,3)
        label("cal",24,75,23,mint,.semibold,.leading,design:.monospaced)
        label(tr("Son çıktı","Last run"),24,107,12,muted)
        label(time(fixture(29,14,5)),24,126,15,light,.semibold,maxWidth:80)
        rect(110,15,190,138,19,.rgb(0x141921))
        let date=fixture(31)+86400
        label(format.date(date,zone:.gmt,template:"MMMM y"),205,33,14,aqua,.semibold,.center)
        let days=format.english ? ["Su","Mo","Tu","We","Th","Fr","Sa"]:["Pa","Pt","Sa","Ça","Pe","Cu","Ct"]
        for i in 0..<7 {label(days[i],131+Double(i)*24,54,11,violet,.semibold,.center)}
        let first=calendar.component(.weekday,from:date)-1
        for day in 1...31 {
            let slot=first+day-1
            label(String(day),131+Double(slot%7)*24,69+Double(slot/7)*14,11,light,.medium,.center,design:.monospaced)
        }
        mark(51,52,mint)
    }
    private func compare() {
        label(tr("1 fark","1 change"),25,31,18,light)
        label(tr("Satır 8","Line 8"),294,31,13,muted,.semibold,.trailing)
        for (i,c) in [rose,mint].enumerated() {
            let y=55+Double(i)*46
            rect(21,y,278,40,11,c.opacity(0.12))
            label(i==0 ? "−":"+",42,y+20,20,c,.bold,.center)
            label("let size =",63,y+20,15,light,.semibold,.leading,design:.monospaced)
            rect(161,y+7,36,26,5,c.opacity(0.21+(i==1 ? 0.22*Double(pulse):0)))
            label(i==0 ? "12":"16",179,y+20,16,c,.bold,.center,design:.monospaced)
        }
    }

    private func revenue() {
        label(tr("Net","Net"),24,28,14,muted)
        label("75",22,65,37,light,.bold)
        label("TRY",76,69,17,light)
        label(format.date(fixture(),zone:.gmt,template:"MMMM y"),295,30,14,muted,.medium,.trailing)
        divider(91)
        paint(box(124,103,32,18,4),[rose,.rgb(0xca4267)],horizontal:true)
        paint(box(165,103,127,18,4),[mint,.rgb(0x1c967d)],horizontal:true)
        rect(159,98,2,28,1,light)
        mark(292,112,mint)
        label(tr("İade −25","Refund −25"),24,139,13,rose)
        label(tr("Brüt +100","Gross +100"),294,139,13,mint,.semibold,.trailing)
    }
    private func calculator() {
        label("200 + 10%",23,50,24,muted)
        label("=",24,106,28,peach,.bold)
        label("220",56,102,50,light,.bold)
        place(209,17,angle:7){c in
            c.paint(box(0,0,94,122,16),[.rgb(0x5c6673),.rgb(0x151922)])
            c.rect(2,2,90,116,14,.rgb(0x252935))
            c.rect(10,10,74,23,5,.rgb(0x0c1317))
            c.outline(box(10,10,74,23,5),mint.opacity(Double(pulse)*0.8),1.2)
            c.label("220",79,22,15,mint,.semibold,.trailing,design:.monospaced)
            let keys=["7","8","9","÷","4","5","6","×","1","2","3","−","0",format.numberLocale.decimalSeparator ?? ".","=","+"]
            for (i,key) in keys.enumerated() {
                let x=10+Double(i%4)*19,y=40+Double(i/4)*18
                c.rect(x,y,16,15,3,i%4==3 ? peach:.rgb(0x51596d))
                c.label(key,x+8,y+7.5,10,i%4==3 ? ink:light,.bold,.center)
            }
        }
    }
    private func convert() {
        for n in 0..<15 {rect(40,28+Double(n)*6,n%3==0 ? 14:7,1.4,0.7,muted)}
        let colors:[Color]=[.rgb(0xa6bcd0),light,.rgb(0x6d7c91)]
        paint(box(62,19,18,103,9),colors,horizontal:true)
        paint(Path(ellipseIn:CGRect(x:52,y:105,width:38,height:38)),colors,horizontal:true)
        rect(67,27,8,96,4,.rgb(0x234057))
        circle(71,124,15,.rgb(0x458eef))
        glow(66,116,20,aqua)
        paint(box(67,71,8,53,4),[aqua,.rgb(0x378def)])
        label(tr("Sıcaklık","Temperature"),132,27,14,muted)
        label("0 °C",132,65,32,light,.bold)
        divider(89,132,294)
        trace([(278,79),(278,92)],aqua)
        trace([(273,87),(278,92),(283,87)],aqua)
        label("32 °F",132,120,32,aqua,.bold)
        mark(278,90,aqua)
    }
    private func password() {
        let metal:[Color]=[.rgb(0xb87327),.rgb(0xffefa2),.rgb(0xf0af3f),.rgb(0xb77823)]
        place(74,16,angle:39){c in
            let circle=Path(ellipseIn:CGRect(x:1,y:-2,width:58,height:58))
            let ring=circle.subtracting(Path(ellipseIn:CGRect(x:13,y:10,width:34,height:34)))
            c.paint(ring,metal)
            let handle=path([(41,42),(58,42),(58,85),(51,85),(51,94),(60,94),(60,106),(41,106)])
            c.paint(handle,metal,horizontal:true)
            c.trace([(47,49),(47,98)],light.opacity(0.7),1.6)
            c.outline(circle,light.opacity(Double(pulse)*0.68),1.6)
        }
        label(tr("20 karakter","20 characters"),127,41,18,light,.semibold,maxWidth:165)
        for i in 0..<20 {circle(131+Double(i%10)*12,74+Double(i/10)*16,2.6,gold)}
        trace([(129,124),(134,129),(143,118)],mint)
        label(tr("Sembol","Symbols"),151,123,14,muted)
    }
    private func dropTools(detail:Bool) {
        place(21,24){$0.landscape(114,87,r:10)}
        place(199,40){$0.landscape(96,72,r:10)}
        trace([(151,70),(171,70)],blue,2.2)
        trace([(163,62),(171,70),(163,78)],blue,2.2)
        mark(171,70,blue)
        if !detail {
            label(tr("Ölçek","Scale"),161,43,12,muted,.medium,.center,maxWidth:48)
            label(tr("%50","50%"),161,96,14,blue,.bold,.center,maxWidth:48)
        }
        label("2400 × 1800",78,133,14,muted,.semibold,.center)
        label("1200 × 900",247,133,14,aqua,.semibold,.center)
    }
    private func mirror() {
        let metal:[Color]=[.rgb(0x454c68),.rgb(0xd3e6ff),.rgb(0x9cb8db),.rgb(0x393e62)]
        label(tr("Kamera","Camera"),25,96,17,muted)
        label(tr("kapalı","off"),25,125,30,light,.semibold)
        trace([(31,50),(31,67),(50,67)],muted,2)
        trace([(42,47),(56,47),(56,63)],muted,2)
        trace([(57,56),(67,50),(67,65),(57,60)],muted,2)
        trace([(30,42),(61,73)],muted,2.5)
        paint(Path(ellipseIn:CGRect(x:186,y:137,width:82,height:14)),metal,horizontal:true)
        paint(box(222,129,10,15,4),metal,horizontal:true)
        var stand=Path()
        stand.move(to:.init(x:179,y:74))
        stand.addCurve(to:.init(x:275,y:74),control1:.init(x:175,y:150),control2:.init(x:279,y:150))
        outline(stand,.rgb(0x9bb4d8),4)
        paint(box(176,70,102,8,4),metal)
        let frame=Path(ellipseIn:CGRect(x:185,y:17,width:84,height:112))
        paint(frame,metal,horizontal:true)
        outline(frame,light.opacity(Double(pulse)*0.7),1.5)
        let glass=Path(ellipseIn:CGRect(x:190,y:22,width:74,height:102))
        canvas.fill(glass,with:.linearGradient(Gradient(colors:[.rgb(0x91bded),.rgb(0xc0def3),.rgb(0x646e9c),.rgb(0x303e72)]),
                                                startPoint:.init(x:201,y:27),endPoint:.init(x:251,y:116)))
        var c=canvas
        c.clip(to:glass)
        c.fill(path([(182,67),(235,14),(244,15),(183,87)]),with:.color(light.opacity(0.24)))
        c.fill(path([(186,104),(260,30),(264,42),(191,115)]),with:.color(light.opacity(0.12)))
        outline(glass,ink.opacity(0.57),1.2)
    }
}
