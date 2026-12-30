import SwiftUI

/// Read-only fixtures. Built only by the single-card preview, never a placed tile.
struct CatalogDetailSample:View {
    let entry:CatalogEntry
    let kind:Kind
    let size:CGSize
    let radius:CGFloat
    static let wide:Set<Kind>=[.trash,.appTime,.water,.password]
    static let square:Set<Kind>=[.pulls,.compare,.calculator,.news,.note,.folder]
    static func supports(_ entry:CatalogEntry)->Bool {
        guard case .tool(let kind)=entry else{return false}
        return wide.contains(kind) || square.contains(kind)
    }
    // Square examples use a 352 pt draft. Below 288 pt a 16 pt caption
    // would shrink below 13 pt. Keep the original layout at larger sizes.
    static func compactEdge(_ entry:CatalogEntry,scale:CGFloat)->CGFloat? {
        guard case .tool(let k)=entry, square.contains(k), 352*scale<288 else{return nil}
        return 352*scale
    }
    private var compact:Bool {size.width<288 && Self.square.contains(kind)}
    private let ink=Color.rgb(0x090b10), soft=Color.rgb(0xbbc2cf)
    private let mint=Color.rgb(0x7cf2c4),rose=Color.rgb(0xff839d),gold=Color.rgb(0xffd779)
    private func row(_ symbol:String,_ value:String,_ note:String,_ tint:Color)->some View {
        HStack(spacing:compact ? 10:16) {
            Image(systemName:symbol).font(.system(size:compact ? 17:23,weight:.medium)).foregroundStyle(tint)
                .frame(width:compact ? 34:48,height:compact ? 34:48)
                .background(tint.opacity(0.1),in:RoundedRectangle(cornerRadius:compact ? 11:15))
            VStack(alignment:.leading,spacing:5) {
                Text(value).font(.system(size:compact ? 15:23,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.67)
                Text(note).font(.system(size:compact ? 13:16,weight:.medium)).foregroundStyle(soft)
            }
            Spacer(minLength:0)
        }.frame(maxHeight:compact ? .infinity:nil)
    }
    private func title(_ icon:String,_ text:String,_ tint:Color)->some View {
        Label(text,systemImage:icon).font(.system(size:compact ? 15:20,weight:.semibold)).foregroundStyle(tint)
    }
    private func stack(_ names:[String],_ icons:[String])->some View {
        ForEach(names.indices,id:\.self) { index in
            Label(names[index],systemImage:icons[index])
                .font(.system(size:compact ? 14:19,weight:.medium)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,compact ? 12:17).frame(height:compact ? 40:57)
                .background([rose,mint,Color.cyan][index].opacity(0.11),in:RoundedRectangle(cornerRadius:15))
        }
    }
    @ViewBuilder private var squareBody:some View {
        switch kind {
        case .news:
            title("newspaper",orbitText("Kampüs Bülteni","Campus Bulletin"),mint)
            Text(orbitText("Kış sergisi kapılarını açtı","Winter exhibit opens today"))
                .font(.system(size:compact ? 21:31,weight:.bold,design:.serif)).fixedSize(horizontal:false,vertical:true)
            Spacer()
            Divider()
            Text(orbitText("Yeni dönem takvimi","New term calendar")).font(compact ? .system(size:13,weight:.bold):.title3.bold())
            Text(orbitText("Kütüphane saatleri","Library hours")).font(compact ? .system(size:13):.title3).foregroundStyle(soft)
        case .note:
            title("note.text",orbitText("Atölye notları","Studio notes"),gold)
            Divider()
            if compact {Spacer(minLength:0)}
            Text(orbitText("Sergi afişini bitir.","Finish the poster."))
                .font(compact ? .system(size:18,weight:.bold):.title2.bold())
            Text(orbitText("Baskı için iki renk seç.","Pick two colors for print."))
                .font(compact ? .system(size:16):.title2)
            Spacer()
        case .folder:
            title("folder.fill",orbitText("Stüdyo","Studio"),.cyan)
            Spacer()
            stack([orbitText("Sunum.pdf","Slides.pdf"),"Atlas.png",orbitText("Notlar.txt","Notes.txt")],
                  ["doc.richtext","photo","doc.text"])
        case .pulls:
            title("arrow.triangle.pull","studio/atlas",mint)
            if !compact {Spacer()}
            row("arrow.triangle.pull",orbitText("Hafta görünümü","Week view"),"#48 · "+orbitText("Açık","Open"),mint)
            Divider()
            row("arrow.triangle.pull",orbitText("Saat dilimi","Time zone"),"#46 · "+orbitText("Taslak","Draft"),soft)
        case .compare:
            title("text.alignleft",orbitText("Satır 8","Line 8"),soft)
            Text(orbitText("1 fark","1 change")).font(.system(size:compact ? 24:37,weight:.bold))
            Spacer()
            ForEach([12,16],id:\.self) { number in
                let color=number==12 ? rose:mint
                Text((number==12 ? "−":"+")+"  let size = \(number)")
                    .font(.system(size:compact ? 14:22,weight:.semibold,design:.monospaced)).foregroundStyle(color)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(compact ? 10:16)
                    .background(color.opacity(0.12),in:RoundedRectangle(cornerRadius:14))
            }
        case .calculator:
            title("percent",orbitText("Yüzde ekle","Add a percentage"),gold)
            Spacer()
            Text("200 + 10%").font(.system(size:compact ? 24:39,weight:.medium)).foregroundStyle(soft)
            Divider()
            HStack {
                Text("=").foregroundStyle(gold)
                Spacer()
                Text("220")
            }.font(.system(size:compact ? 46:74,weight:.bold,design:.rounded))
        default:EmptyView()
        }
    }
    var body:some View {
        Group {
            if Self.wide.contains(kind) {
                let scale=min(size.width/320,size.height/168)
                CatalogArtwork(entry:entry).scaleEffect(scale)
            } else if compact {
                VStack(alignment:.leading,spacing:kind == .folder ? 8:10) {squareBody}
                    .padding(16).frame(width:size.width,height:size.height,alignment:.topLeading)
            } else {
                VStack(alignment:.leading,spacing:20) {squareBody}
                    .padding(30).frame(width:352,height:352)
                    .scaleEffect(min(size.width,size.height)/352)
            }
        }
        .frame(width:size.width,height:size.height)
        .environment(\.catalogPulse,0).environment(\.inkShowcaseActive,false)
        .environment(\.colorScheme,.dark).foregroundStyle(.white)
        .background(ink).clipShape(RoundedRectangle(cornerRadius:radius,style:.continuous))
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}
