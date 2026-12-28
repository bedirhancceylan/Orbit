import AppKit

enum OrbitMark {
    static var template:NSImage {
        let icon=NSImage(size:NSSize(width:20,height:18),flipped:false){_ in
            NSColor.black.setStroke();NSColor.black.setFill()
            let ring=NSBezierPath(ovalIn:NSRect(x:1,y:4,width:18,height:10))
            var t=AffineTransform();t.translate(x:10,y:9);t.rotate(byDegrees:32);t.translate(x:-10,y:-9)
            ring.transform(using:t);ring.lineWidth=1.45;ring.stroke()
            NSBezierPath(roundedRect:NSRect(x:7.3,y:6.3,width:5.4,height:5.4),xRadius:1.65,yRadius:1.65).fill()
            NSBezierPath(ovalIn:NSRect(x:13.7,y:12.7,width:4.4,height:4.4)).fill()
            return true
        }
        icon.isTemplate=true;icon.accessibilityDescription="Orbit"
        return icon
    }
    static func draw(_ ctx:CGContext, small:Bool=false){
        func color(_ n:Int,_ a:CGFloat=1)->CGColor {CGColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:a)}
        func blend(_ colors:[CGColor],_ a:CGPoint,_ b:CGPoint){
            if let g=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:colors as CFArray,locations:nil) {
                ctx.drawLinearGradient(g,start:a,end:b,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
        }
        let base=CGPath(roundedRect:CGRect(x:79,y:79,width:866,height:866),cornerWidth:211,cornerHeight:211,transform:nil)
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-12),blur:24,color:color(0x000015,0.28))
        ctx.addPath(base);ctx.setFillColor(color(0x11152f));ctx.fillPath();ctx.restoreGState()
        ctx.addPath(base);ctx.clip()
        blend([color(0x101432),color(0x192452),color(0x373075)],CGPoint(x:690,y:894),CGPoint(x:202,y:80))
        ctx.addPath(base);ctx.setStrokeColor(color(0xffffff,0.25));ctx.setLineWidth(12);ctx.strokePath()
        let glass=CGPath(roundedRect:CGRect(x:356,y:356,width:312,height:312),cornerWidth:83,cornerHeight:83,transform:nil)
        ctx.saveGState();ctx.addPath(glass);ctx.clip()
        blend([color(0x91f6ff),color(0x596df2,0.9),color(0xb496ff)],CGPoint(x:640,y:684),CGPoint(x:380,y:350))
        ctx.addEllipse(in:CGRect(x:303,y:328,width:420,height:191));ctx.setFillColor(color(0x200972,0.2));ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(glass);ctx.setStrokeColor(color(0xe0efff,0.75));ctx.setLineWidth(small ? 16:6);ctx.strokePath()
        ctx.translateBy(x:512,y:512);ctx.rotate(by:0.56)
        ctx.saveGState()
        ctx.addEllipse(in:CGRect(x:-376,y:-224,width:752,height:448))
        ctx.setLineWidth(small ? 57:31);ctx.replacePathWithStrokedPath();ctx.clip()
        blend([color(0xbf94ff),color(0x729dff),color(0x88ffda)],CGPoint(x:-340,y:-165),CGPoint(x:320,y:196))
        ctx.restoreGState()
        ctx.setShadow(offset:.zero,blur:44,color:color(0x5affec,0.95))
        let r:CGFloat=small ? 76:55
        ctx.setFillColor(color(0xa1ffea));ctx.fillEllipse(in:CGRect(x:310-r,y:127-r,width:2*r,height:2*r))
    }
}
