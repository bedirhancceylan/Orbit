import SwiftUI
@testable import Desk

@main @MainActor enum ShelfReview {
    static func paper(count:Int,tone:CGFloat) throws -> Data {
        let data=NSMutableData()
        var rect=CGRect(x:0,y:0,width:196,height:260)
        guard let sink=CGDataConsumer(data:data),
              let ctx=CGContext(consumer:sink,mediaBox:&rect,nil) else {throw CocoaError(.fileWriteUnknown)}
        for index in 0..<count {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(CGColor(red:tone,green:0.36,blue:0.65,alpha:1))
            ctx.fill(CGRect(x:18,y:208,width:150,height:32))
            ctx.setFillColor(CGColor(gray:0.6,alpha:1))
            for line in 0..<(index+4) {ctx.fill(CGRect(x:18,y:188-12*line,width:130,height:5))}
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    static func main() throws {
        let folder=URL(fileURLWithPath:try AccountReview.prepare())
        let matrix=CommandLine.arguments.contains("--matrix")
        for english in [false,true] {
            OrbitLanguage.english=english
            for long in [false,true] {
                var rows=try [3,4,2,3].enumerated().map {index,count in
                    let suffix=long ? orbitText(" · Saha gözlemi son kontrol örneği"," · Field observation final review example"):""
                    let url=folder.appendingPathComponent(["A","B","C","D"][index]+suffix+".pdf")
                    return try ShelfPacket.inspect(url:url,data:paper(count:count,tone:CGFloat(index)*0.22))
                }
                rows.append(.init(url:folder.appendingPathComponent("E.pdf"),data:Data(),pages:0,thumbnail:nil,issue:.locked))
                for dark in [false,true] {
                    for scale in [1,2] {
                        if !matrix && (dark != english || scale != (long ? 2:1)) {continue}
                        let suffix=(english ? "en":"tr")+(dark ? "-dark":"-light")+"-\(scale)x"+(long ? "-long":"")
                        func shot<V:View>(_ view:V,_ key:String,_ size:CGSize) throws {
                            try AccountReview.capture(view,key+"-"+suffix,size,dark:dark,scale:scale)
                        }
                        #if SHELF_REVIEW_BASELINE
                        let order=ShelfPacketOrder(rows:rows,selected:.constant(Set(rows.dropLast().map(\.id))))
                        #else
                        var sample=ShelfPacket.Review(rows)
                        sample.focus(rows[1].id)
                        let order=VStack(alignment:.leading,spacing:14) {
                            ShelfPacketOrder(review:.constant(sample))
                            ShelfPacketControls(review:.constant(sample),exporting:false,
                                                cancel:{preconditionFailure()},export:{preconditionFailure()})
                        }
                        #endif
                        let sheet=order.padding(16).frame(width:398).background(InkColor.black).environment(\.colorScheme,.dark)
                        try shot(sheet,"packet",NSHostingView(rootView:sheet).fittingSize)
                        let tile=CGSize(width:320,height:168)
                        try shot(InkShelfFace.sample,"dock",tile)
                        try shot(InkLens(live:false,sample:true),"lens",tile)
                        #if SHELF_REVIEW_LENS
                        let phrase=orbitText("Işığı sabit tut\nSonuçları karşılaştır.","Keep light constant\nCompare results.")
                        let text=Array(repeating:phrase,count:long ? 16:1).joined(separator:"\n")
                        let page=try LensPage.readPDF(paper(count:8,tone:0.25),page:7){_ in text}
                        try shot(LensReview(page:page,pdf:true,active:{true},copy:{_ in false},close:{}),
                                 "lens-page",CGSize(width:352,height:294))
                        #endif
                        let tones=long ? [0xF18A65,0xFFE7A0]:[0xF18A65,0xFFE7A0,0xA7486D,0x523363,0x221C42]
                        let samples=tones.map {ShelfSwatch(rgb:$0,weight:1.0/Double(tones.count))}
                        #if SHELF_REVIEW_PALETTE
                        let art=try preview(tones)
                        let palette=ShelfPaletteFace(name:"Orbit.png",colors:samples,image:art,close:{},copy:{_ in false})
                        #else
                        let palette=ShelfPaletteFace(name:"Orbit.png",colors:samples,close:{},copy:{_ in preconditionFailure("Static example")})
                        #endif
                        try shot(palette,"palette",tile)
                    }
                }
            }
        }
        print("PASS",AccountReview.count,"synthetic shelf windows")
    }

    static func preview(_ colors:[Int]) throws -> CGImage {
        guard let ctx=CGContext(data:nil,width:280,height:80,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpace(name:CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {throw CocoaError(.fileWriteUnknown)}
        for (i,value) in colors.enumerated() {
            let color=CGColor(red:CGFloat(value>>16)/255,green:CGFloat((value>>8)&255)/255,blue:CGFloat(value&255)/255,alpha:1)
            ctx.setFillColor(color)
            ctx.fill(CGRect(x:i*280/colors.count,y:0,width:280/colors.count,height:80))
        }
        guard let result=ctx.makeImage() else {throw CocoaError(.fileWriteUnknown)}
        return result
    }
}
